extends SceneTree
## S2 combat contract (docs/architecture/COMBAT_CONTRACT.md): hit pipeline, results,
## hitstop, XY hit geometry, motor launch, guard/special hooks. Minimal stage: a flat
## floor and two fighters facing each other.

const TestHelpers = preload("res://tools/lib/test_helpers.gd")
const FighterInput = preload("res://scripts/input/fighter_input.gd")
const CombatTypes = preload("res://scripts/combat/combat_types.gd")
const AttackData = preload("res://scripts/combat/attack_data.gd")
const HitInfo = preload("res://scripts/combat/hit_info.gd")
const HitGeometry = preload("res://scripts/combat/hit_geometry.gd")
const SRC := &"combat_contract"

## Guard double: forced result, records the attacker-side hooks.
const GUARD_DOUBLE := """
extends "res://scripts/fighter/fighter_guard.gd"
var forced := 0
var block_actions := false
var calls: Array = []
func resolve_incoming(hit: RefCounted) -> int:
    calls.append("resolve")
    return forced
func blocks_actions() -> bool:
    return block_actions
func modify_outgoing(hit: RefCounted) -> void:
    calls.append("modify:%s" % (hit.defender.name if hit.defender else "null"))
    hit.damage *= 2
func on_hit_landed(hit: RefCounted) -> void:
    calls.append("landed:%d" % hit.result)
func on_parried(hit: RefCounted) -> void:
    calls.append("parried")
func on_damaged(hit: RefCounted) -> void:
    calls.append("damaged")
"""

var t: TestHelpers
var stage: Node3D
var a: CharacterBody3D
var b: CharacterBody3D
var guard_double: GDScript

func _initialize() -> void:
    call_deferred("run_tests")

func run_tests() -> void:
    t = TestHelpers.new(self, "Combat contract")
    guard_double = GDScript.new()
    guard_double.source_code = GUARD_DOUBLE
    guard_double.reload()
    build_stage()
    t.check(await t.settle(a) and await t.settle(b), "Both fighters must land")
    await test_components()
    await test_legacy_hit()
    await test_results()
    await test_hitstop()
    test_geometry()
    await test_launch()
    await test_guard_blocks_actions()
    t.finish()

func test_components() -> void:
    var combat: Node = a.combat
    t.check(combat.guard != null and combat.guard.get_parent() == combat and combat.guard.name == "Guard", "Combat must own a Guard component")
    t.check(combat.specials != null and combat.specials.get_parent() == combat and combat.specials.name == "Specials", "Combat must own a Specials component")
    t.check(combat.guard.resolve_incoming(HitInfo.new()) == CombatTypes.Result.HIT, "Guard stub must let every hit land")

# The S1 API keeps its exact behaviour through the new pipeline.
func test_legacy_hit() -> void:
    await place()
    var resolved: Array = []
    var cb := func(_f, hit): resolved.append(hit)
    b.combat.hit_resolved.connect(cb)
    b.receive_hit(12, 1.0)
    t.check(b.health == 88 and is_equal_approx(b.stun_time, b.stats.hitstun) and b.action_state == "Hit", "Legacy receive_hit must keep damage, hitstun and Hit pose")
    t.check(resolved.size() == 1 and resolved[0].result == CombatTypes.Result.HIT, "Legacy hit must emit hit_resolved with HIT")
    t.check(is_equal_approx(b.recoil, b.stats.recoil_speed), "Legacy hit must keep the S1 recoil")
    b.combat.hit_resolved.disconnect(cb)
    await reset_both()

