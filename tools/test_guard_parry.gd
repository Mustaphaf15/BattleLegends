extends SceneTree
## #9 — Parade (B au timing) et Perfect Punish : fenêtre de 6 f (frontières 6/7),
## anti-spam de 20 f, hitstop 8, Parry-Stunned 45 f, projectile paré, coup hérité
## (attacker null), Perfect Punish (×1,5, éjection, plafond 25, immunité 3 s).
## COMBAT_SPEC §8.2–§8.3, TEST_MATRIX GRD-04 à GRD-07.

const TestHelpers = preload("res://tools/lib/test_helpers.gd")
const FighterInput = preload("res://scripts/input/fighter_input.gd")
const CombatTypes = preload("res://scripts/combat/combat_types.gd")
const AttackData = preload("res://scripts/combat/attack_data.gd")
const HitInfo = preload("res://scripts/combat/hit_info.gd")
const SRC := &"test_parry"
const R := CombatTypes.Result

var t: TestHelpers
var stage: Node3D
var a: CharacterBody3D
var b: CharacterBody3D

func _initialize() -> void:
    call_deferred("run_tests")

func run_tests() -> void:
    t = TestHelpers.new(self, "Guard parry")
    build_stage()
    t.check(await t.settle(a) and await t.settle(b), "Both fighters must land")
    await test_window_bounds()
    await test_parry_effects()
    await test_parry_stun_duration()
    await test_anti_spam()
    await test_projectile()
    await test_legacy_null_attacker()
    await test_perfect_punish()
    await test_punish_cap_and_fallback()
    await test_punish_window_expires()
    await test_punish_from_held_guard()
    await test_immunity()
    t.finish()

func attack(damage: int) -> AttackData:
    var data := AttackData.new()
    data.damage = damage
    data.hitstun = 16
    data.blockstun = 10
    data.hitstop = 0
    data.knockback = Vector2(2.0, 0.0)
    return data

## a frappe b (a regarde vers +x).
func a_hits_b(damage := 10, projectile := false) -> RefCounted:
    var data := attack(damage)
    data.is_projectile = projectile
    var hit: RefCounted = HitInfo.from_attack(data, a, 1.0)
    a.combat.deliver_hit(b, hit)
    return hit

## b frappe a (Perfect Punish), rang combo_index dans la chaîne.
func b_hits_a(damage: int, combo_index: int) -> RefCounted:
    var hit: RefCounted = HitInfo.from_attack(attack(damage), b, -1.0)
    hit.combo_index = combo_index
    b.combat.deliver_hit(a, hit)
    return hit

## B pressé, coup reçu à la k-ième frame de garde (k = 1 : tick de la pression).
func hit_at_frame(k: int) -> RefCounted:
    b.input.press(SRC, FighterInput.GUARD)
    await t.ticks(k)
    return a_hits_b()

## Parade réussie de b sur a, puis attente de la fin du hitstop.
func parry_a() -> RefCounted:
    var hit: RefCounted = await hit_at_frame(3)
    await t.ticks(b.stats.parry_hitstop_ticks)
    return hit

## GRD-04 : coup à la frame k : k ≤ 6 parade, k = 7 garde simple.
func test_window_bounds() -> void:
    for k in [1, 2, 6, 7]:
        await place()
        var hit: RefCounted = await hit_at_frame(k)
        var expected: int = R.PARRIED if k <= 6 else R.BLOCKED
        t.check(hit.result == expected, "Hit on guard frame %d must be %s (got %s)" % [k, CombatTypes.result_name(expected), CombatTypes.result_name(hit.result)])
        t.check(b.health == 100, "No damage on guard frame %d" % k)
        await reset_both()

## Parade : 0 dégât, hitstop 8 sur les deux, attaquant Parry-Stunned 45 f, pose Parry.
func test_parry_effects() -> void:
    await place()
    var hit: RefCounted = await hit_at_frame(4)
    t.check(hit.result == R.PARRIED and b.health == 100 and a.health == 100, "Parry must deal 0 damage")
    t.check(hit.hitstop == 8 and a.combat.hitstop_ticks == 8 and b.combat.hitstop_ticks == 8, "Parry must set hitstop 8 on both fighters (%d / %d)" % [a.combat.hitstop_ticks, b.combat.hitstop_ticks])
    t.check(a.combat.guard.parry_stunned_ticks == 45 and is_equal_approx(a.stun_time, 0.75) and a.action_state == "Hit", "The attacker must be Parry-Stunned 45 ticks via apply_stun")
    t.check(b.action_state == "Parry", "The parrier must show the Parry pose")
    t.check(b.combat.guard.punish_target == a, "A parry must open the Perfect Punish window on the attacker")
    # Hitstop : 8 ticks gelés, le stun n'avance pas.
    await t.ticks(7)
    t.check(a.combat.hitstop_ticks == 1 and is_equal_approx(a.stun_time, 0.75) and a.combat.guard.parry_stunned_ticks == 45, "Hitstop must freeze the Parry-Stunned timer")
    await t.ticks(1)
    t.check(a.combat.hitstop_ticks == 0 and b.combat.hitstop_ticks == 0, "Hitstop must last exactly 8 ticks")
    await reset_both()

