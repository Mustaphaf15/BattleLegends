extends SceneTree
## Issue #7, M3 : contrat du composant FighterCombat, sur une scène minimale
## (un sol plein + deux combattants face à face), sans l'arène complète.

const TestHelpers = preload("res://tools/lib/test_helpers.gd")
const FighterInput = preload("res://scripts/input/fighter_input.gd")
const FighterCombatScript = preload("res://scripts/fighter/fighter_combat.gd")
const SRC := &"combat_test"

var t: TestHelpers
var stage: Node3D
var a: CharacterBody3D
var b: CharacterBody3D
var events: Array = []

func _initialize() -> void:
    call_deferred("run_tests")

func run_tests() -> void:
    t = TestHelpers.new(self, "Fighter combat")
    build_stage()
    var combat: Node = a.get_node_or_null("Combat")
    t.check(combat != null and combat.get_script() == FighterCombatScript and a.combat == combat, "Fighter must own a Combat node with fighter_combat.gd")
    t.check(not combat.is_physics_processing(), "Combat must not tick on its own (the façade orders the tick)")
    for f in [a, b]:
        f.attack_started.connect(func(x): events.append(["attack", x]))
        f.special_started.connect(func(x): events.append(["special", x]))
        f.defeated.connect(func(x): events.append(["defeated", x]))
        f.combat.hit_received.connect(func(x, dmg, dir): events.append(["hit", x, dmg, dir]))
        f.combat.health_changed.connect(func(x, hp): events.append(["health", x, hp]))
    t.check(await t.settle(a) and await t.settle(b), "Both fighters must land")
    await place()

    # X : une attaque, signal relayé par la façade avec le combattant en argument.
    # #8 : X1 de Frost en ticks (startup 6, active 3, recovery 12, 5 dégâts, hitstun 16).
    a.input.tap(SRC, FighterInput.ATTACK)
    await t.ticks(1)
    t.check(events == [["attack", a]], "Attack press must emit attack_started(fighter) once (got %s)" % [events])
    var x1: Resource = a.stats.attack_x1
    t.check(a.action_state == "Attack" and a.attack_pending and a.combat.current_attack == x1 and a.combat.attack_tick == 0, "Attack must set pose and start X1 at tick 0")
    t.check(is_equal_approx(a.attack_cooldown, x1.total_ticks() / 60.0), "Busy time must be X1 total ticks (got %s)" % a.attack_cooldown)
    # Startup : pas de coup avant la première frame active (tick 6).
    await t.ticks(5)
    t.check(b.health == 100, "Hit must wait for the startup")
    await t.ticks(1)
    t.check(b.health == 100 - x1.damage and not a.attack_pending, "Hit must land on the first active tick, once")
    t.check(events.has(["hit", b, x1.damage, 1.0]) and events.has(["health", b, 100 - x1.damage]), "receive_hit must emit hit_received and health_changed")
    t.check(b.action_state == "Hit" and b.stun_time > 0.0 and b.recoil > 0.0, "Hit must stun and push the target back")

    # Recovery hors fenêtre d'annulation et stun bloquent les actions.
    # Hitstop 4 + 2 actives restantes + 10 frames de fenêtre : on attend la fin de la fenêtre.
    await t.ticks(4 + 2 + 10 + 1)
    t.check(a.combat.attack_phase() == a.combat.Phase.RECOVERY, "Fixture: X1 recovery, after the cancel window")
    events.clear()
    a.input.tap(SRC, FighterInput.ATTACK)
    await t.ticks(1)
    t.check(a.attack_cooldown > 0.0 and events.is_empty(), "Recovery after the cancel window must block a new attack (got %s)" % [events])
    await t.ticks(10)
    events.clear()
    b.stun_time = 0.3
    b.input.tap(SRC, FighterInput.ATTACK)
    b.input.tap(SRC, FighterInput.SPECIAL)
    await t.ticks(1)
    t.check(events.is_empty(), "A stunned fighter must not act (got %s)" % [events])
    b.stun_time = 0.0

    # Y : spécial provisoire (pose Parry).
    await t.ticks(30)
    a.input.tap(SRC, FighterInput.SPECIAL)
    await t.ticks(1)
    t.check(events == [["special", a]] and a.action_state == "Parry", "Special press must emit special_started and pose Parry (got %s)" % [events])

    # B maintenu : pose Block entretenue, puis relâchée.
    await t.ticks(30)
    a.input.press(SRC, FighterInput.GUARD)
    await t.ticks(20)
    t.check(a.action_state == "Block" and a.animation_state == "Block", "Held guard must keep the Block pose")
    a.input.release(SRC, FighterInput.GUARD)
    await t.ticks(10)
    t.check(a.action_state == "", "Released guard must let the pose expire")

    # KO : un seul `defeated`, plus aucun dégât ensuite.
    await place()
    b.health = a.stats.attack_x1.damage
    events.clear()
    a.input.tap(SRC, FighterInput.ATTACK)
    t.check(await t.wait_until(func() -> bool: return b.defeated_state, 15), "Lethal hit must defeat the target")
    b.receive_hit(10, 1.0)
    await t.ticks(2)
    var ko_count := events.filter(func(e): return e[0] == "defeated").size()
    t.check(ko_count == 1 and events.has(["defeated", b]) and b.health == 0, "defeated must fire exactly once")
    t.check(b.action_state == "KO" and b.animation_state == "KO" and not b.combat.can_act(), "KO must lock the fighter")

    # Fin de manche : plus d'action ; reset_fighter remet le combat à zéro.
    a.match_active = false
    events.clear()
    await t.ticks(40)
    a.input.tap(SRC, FighterInput.ATTACK)
    await t.ticks(1)
    t.check(events.is_empty(), "No action when the match is not active")
    b.reset_fighter()
    a.reset_fighter()
    t.check(b.health == 100 and not b.defeated_state and b.action_state == "" and b.stun_time == 0.0 and not b.attack_pending, "reset_fighter must clear the combat state")
    t.check(events.has(["health", b, 100]), "Reset must publish the restored health")

    # Façade : un combattant sans nœud Combat (script seul) en crée un.
    var bare := CharacterBody3D.new()
    bare.set_script(load("res://scripts/fighter_3d.gd"))
    t.check(bare.combat != null and bare.get_node_or_null("Combat") == bare.combat, "Façade must create a Combat when the scene has none")
    bare.free()

    t.free_node(stage)
    t.finish()

## Remet A et B face à face, à portée, immobiles.
func place() -> void:
    for f in [a, b]:
        f.input.release_all()
        f.velocity = Vector3.ZERO
        f.recoil = 0.0
    a.global_position = Vector3(0, 0.0, 0)
    b.global_position = Vector3(1.2, 0.0, 0)
    a.facing = 1.0
    await t.ticks(2)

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
    a = spawn(Vector3(0, 0.3, 0))
    b = spawn(Vector3(1.2, 0.3, 0))
    a.opponent = b
    b.opponent = a
    root.add_child(stage)

func spawn(at: Vector3) -> CharacterBody3D:
    var f: CharacterBody3D = load("res://scenes/fighter_3d.tscn").instantiate()
    f.ai_enabled = false
    f.position = at
    f.spawn_position = at
    stage.add_child(f)
    return f
