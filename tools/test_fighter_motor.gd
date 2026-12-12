extends SceneTree
## Issue #7, M2 : contrat du composant FighterMotor, sur une scène minimale
## (un sol plein + un combattant), sans l'arène complète.

const TestHelpers = preload("res://tools/lib/test_helpers.gd")
const FighterInput = preload("res://scripts/input/fighter_input.gd")
const FighterMotorScript = preload("res://scripts/fighter/fighter_motor.gd")
const SRC := &"motor_test"
const DT := 1.0 / 60.0

var t: TestHelpers
var stage: Node3D
var fighter: CharacterBody3D
var motor: Node

func _initialize() -> void:
    call_deferred("run_tests")

func run_tests() -> void:
    t = TestHelpers.new(self, "Fighter motor")
    build_stage()
    motor = fighter.get_node_or_null("Motor")
    t.check(motor != null and motor.get_script() == FighterMotorScript and fighter.motor == motor, "Fighter must own a Motor node with fighter_motor.gd")
    t.check(not motor.is_physics_processing(), "Motor must not tick on its own (the façade orders the tick)")
    t.check(await t.settle(fighter), "Fighter must land on the minimal stage")

    # Course : vitesse = move_speed de la copie locale des stats.
    fighter.input.set_axis(SRC, Vector2(1, 0))
    await t.ticks(2)
    t.check(is_equal_approx(fighter.velocity.x, 7.0), "Run speed must equal stats.move_speed")
    fighter.move_speed = 2.0
    await t.ticks(1)
    t.check(is_equal_approx(fighter.velocity.x, 2.0), "Motor must read the fighter's stats copy")
    fighter.move_speed = 7.0
    fighter.input.set_axis(SRC, Vector2.ZERO)
    await t.ticks(1)
    t.check(fighter.velocity.x == 0.0, "No input must stop at once (no ground accel yet)")

    # Saut plein (tap) et saut court (relâché au 1er tick) : mesures de référence.
    var full: float = await jump_peak(-1)
    var short: float = await jump_peak(1)
    print("Motor jump peak full=%.3f short=%.3f" % [full, short])
    t.check(absf(full - 2.420) < 0.02, "Full jump peak must stay at 2.420 m (got %.3f)" % full)
    t.check(absf(short - 0.607) < 0.02, "MOV-15 short hop must stay at 0.607 m (got %.3f)" % short)

    # Double saut : un seul, à double_jump_speed ; proxys de façade synchronisés.
    fighter.input.tap(SRC, FighterInput.JUMP)
    await t.ticks(10)
    t.check(motor.air_jumps_left == 1 and fighter.air_jumps_left == 1, "Air jump must be available after a ground jump")
    fighter.input.tap(SRC, FighterInput.JUMP)
    await t.ticks(1)
    t.check(absf(fighter.velocity.y - (9.5 - 26.0 * DT)) < 0.01 and fighter.air_jumps_left == 0, "Air jump must set vy = double_jump_speed and be spent")
    fighter.input.tap(SRC, FighterInput.JUMP)
    await t.ticks(1)
    t.check(fighter.velocity.y < 9.0, "A second air jump must be refused")
    # Champignon : on_spring_bounce rend le saut aérien (D9), via l'alias historique aussi.
    fighter._movement_restore_air_jumps()
    t.check(motor.air_jumps_left == 1 and not motor.jump_cut_armed and not motor.coyote_open, "on_spring_bounce must restore the air jump")
    t.check(await t.settle(fighter), "Fighter must land again")

    # Recul : ajouté à la vitesse horizontale, puis amorti (18 u/s²).
    fighter.recoil = 3.0
    await t.ticks(1)
    t.check(is_equal_approx(fighter.velocity.x, 3.0) and is_equal_approx(motor.recoil, 3.0 - 18.0 * DT), "Recoil must push then decay")
    await t.ticks(15)
    t.check(motor.recoil == 0.0 and fighter.recoil == 0.0, "Recoil must vanish")

    # Plan de combat : Z toujours ramené à 0.
    fighter.global_position.z = 0.4
    await t.ticks(1)
    t.check(fighter.global_position.z == 0.0 and fighter.velocity.z == 0.0, "Motor must keep the fighter on Z = 0")

    # reset() efface l'état transitoire (tampon, coupe du saut, descente).
    motor.buffer_age = 3
    motor.jump_cut_armed = true
    motor.drop_ticks = 5
    motor.air_jumps_left = 0
    fighter._movement_reset()
    t.check(motor.buffer_age == -1 and not motor.jump_cut_armed and motor.drop_ticks == 0 and motor.air_jumps_left == 1, "reset() must clear the movement state")

    # Sortie par le bas : retour au spawn (règle provisoire, M5 la déplacera).
    fighter.global_position = Vector3(30, -7.9, 0)
    fighter.velocity = Vector3(0, -10, 0)
    await t.ticks(1)
    t.check(fighter.global_position.is_equal_approx(fighter.spawn_position) and fighter.velocity == Vector3.ZERO, "Falling under y=-8 must respawn")

    # Façade : un combattant sans nœud Motor (script seul) en crée un.
    var bare := CharacterBody3D.new()
    bare.set_script(load("res://scripts/fighter_3d.gd"))
    t.check(bare.motor != null and bare.get_node_or_null("Motor") == bare.motor, "Façade must create a Motor when the scene has none")
    bare.free()

    t.free_node(stage)
    t.finish()

func build_stage() -> void:
    stage = Node3D.new()
    var floor_body := StaticBody3D.new()
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(80, 1, 4)
    shape.shape = box
    floor_body.add_child(shape)
    floor_body.position = Vector3(0, -0.5, 0)
    stage.add_child(floor_body)
    fighter = load("res://scenes/fighter_3d.tscn").instantiate()
    fighter.ai_enabled = false
    fighter.position = Vector3(0, 0.3, 0)
    fighter.spawn_position = Vector3(0, 0.3, 0)
    stage.add_child(fighter)
    root.add_child(stage)

## Hauteur du sommet : release_tick < 0 = tap (saut plein), sinon relâché à ce tick.
func jump_peak(release_tick: int) -> float:
    await t.settle(fighter)
    await t.ticks(2)
    var ground := fighter.global_position.y
    var apex := ground
    if release_tick < 0:
        fighter.input.tap(SRC, FighterInput.JUMP)
    else:
        fighter.input.press(SRC, FighterInput.JUMP)
    for i in 90:
        await t.ticks(1)
        if i == release_tick:
            fighter.input.release(SRC, FighterInput.JUMP)
        apex = maxf(apex, fighter.global_position.y)
        if i > 1 and fighter.velocity.y < 0.0:
            break
    await t.settle(fighter)
    return apex - ground