## Parry-Stunned : 45 ticks propres à l'attaquant après le hitstop.
func test_parry_stun_duration() -> void:
    await place()
    await parry_a()
    var free_at := -1
    for i in 60:
        await t.ticks(1)
        if free_at < 0 and a.combat.can_act():
            free_at = i + 1
            t.check(a.combat.guard.parry_stunned_ticks == 0, "Parry-Stunned counter must end with the stun")
    print("Parry-Stunned: free after %d own ticks" % free_at)
    t.check(free_at == 45, "Parry-Stunned must last 45 ticks (free after %d)" % free_at)
    t.check(b.combat.guard.punish_target == null, "The Perfect Punish window must close with the stun")
    await reset_both()

## GRD-05 : une nouvelle fenêtre exige B relâché ≥ 20 f.
func test_anti_spam() -> void:
    var guard: Node = b.combat.guard
    for gap in [19, 20]:
        await place()
        b.input.press(SRC, FighterInput.GUARD)
        await t.ticks(10)
        b.input.release(SRC, FighterInput.GUARD)
        await t.ticks(gap)
        b.input.press(SRC, FighterInput.GUARD)
        await t.ticks(1)
        t.check(guard.is_guarding() and guard.is_parry_window_open() == (gap >= 20), "B released %d f: parry window must be %s" % [gap, "granted" if gap >= 20 else "refused"])
        await reset_both()
    # Spam de B toutes les 5 frames : jamais de fenêtre après la première.
    await place()
    var windows := 0
    for i in 6:
        b.input.press(SRC, FighterInput.GUARD)
        await t.ticks(1)
        if guard.is_parry_window_open():
            windows += 1
        await t.ticks(2)
        b.input.release(SRC, FighterInput.GUARD)
        await t.ticks(2)
    t.check(windows == 1, "Spamming B must grant a single parry window (got %d)" % windows)
    await t.ticks(1)
    b.input.press(SRC, FighterInput.GUARD)
    await t.ticks(3)
    t.check(a_hits_b().result == R.BLOCKED, "A spammed press gives a plain guard (blocked, not parried)")
    await reset_both()

## Projectile parable, sans renvoi ; le tireur n'est pas gelé ni étourdi (PROPOSITION).
func test_projectile() -> void:
    await place()
    b.input.press(SRC, FighterInput.GUARD)
    await t.ticks(2)
    var hit: RefCounted = a_hits_b(10, true)
    t.check(hit.result == R.PARRIED and b.health == 100, "A projectile must be parried (0 damage)")
    t.check(b.combat.hitstop_ticks == 8 and a.combat.hitstop_ticks == 0, "A parried projectile must freeze the parrier only")
    t.check(a.combat.guard.parry_stunned_ticks == 0 and a.combat.can_act(), "A parried projectile must not Parry-Stun the shooter (parry_stuns_projectile_shooter = false)")
    t.check(b.combat.guard.punish_target == null, "No Perfect Punish on a parried projectile")
    await reset_both()
    # Réglage activé : le tireur est étourdi.
    a.stats.parry_stuns_projectile_shooter = true
    b.stats.parry_stuns_projectile_shooter = true
    b.input.press(SRC, FighterInput.GUARD)
    await t.ticks(2)
    a_hits_b(10, true)
    t.check(a.combat.guard.parry_stunned_ticks == 45, "With parry_stuns_projectile_shooter, the shooter must be Parry-Stunned")
    a.stats.parry_stuns_projectile_shooter = false
    b.stats.parry_stuns_projectile_shooter = false
    await reset_both()

## Coup hérité (receive_hit, attacker null) : paré ou gardé sans erreur.
func test_legacy_null_attacker() -> void:
    await place()
    b.input.press(SRC, FighterInput.GUARD)
    await t.ticks(2)
    var results: Array = []
    var cb := func(_f, hit): results.append(hit.result)
    b.combat.hit_resolved.connect(cb)
    b.receive_hit(10, 1.0)
    await t.ticks(10)
    b.receive_hit(10, 1.0)
    t.check(results == [R.PARRIED, R.BLOCKED] and b.health == 100, "Legacy hits (attacker null) must be parried then blocked (got %s)" % [results])
    t.check(b.combat.guard.punish_target == null, "No punish target without an attacker")
    b.combat.hit_resolved.disconnect(cb)
    await reset_both()

