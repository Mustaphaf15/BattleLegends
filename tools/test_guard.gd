extends SceneTree
## #9 — Garde (B maintenu) : activation 2 f, dégâts de garde, jauge, garde brisée,
## régénération, garde au sol seulement, immobilité, blockstun, relâchement en 4 f,
## et garde contre l'IA du bot. COMBAT_SPEC §8.1, TEST_MATRIX GRD-01 à GRD-03.

const TestHelpers = preload("res://tools/lib/test_helpers.gd")
const FighterInput = preload("res://scripts/input/fighter_input.gd")
const CombatTypes = preload("res://scripts/combat/combat_types.gd")
const AttackData = preload("res://scripts/combat/attack_data.gd")
const HitInfo = preload("res://scripts/combat/hit_info.gd")
const SRC := &"test_guard"
const R := CombatTypes.Result

var t: TestHelpers
var stage: Node3D
var a: CharacterBody3D
var b: CharacterBody3D

func _initialize() -> void:
    call_deferred("run_tests")

func run_tests() -> void:
    t = TestHelpers.new(self, "Guard")
    build_stage()
    t.check(await t.settle(a) and await t.settle(b), "Both fighters must land")
    # Le jeu livre guard_cost_per_damage = 1.0 (arbitrage S2, BAL-08). Les tests unitaires de
    # la jauge vérifient le mécanisme avec un facteur explicite de 3 (valeur de la spec §8.1).
    t.check(is_equal_approx(b.stats.guard_cost_per_damage, 1.0), "Shipped guard cost must be 1.0 x damage (BAL-08)")
    for f in [a, b]:
        f.stats.guard_cost_per_damage = 3.0
    await test_block_damage()
    await test_startup()
    await test_immobile()
    await test_blockstun_and_release()
    await test_meter_and_break()
    await test_regen()
    await test_ground_only()
    await test_hit_cancels_guard()
    stage.free()
    await test_against_bot()
    t.finish()

## B pressé puis maintenu au-delà de la Parry-Window : garde simple active.
func hold_guard(f: CharacterBody3D) -> void:
    f.input.press(SRC, FighterInput.GUARD)
    await t.ticks(f.stats.parry_window_ticks + 1)

func attack(damage: int, special := false) -> AttackData:
    var data := AttackData.new()
    data.damage = damage
    data.hitstun = 16
    data.blockstun = 10
    data.hitstop = 0
    data.knockback = Vector2(2.0, 0.0)
    data.is_special = special
    data.chip_ratio = 0.15 if special else 0.0
    return data

func strike(data: AttackData) -> int:
    return a.combat.deliver_hit(b, HitInfo.from_attack(data, a, 1.0))

func test_block_damage() -> void:
    await place()
    var guard: Node = b.combat.guard
    await hold_guard(b)
    t.check(guard.is_guarding() and guard.blocks_actions() and not guard.is_parry_window_open(), "Held B must guard once the parry window is over")
    t.check(b.action_state == "Block" and b.animation_state == "Block", "Guard must keep the Block pose")
    # Normal : 0 dégât, jauge −3 × dégâts, blockstun, recul de garde, pas de hitstun.
    t.check(strike(attack(10)) == R.BLOCKED, "A normal on a held guard must be BLOCKED")
    t.check(b.health == 100 and b.stun_time == 0.0, "A blocked normal must deal 0 damage and no hitstun (hp %d)" % b.health)
    t.check(is_equal_approx(guard.guard_meter, 70.0), "Guard meter must lose 3 x damage (got %.2f)" % guard.guard_meter)
    t.check(guard.blockstun_ticks == 10, "Blockstun must come from the hit, in ticks")
    t.check(is_equal_approx(b.recoil, 1.0), "Blocked hit must push back by knockback x guard_pushback_ratio (got %.2f)" % b.recoil)
    # Spécial : 15 % de dégâts de garde (chip_ratio du coup).
    t.check(strike(attack(20, true)) == R.BLOCKED and b.health == 97, "A blocked special must deal round(20 x 0.15) = 3 (hp %d)" % b.health)
    t.check(is_equal_approx(guard.guard_meter, 10.0), "Special cost must also be 3 x damage (got %.2f)" % guard.guard_meter)
    await reset_both()

## Activation 2 f après la pression (sans fenêtre de parade : pression anti-spam).
func test_startup() -> void:
    await place()
    var guard: Node = b.combat.guard
    b.input.tap(SRC, FighterInput.GUARD)
    await t.ticks(2)
    b.input.press(SRC, FighterInput.GUARD)
    await t.ticks(1)
    t.check(guard.is_guarding() and not guard.parry_armed, "A re-press after 1 f must guard without a parry window")
    var probe: RefCounted = HitInfo.from_attack(attack(10), a, 1.0)
    t.check(guard.resolve_incoming(probe) == R.HIT, "Guard frame 1 (age 0) must not block yet")
    await t.ticks(1)
    t.check(guard.resolve_incoming(probe) == R.HIT, "Guard frame 2 (age 1) must not block yet")
    await t.ticks(1)
    t.check(strike(attack(10)) == R.BLOCKED and b.health == 100, "Guard must be active 2 f after the press")
    await reset_both()