func test_results() -> void:
    await place()
    var attack := AttackData.new()
    attack.damage = 10
    attack.hitstun = 20
    attack.hitstop = 0
    attack.chip_ratio = 0.2
    attack.knockback = Vector2(2.0, 0.0)
    var bg := install_guard_double(b)
    var ag := install_guard_double(a)
    # HIT: attacker modify_outgoing doubles damage; hitstun in ticks.
    bg.forced = CombatTypes.Result.HIT
    var hit: RefCounted = HitInfo.from_attack(attack, a, 1.0)
    t.check(a.combat.deliver_hit(b, hit) == CombatTypes.Result.HIT, "deliver_hit must return the defender's result")
    t.check(b.health == 80 and is_equal_approx(b.stun_time, 20.0 / 60.0), "HIT must apply damage (after modify_outgoing) and hitstun ticks")
    t.check(ag.calls == ["modify:%s" % b.name, "landed:%d" % CombatTypes.Result.HIT] and bg.calls == ["resolve", "damaged"], "Hook order: attacker modify (defender set) -> defender resolve + on_damaged -> attacker landed (got %s / %s)" % [ag.calls, bg.calls])
    t.check(is_equal_approx(b.recoil, 2.0), "HIT must push the defender along hit.knockback")
    await reset_both()
    # BLOCKED: chip damage only, no stun.
    bg.forced = CombatTypes.Result.BLOCKED
    ag.calls.clear()
    a.combat.deliver_hit(b, HitInfo.from_attack(attack, a, 1.0))
    t.check(b.health == 96 and b.stun_time == 0.0, "BLOCKED must apply chip damage (20 x 0.2) without hitstun (hp %d)" % b.health)
    t.check(ag.calls.has("landed:%d" % CombatTypes.Result.BLOCKED), "BLOCKED must call on_hit_landed")
    await reset_both()
    # PARRIED: nothing on the defender, attacker notified.
    bg.forced = CombatTypes.Result.PARRIED
    ag.calls.clear()
    a.combat.deliver_hit(b, HitInfo.from_attack(attack, a, 1.0))
    t.check(b.health == 100 and b.stun_time == 0.0 and ag.calls.has("parried"), "PARRIED must deal nothing and call attacker on_parried")
    await reset_both()
    # ARMORED: damage without hitstun.
    bg.forced = CombatTypes.Result.ARMORED
    a.combat.deliver_hit(b, HitInfo.from_attack(attack, a, 1.0))
    t.check(b.health == 80 and b.stun_time == 0.0 and b.action_state != "Hit", "ARMORED must apply damage without hitstun")
    await reset_both()
    # IGNORED when the defender is KO: guard not even asked.
    bg.forced = CombatTypes.Result.HIT
    bg.calls.clear()
    b.combat.defeated_state = true
    t.check(a.combat.deliver_hit(b, HitInfo.from_attack(attack, a, 1.0)) == CombatTypes.Result.IGNORED and bg.calls.is_empty(), "A KO defender must ignore hits")
    restore_guard(a)
    restore_guard(b)
    await reset_both()
    # apply_stun (Parry-Stunned, Guard-Broken) interrupts a pending attack, keeps the longest stun.
    a.combat.attack_pending = true
    a.combat.apply_stun(45, "Hit")
    t.check(is_equal_approx(a.stun_time, 0.75) and not a.combat.attack_pending and a.action_state == "Hit", "apply_stun must stun in ticks, cancel the windup and set the pose")
    a.combat.apply_stun(10)
    t.check(is_equal_approx(a.stun_time, 0.75), "apply_stun must not shorten a longer stun")
    await reset_both()

func test_hitstop() -> void:
    await place()
    var attack := AttackData.new()
    attack.damage = 1
    attack.hitstop = 4
    attack.knockback = Vector2.ZERO
    a.combat.deliver_hit(b, HitInfo.from_attack(attack, a, 1.0))
    t.check(a.combat.hitstop_ticks == 4 and b.combat.hitstop_ticks == 4, "Hitstop must freeze both fighters")
    a.input.set_axis(SRC, Vector2(1, 0))
    a.input.tap(SRC, FighterInput.ATTACK)
    var x0 := a.global_position.x
    await t.ticks(4)
    t.check(is_equal_approx(a.global_position.x, x0) and a.action_state == "", "A frozen fighter must not move nor act")
    await t.ticks(1)
    t.check(a.global_position.x > x0 and a.action_state == "Attack", "Inputs latched during hitstop must apply on the first free tick")
    await reset_both()
    # A projectile hit freezes the target only, never its shooter.
    var shot := AttackData.new()
    shot.damage = 1
    shot.hitstop = 6
    shot.is_projectile = true
    a.combat.deliver_hit(b, HitInfo.from_attack(shot, a, 1.0))
    t.check(a.combat.hitstop_ticks == 0 and b.combat.hitstop_ticks == 6, "A projectile must not freeze its shooter")
    # Hitstop is bounded.
    shot.is_projectile = false
    shot.hitstop = 500
    a.combat.deliver_hit(b, HitInfo.from_attack(shot, a, 1.0))
    t.check(a.combat.hitstop_ticks == CombatTypes.MAX_HITSTOP, "Hitstop must be clamped to MAX_HITSTOP")
    await reset_both()