## GRD-06 : 4 X qui touchent pendant le Parry-Stunned : 4e ×1,5, éjection, fin du stun.
func test_perfect_punish() -> void:
    await place()
    await parry_a()
    var damages: Array = []
    for i in 4:
        var hit: RefCounted = b_hits_a(4, i + 1)
        damages.append(hit.damage)
        if i < 3:
            t.check(hit.result == R.HIT and a.combat.guard.parry_stunned_ticks > 0 and a.stun_time * 60.0 >= a.combat.guard.parry_stunned_ticks - 0.01, "Hit %d must keep the victim Parry-Stunned" % (i + 1))
        await t.ticks(3)
    t.check(damages == [4, 4, 4, 6] and a.health == 82, "Perfect Punish: 4th X must deal x1.5 (got %s, hp %d)" % [damages, a.health])
    t.check(a.combat.guard.parry_stunned_ticks == 0 and a.combat.guard.parry_immunity_ticks > 0, "The 4th hit must end the Parry-Stunned and start the immunity")
    t.check(a.stun_time < 16.0 / 60.0 and a.global_position.y > 0.1, "The 4th hit must eject (y %.2f) with its own hitstun only" % a.global_position.y)
    t.check(b.combat.guard.punish_target == null, "The punish is over after the 4th hit")
    await reset_both()

## Plafond de 25 PV ; combo_index absent (coup hérité, #8 non fusionné) : comptage interne.
func test_punish_cap_and_fallback() -> void:
    await place()
    await parry_a()
    var damages: Array = []
    for i in 4:
        damages.append(b_hits_a(7, 0).damage)
        await t.ticks(2)
    t.check(damages == [7, 7, 7, 4] and a.health == 75, "Perfect Punish total must be capped at 25 (got %s)" % [damages])
    await reset_both()
    # Chaîne rompue (rang 1 puis 3) : pas de ×1,5.
    await parry_a()
    b_hits_a(4, 1)
    await t.ticks(2)
    var skipped: RefCounted = b_hits_a(4, 3)
    await t.ticks(2)
    var fourth: RefCounted = b_hits_a(4, 4)
    t.check(skipped.damage == 4 and fourth.damage == 4 and a.combat.guard.parry_stunned_ticks > 0, "A broken chain must not trigger the Perfect Punish")
    await reset_both()

## Hors fenêtre (stun fini) : le 4e coup est normal.
func test_punish_window_expires() -> void:
    await place()
    await parry_a()
    for i in 3:
        b_hits_a(2, i + 1)
        await t.ticks(2)
    await t.wait_until(func() -> bool: return a.combat.guard.parry_stunned_ticks == 0, 60)
    await t.ticks(1)
    var late: RefCounted = b_hits_a(2, 4)
    t.check(late.damage == 2 and not late.has_meta(&"perfect_punish_finisher"), "After the Parry-Stunned, the 4th hit must be a normal hit")
    await reset_both()

## B encore maintenu après la parade : X sort de la garde (exception §4).
func test_punish_from_held_guard() -> void:
    await place()
    var started: Array = []
    var cb := func(f): started.append(f)
    b.attack_started.connect(cb)
    await parry_a()
    t.check(b.combat.guard.is_guarding() and b.input.is_held(FighterInput.GUARD), "Setup: B still held after the parry")
    b.input.tap(SRC, FighterInput.ATTACK)
    await t.ticks(1)
    t.check(started == [b] and not b.combat.guard.blocks_actions(), "X during the punish window must leave the guard and attack (got %s)" % [started])
    await t.ticks(30)
    t.check(not b.combat.guard.is_guarding(), "B held since before the punish must not re-guard on its own")
    t.check(a.health == 100 - b.attack_damage, "The legacy X must land on the Parry-Stunned victim (hp %d)" % a.health)
    b.attack_started.disconnect(cb)
    await reset_both()

## GRD-07 : immunité de 3 s au Parry-Stunned après un Perfect Punish.
func test_immunity() -> void:
    await place()
    await parry_a()
    for i in 3:
        b_hits_a(2, i + 1)
        await t.ticks(2)
    b_hits_a(2, 4)
    t.check(a.combat.guard.parry_immunity_ticks == 180, "Immunity must last 180 ticks (got %d)" % a.combat.guard.parry_immunity_ticks)
    await t.wait_until(func() -> bool: return a.combat.can_act() and a.is_on_floor(), 120)
    b.input.release(SRC, FighterInput.GUARD)
    await t.ticks(25)
    var hit: RefCounted = await hit_at_frame(3)
    t.check(hit.result == R.PARRIED and a.combat.guard.parry_stunned_ticks == 0 and a.stun_time == 0.0, "An immune attacker must not be Parry-Stunned")
    t.check(b.combat.guard.punish_target == null or not b.combat.guard._punish_open(), "No Perfect Punish window against an immune attacker")
    await t.wait_until(func() -> bool: return a.combat.guard.parry_immunity_ticks == 0, 200)
    b.input.release(SRC, FighterInput.GUARD)
    await t.ticks(25)
    await hit_at_frame(3)
    t.check(a.combat.guard.parry_stunned_ticks == 45, "After the immunity, a parry must stun again")
    await reset_both()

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
    b.facing = -1.0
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