## Aucun déplacement ni saut en garde ; X et Y refusés.
func test_immobile() -> void:
    await place()
    var events: Array = []
    var on_attack := func(f): events.append(["attack", f])
    var on_special := func(f): events.append(["special", f])
    b.attack_started.connect(on_attack)
    b.special_started.connect(on_special)
    await hold_guard(b)
    var x0 := b.global_position.x
    var y0 := b.global_position.y
    b.input.set_axis(SRC, Vector2(1, 0))
    b.input.tap(SRC, FighterInput.JUMP)
    await t.ticks(20)
    t.check(absf(b.global_position.x - x0) < 0.001 and absf(b.global_position.y - y0) < 0.01, "A guarding fighter must neither move nor jump (dx %.3f dy %.3f)" % [b.global_position.x - x0, b.global_position.y - y0])
    b.input.tap(SRC, FighterInput.ATTACK)
    b.input.tap(SRC, FighterInput.SPECIAL)
    await t.ticks(1)
    t.check(events.is_empty(), "X and Y must be refused while guarding (got %s)" % [events])
    b.attack_started.disconnect(on_attack)
    b.special_started.disconnect(on_special)
    await reset_both()

## Blockstun : la garde tient même B relâché ; puis retour au neutre 4 f après.
func test_blockstun_and_release() -> void:
    await place()
    var guard: Node = b.combat.guard
    await hold_guard(b)
    strike(attack(10))
    b.input.release(SRC, FighterInput.GUARD)
    await t.ticks(9)
    t.check(guard.is_guarding() and guard.blocks_actions() and b.action_state == "Block", "Blockstun must keep the guard and the Block pose")
    await t.ticks(1)
    t.check(guard.state == guard.State.RELEASE, "After blockstun, released B must enter the release recovery")
    await reset_both()
    # Relâchement sans coup : 4 ticks bloqués (R..R+3), X accepté au tick R+4.
    var started: Array = []
    var cb := func(f): started.append(f)
    b.attack_started.connect(cb)
    await hold_guard(b)
    await t.ticks(5)
    b.input.release(SRC, FighterInput.GUARD)
    await t.ticks(3)
    t.check(guard.blocks_actions() and not guard.is_guarding() and b.action_state == "Block", "Release frames 1-3 must still block actions")
    b.input.tap(SRC, FighterInput.ATTACK)
    await t.ticks(1)
    t.check(started.is_empty() and guard.blocks_actions(), "X on release frame 4 must be refused")
    b.input.tap(SRC, FighterInput.ATTACK)
    await t.ticks(1)
    t.check(not guard.blocks_actions() and started == [b] and b.action_state == "Attack", "Back to neutral 4 f after the release: X on frame 5 must start (got %s)" % [started])
    b.attack_started.disconnect(cb)
    await reset_both()

## Jauge de 100, coût 3 × dégâts ; à 0 : Guard-Broken 60 f via apply_stun, jauge rendue.
func test_meter_and_break() -> void:
    await place()
    var guard: Node = b.combat.guard
    await hold_guard(b)
    t.check(strike(attack(12)) == R.BLOCKED and is_equal_approx(guard.guard_meter, 64.0), "1st block: 100 - 36")
    t.check(strike(attack(12)) == R.BLOCKED and is_equal_approx(guard.guard_meter, 28.0), "2nd block: 64 - 36")
    t.check(strike(attack(12)) == R.BLOCKED and guard.guard_meter == 0.0, "3rd block must empty the meter (and still be blocked)")
    t.check(b.health == 100, "The breaking hit is still guarded (no damage)")
    t.check(not guard.is_guarding() and guard.broken_ticks == 60, "Empty meter must break the guard for 60 f")
    t.check(is_equal_approx(b.stun_time, 1.0) and b.action_state == "Hit" and not b.combat.can_act(), "Guard-Broken must stun 60 ticks through apply_stun")
    t.check(strike(attack(12)) == R.HIT and b.health == 88, "A guard-broken fighter must take hits even with B held")
    await reset_both()
    await hold_guard(b)
    for i in 3:
        strike(attack(12))
    var acted_at := -1
    for i in 70:
        await t.ticks(1)
        if acted_at < 0 and b.combat.can_act():
            acted_at = i + 1
    print("Guard-Broken: free after %d ticks" % acted_at)
    t.check(acted_at == 60, "Guard-Broken must last 60 ticks (free after %d)" % acted_at)
    t.check(is_equal_approx(guard.guard_meter, b.stats.guard_meter_after_break), "Meter must be restored after the break (got %.2f)" % guard.guard_meter)
    t.check(guard.is_guarding(), "B still held after the break must guard again")
    await reset_both()

## Régénération : rien pendant 45 f sans coup gardé, puis 20/s.
func test_regen() -> void:
    await place()
    var guard: Node = b.combat.guard
    await hold_guard(b)
    strike(attack(12))
    await t.ticks(45)
    t.check(is_equal_approx(guard.guard_meter, 64.0), "No regen during the first 45 f (got %.3f)" % guard.guard_meter)
    await t.ticks(60)
    t.check(absf(guard.guard_meter - 84.0) < 0.01, "Regen must be 20 per second after 45 f (got %.3f)" % guard.guard_meter)
    await t.ticks(120)
    t.check(is_equal_approx(guard.guard_meter, 100.0), "Regen must stop at the max")
    await reset_both()