func test_geometry() -> void:
    var attack := AttackData.new()
    attack.hitbox_center = Vector2(0.85, 1.2)
    attack.hitbox_size = Vector2(0.9, 0.6)
    var attacker := Node3D.new()
    var target := Node3D.new()
    stage.add_child(attacker)
    stage.add_child(target)
    attacker.global_position = Vector3.ZERO
    target.global_position = Vector3(1.2, 0, 0)
    t.check(HitGeometry.overlaps(HitGeometry.attack_hitbox(attacker, attack, 1.0), target), "X1 must hit a target 1.2 m ahead")
    t.check(not HitGeometry.overlaps(HitGeometry.attack_hitbox(attacker, attack, -1.0), target), "X1 must not hit behind")
    target.global_position = Vector3(1.2, 2.75, 0)
    t.check(not HitGeometry.overlaps(HitGeometry.attack_hitbox(attacker, attack, 1.0), target), "Height must count: no hit on a target 2.75 m above")
    target.global_position = Vector3(2.5, 0, 0)
    t.check(not HitGeometry.overlaps(HitGeometry.attack_hitbox(attacker, attack, 1.0), target), "No hit beyond the hitbox reach")
    attacker.free()
    target.free()

func test_launch() -> void:
    await place()
    a.input.set_axis(SRC, Vector2(-1, 0))
    a.motor.launch(Vector2(12.0, 0.0), 10)
    var x0 := a.global_position.x
    await t.ticks(10)
    t.check(a.global_position.x - x0 > 12.0 * 9.0 / 60.0, "launch() must hold the horizontal velocity against the input")
    await t.ticks(3)
    t.check(a.velocity.x < 0.0, "Input must drive again after the lock")
    # A backward dash keeps the facing; a HIT ends the lock.
    a.input.release_all()
    a.facing = 1.0
    a.motor.launch(Vector2(-10.0, 0.0), 20)
    await t.ticks(3)
    t.check(a.facing == 1.0, "A launch must not flip the facing")
    a.receive_hit(1, 1.0)
    t.check(a.motor.launch_lock_ticks == 0, "A HIT must end the launch lock")
    await reset_both()

func test_guard_blocks_actions() -> void:
    await place()
    var ag := install_guard_double(a)
    ag.block_actions = true
    var started: Array = []
    var cb := func(f): started.append(f)
    a.attack_started.connect(cb)
    a.special_started.connect(cb)
    a.input.tap(SRC, FighterInput.ATTACK)
    a.input.tap(SRC, FighterInput.SPECIAL)
    await t.ticks(1)
    t.check(started.is_empty(), "guard.blocks_actions() must refuse X and Y")
    a.request_attack()
    t.check(started.is_empty(), "The legacy request_attack() must honour blocks_actions()")
    ag.block_actions = false
    a.input.tap(SRC, FighterInput.SPECIAL)
    await t.ticks(1)
    t.check(started == [a], "Y must reach the Specials component")
    a.attack_started.disconnect(cb)
    a.special_started.disconnect(cb)
    restore_guard(a)
    await reset_both()

func install_guard_double(f: CharacterBody3D) -> Node:
    var guard: Node = f.combat.guard
    guard.set_script(guard_double)
    return guard

func restore_guard(f: CharacterBody3D) -> void:
    f.combat.guard.set_script(load("res://scripts/fighter/fighter_guard.gd"))

func reset_both() -> void:
    for f in [a, b]:
        f.reset_fighter()
    await place()

func place() -> void:
    for f in [a, b]:
        f.input.release_all()
        f.velocity = Vector3.ZERO
        f.recoil = 0.0
        f.combat.hitstop_ticks = 0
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