## Garde au sol uniquement ; B maintenu à l'atterrissage : garde simple.
func test_ground_only() -> void:
    await place()
    var guard: Node = b.combat.guard
    b.global_position.y = 2.5
    b.velocity = Vector3.ZERO
    await t.ticks(1)
    b.input.press(SRC, FighterInput.GUARD)
    await t.ticks(3)
    t.check(not b.is_on_floor() and not guard.is_guarding() and not guard.blocks_actions(), "No guard in the air")
    t.check(strike(attack(5)) == R.HIT and b.health == 95, "An airborne fighter holding B must be hit")
    b.combat.stun_time = 0.0
    t.check(await t.settle(b), "Must land")
    await t.ticks(2)
    t.check(guard.is_guarding() and not guard.parry_armed, "Landing with B held must guard, without a parry window")
    await reset_both()
    # Garde au sol, puis éjecté en l'air : la garde tombe.
    await hold_guard(b)
    b.motor.launch(Vector2(0.0, 6.0), 0)
    await t.ticks(3)
    t.check(not b.is_on_floor() and not guard.is_guarding() and not guard.blocks_actions(), "Leaving the ground must drop the guard")
    await reset_both()

## Un coup encaissé (démarrage non actif) annule la garde ; pas de garde en hitstun.
func test_hit_cancels_guard() -> void:
    await place()
    var guard: Node = b.combat.guard
    b.input.tap(SRC, FighterInput.GUARD)
    await t.ticks(2)
    b.input.press(SRC, FighterInput.GUARD)
    await t.ticks(1)
    t.check(strike(attack(5)) == R.HIT and not guard.is_guarding() and b.action_state == "Hit", "A hit in the guard startup must land and cancel the guard")
    await t.ticks(5)
    t.check(not guard.is_guarding() and b.action_state == "Hit", "No guard during hitstun (Hitstun -> Guard forbidden)")
    t.check(await t.wait_until(func() -> bool: return guard.is_guarding(), 30), "B still held after hitstun must guard again")
    await reset_both()

## L'IA du bot attaque ; Frost garde (0 dégât), puis pare au timing.
func test_against_bot() -> void:
    var arena := t.instance_arena(false)
    var frost: CharacterBody3D = arena.get_node("Frost")
    var bot: CharacterBody3D = arena.get_node("Bot")
    t.check(await t.settle(frost) and await t.settle(bot), "Arena fighters must land")
    frost.global_position = Vector3(-1.0, frost.global_position.y, 0)
    bot.global_position = Vector3(0.3, bot.global_position.y, 0)
    await t.ticks(2)
    var results: Array = []
    frost.combat.hit_resolved.connect(func(_f, hit): results.append(hit.result))
    frost.input.press(SRC, FighterInput.GUARD)
    bot.ai_enabled = true
    await t.ticks(150)
    var blocked := results.count(R.BLOCKED)
    t.check(blocked >= 2 and results.count(R.HIT) == 0 and frost.health == 100, "Frost guarding must block the bot's attacks without damage (results %s, hp %d)" % [results, frost.health])
    t.check(frost.combat.guard.guard_meter < 100.0, "Blocked bot hits must drain the guard meter")
    # Parade : B relâché ≥ 20 f, puis pressé quand le coup du bot arrive (≤ 5 ticks).
    # Avec #8 le bot enchaîne X sans pause : on le coupe pendant le relâchement anti-spam
    # (sinon Frost, sans garde, est touché et en hitstun au moment de parer).
    bot.ai_enabled = false
    frost.input.release(SRC, FighterInput.GUARD)
    t.check(await t.wait_until(func() -> bool: return frost.combat.can_act() and not bot.combat.is_busy(), 120), "Fixture: both fighters free before the parry")
    await t.ticks(25)
    bot.ai_enabled = true
    results.clear()
    var pressed := false
    var hp_before: int = frost.health
    for i in 200:
        if not pressed and bot.combat.attack_pending and bot.combat.attack_windup <= 4.0 / 60.0:
            frost.input.press(SRC, FighterInput.GUARD)
            pressed = true
        await t.ticks(1)
        if not results.is_empty():
            break
    t.check(results == [R.PARRIED] and frost.health == hp_before, "A timed B press must parry the bot without damage (results %s, hp %d -> %d)" % [results, hp_before, frost.health])
    t.check(bot.combat.guard.parry_stunned_ticks > 0 and not bot.combat.can_act() and bot.combat.hitstop_ticks > 0, "The parried bot must be frozen, then Parry-Stunned")
    var attacks := [0]
    bot.attack_started.connect(func(_f): attacks[0] += 1)
    await t.ticks(8 + 40)
    t.check(attacks[0] == 0, "A Parry-Stunned bot must not attack")
    t.free_node(arena)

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
