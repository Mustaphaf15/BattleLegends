extends SceneTree
## Issue #8 : attaques normales et combos (COMBAT_SPEC §5–§7, TEST_MATRIX CMB-01…CMB-11).
## Scène minimale (sol plein + deux combattants), plus l'arène 3D pour la régression
## « pas de coup à travers une plateforme ». Toutes les mesures sont en ticks (60 Hz).

const TestHelpers = preload("res://tools/lib/test_helpers.gd")
const FighterInput = preload("res://scripts/input/fighter_input.gd")
const CombatTypes = preload("res://scripts/combat/combat_types.gd")
const AttackData = preload("res://scripts/combat/attack_data.gd")
const HitInfo = preload("res://scripts/combat/hit_info.gd")
const OneWayPlatform = preload("res://scripts/one_way_platform.gd")
const FROST := "res://data/fighters/frost.tres"
const CINDER := "res://data/fighters/cinder_warden.tres"
const NAMES := ["x1", "x2", "x3", "up", "down", "air"]
const SRC := &"attacks_test"
const Phase = preload("res://scripts/fighter/fighter_combat.gd").Phase

## COMBAT_SPEC §6, Frost : startup, active, recovery, landing lag, dégâts, hitstun,
## blockstun, hitstop, avantage sur hit.
const FROST_TABLE := {
    "x1": [6, 3, 12, 0, 5, 16, 10, 4, 2],
    "x2": [7, 3, 14, 0, 6, 18, 11, 4, 2],
    "x3": [10, 4, 22, 0, 9, 26, 13, 6, 1],
    "up": [8, 5, 18, 0, 7, 20, 10, 4, -2],
    "down": [9, 4, 20, 0, 6, 22, 12, 4, -1],
    "air": [6, 6, 10, 6, 6, 16, 9, 4, null],
}

## Garde de test : résultat imposé.
const GUARD_DOUBLE := """
extends "res://scripts/fighter/fighter_guard.gd"
var forced := 0
func resolve_incoming(_hit: RefCounted) -> int:
    return forced
"""

var t: TestHelpers
var stage: Node3D
var a: CharacterBody3D
var b: CharacterBody3D
var hits: Array = []
var starts: Array = []

func _initialize() -> void:
    call_deferred("run_tests")

func run_tests() -> void:
    t = TestHelpers.new(self, "Attacks")
    build_stage()
    b.combat.hit_resolved.connect(func(_f, hit): hits.append(hit))
    a.attack_started.connect(func(_f): starts.append([a.combat.current_attack.id, a.combat.combo_index]))
    t.check(await t.settle(a) and await t.settle(b), "Both fighters must land")
    test_data()
    await test_frames()
    await test_active_window()
    await test_direction_mapping()
    await test_combo(FROST, 20)
    await test_combo(CINDER, 27)
    await test_cancel_rules()
    await test_buffer()
    await test_range()
    await test_height()
    await test_one_hit_per_activation()
    await test_frame_advantage()
    await test_hitstun_decay()
    await test_anti_infinite()
    await test_landing_lag()
    await test_facing_lock()
    t.free_node(stage)
    await test_arena_platform()
    t.finish()

# --- Données -------------------------------------------------------------------------

## Valeurs Frost de la spec §6 et proportion Cinder (startup = Frost + 1 tick depuis
## l'équilibrage du roster #16, au lieu de ×1,3 : docs/design/ROSTER_BALANCE.md ;
## recovery et landing lag ×1,2 arrondis, dégâts ×1,35 arrondis, hitstun +2).
func test_data() -> void:
    var frost: Resource = load(FROST)
    var cinder: Resource = load(CINDER)
    for name in NAMES:
        var f: AttackData = frost.get("attack_" + name)
        var c: AttackData = cinder.get("attack_" + name)
        var row: Array = FROST_TABLE[name]
        t.check(f != null and c != null and f.id == StringName(name) and c.id == StringName(name), "%s must exist for both fighters" % name)
        var got := [f.startup, f.active, f.recovery, f.landing_lag, f.damage, f.hitstun, f.blockstun, f.hitstop]
        t.check(got == row.slice(0, 8), "Frost %s frame data must match COMBAT_SPEC §6 (got %s)" % [name, got])
        if row[8] != null:
            var advantage: int = f.hitstun - (f.active - 1 + f.recovery)
            t.check(advantage == row[8], "Frost %s on-hit advantage must be %+d (got %+d)" % [name, row[8], advantage])
        t.check(c.startup == f.startup + 1, "Cinder %s startup must be Frost + 1 tick (#16 balance)" % name)
        t.check(c.recovery == roundi(f.recovery * 1.2) and c.landing_lag == roundi(f.landing_lag * 1.2), "Cinder %s recovery and landing lag must be x1.2" % name)
        t.check(c.damage == roundi(f.damage * 1.35), "Cinder %s damage must be x1.35" % name)
        t.check(c.hitstun == f.hitstun + 2, "Cinder %s hitstun must be +2" % name)
        t.check(c.active == f.active and c.blockstun == f.blockstun and c.hitstop == f.hitstop, "Cinder %s keeps active, blockstun and hitstop" % name)
        t.check(c.hitbox_center == f.hitbox_center and c.hitbox_size == f.hitbox_size and c.cancel_into == f.cancel_into, "Cinder %s keeps hitbox and cancels" % name)
    t.check(frost.attack_x1.cancel_into == [&"x2"] and frost.attack_x2.cancel_into == [&"x3"] and frost.attack_x3.cancel_into.is_empty(), "Chain must be X1 -> X2 -> X3")
    t.check(frost.attack_x3.knockback.x > frost.attack_x1.knockback.x, "X3 must eject harder than X1")

# --- Frames --------------------------------------------------------------------------

## Phases observées tick par tick sur un coup dans le vide (CMB-01).
func test_frames() -> void:
    for name in ["x1", "x2", "x3", "up", "down"]:
        await place(0.0, 8.0)
        var attack: AttackData = a.stats.get("attack_" + name)
        if name in ["x1", "up", "down"]:
            press(Vector2(0, 1) if name == "up" else (Vector2(0, -1) if name == "down" else Vector2.ZERO))
            await t.ticks(1)
        else:
            # X2 et X3 ne s'atteignent qu'en annulation : départ direct pour mesurer leurs frames.
            a.combat._start_attack(attack, false, Vector2.ZERO)
        t.check(a.combat.current_attack == attack and a.combat.attack_tick == 0, "%s must start at tick 0" % name)
        var counts := await count_phases()
        t.check(counts == [attack.startup, attack.active, attack.recovery], "%s phases must be startup/active/recovery %s (got %s)" % [name, [attack.startup, attack.active, attack.recovery], counts])
        a.input.set_axis(SRC, Vector2.ZERO)
    # X aérien : lancé juste après le décollage, il se termine en l'air (pas de landing lag).
    await place(0.0, 8.0)
    a.input.tap(SRC, FighterInput.JUMP)
    await t.ticks(3)
    t.check(not a.is_on_floor(), "Fixture: airborne")
    press()
    await t.ticks(1)
    t.check(a.combat.current_attack == a.stats.attack_air, "X in the air must be the aerial attack")
    var air: AttackData = a.stats.attack_air
    var air_counts := await count_phases()
    t.check(air_counts == [air.startup, air.active, air.recovery], "Aerial phases must match its data (got %s)" % [air_counts])
    t.check(a.combat.landing_lag_ticks == 0 and not a.is_on_floor(), "An aerial attack over in the air has no landing lag")
    await t.settle(a)

## Compte les ticks passés dans chaque phase jusqu'au retour au neutre.
func count_phases() -> Array:
    var counts := [0, 0, 0]
    for _i in 120:
        match a.combat.attack_phase():
            Phase.STARTUP: counts[0] += 1
            Phase.ACTIVE: counts[1] += 1
            Phase.RECOVERY: counts[2] += 1
            _: break
        await t.ticks(1)
    return counts

## La hitbox ne touche que pendant les frames actives, au premier tick actif exactement.
func test_active_window() -> void:
    for name in ["x1", "up", "down"]:
        await place(0.0, 1.2)
        var attack: AttackData = a.stats.get("attack_" + name)
        press(Vector2(0, 1) if name == "up" else (Vector2(0, -1) if name == "down" else Vector2.ZERO))
        await t.ticks(1)
        await t.ticks(attack.startup - 1)
        t.check(b.health == 100 and a.combat.attack_tick == attack.startup - 1, "%s must not hit during startup" % name)
        await t.ticks(1)
        t.check(b.health == 100 - attack.damage, "%s must hit on its first active tick (%d)" % [name, attack.startup])
        a.input.set_axis(SRC, Vector2.ZERO)
    var x1: AttackData = a.stats.attack_x1
    # Cible entrée au dernier tick actif : touchée.
    await place(0.0, 8.0)
    press()
    await t.ticks(1)
    await wait_attack_tick(x1.startup + x1.active - 2)
    b.global_position.x = 1.2
    await t.ticks(1)
    t.check(b.health == 100 - x1.damage, "A target entering on the last active tick must be hit")
    # Cible entrée au premier tick de recovery : pas touchée.
    await place(0.0, 8.0)
    press()
    await t.ticks(1)
    await wait_attack_tick(x1.startup + x1.active - 1)
    b.global_position.x = 1.2
    await t.ticks(1)
    t.check(a.combat.attack_phase() == Phase.RECOVERY and b.health == 100, "Recovery must not hit")
    await t.ticks(30)

func test_direction_mapping() -> void:
    await place(0.0, 8.0)
    var c: Node = a.combat
    t.check(c._attack_for(Vector2(0, 0.6), false) == a.stats.attack_up, "(0, 0.6) must be Up+X")
    t.check(c._attack_for(Vector2(0.3, -0.6), false) == a.stats.attack_down, "(0.3, -0.6) must be Down+X")
    t.check(c._attack_for(Vector2(0.5, 0.5), false) == a.stats.attack_x1, "A tied diagonal must stay neutral X")
    t.check(c._attack_for(Vector2(0, 0.4), false) == a.stats.attack_x1, "Below the threshold must stay neutral X")
    t.check(c._attack_for(Vector2(0, -1), true) == a.stats.attack_air, "Any X in the air must be the aerial")

# --- Combos --------------------------------------------------------------------------

## X spammé au contact : X1-X2-X3 garanti, 20 dégâts (Frost) / 27 (Cinder) (CMB-02).
func test_combo(stats_path: String, expected: int) -> void:
    a.stats = load(stats_path)
    await place(0.0, 1.2)
    hits.clear()
    starts.clear()
    var actionable_between := false
    var stops: Array = []
    for _i in 120:
        press()
        await t.ticks(1)
        if hits.size() == 1 or hits.size() == 2:
            actionable_between = actionable_between or b.combat.can_act()
        if stops.size() < hits.size():
            stops.append(a.combat.hitstop_ticks)
        if hits.size() >= 3:
            break
    var label := String(a.stats.id)
    t.check(hits.size() == 3, "%s X-X-X must land 3 hits (got %d)" % [label, hits.size()])
    if hits.size() == 3:
        var ids := hits.map(func(h): return h.attack.id)
        var ranks := hits.map(func(h): return h.combo_index)
        var total := 0
        for h in hits:
            total += h.damage
        t.check(ids == [&"x1", &"x2", &"x3"] and ranks == [1, 2, 3], "%s chain must be X1/X2/X3 with combo_index 1/2/3 (got %s %s)" % [label, ids, ranks])
        t.check(total == expected and b.health == 100 - expected, "%s X-X-X must deal %d (got %d)" % [label, expected, total])
        t.check(not actionable_between, "%s target must never be actionable inside the combo" % label)
        var base: Array = [a.stats.attack_x1.hitstun, a.stats.attack_x2.hitstun - 2, a.stats.attack_x3.hitstun - 4]
        t.check(hits.map(func(h): return h.hitstun) == base, "%s hitstun decay along the chain must give %s" % [label, base])
        t.check(stops == [4, 4, 6], "Hitstop must be 4/4/6 ticks (got %s)" % [stops])
    a.stats = load(FROST)
    await t.ticks(60)

## Annulation seulement si le coup a touché ou a été gardé (CMB-03).
func test_cancel_rules() -> void:
    var x1: AttackData = a.stats.attack_x1
    # Dans le vide : X2 refusé, le X suivant est un nouveau X1, à la fin de la recovery.
    await place(0.0, 8.0)
    starts.clear()
    press()
    await t.ticks(1)
    for _i in x1.total_ticks() + 2:
        press()
        await t.ticks(1)
    t.check(starts.size() >= 2 and starts[1] == [&"x1", 1], "A whiffed X1 must not cancel into X2 (got %s)" % [starts])
    await t.ticks(30)
    # Gardé : annulation autorisée.
    for case in [[CombatTypes.Result.BLOCKED, true], [CombatTypes.Result.PARRIED, false], [CombatTypes.Result.HIT, true]]:
        await place(0.0, 1.2)
        var guard_double: GDScript = null
        if case[0] != CombatTypes.Result.HIT:
            guard_double = GDScript.new()
            guard_double.source_code = GUARD_DOUBLE
            guard_double.reload()
            b.combat.guard.set_script(guard_double)
            b.combat.guard.forced = case[0]
        starts.clear()
        press()
        await t.ticks(1)
        for _i in x1.total_ticks() + 2:
            press()
            await t.ticks(1)
        var chained: bool = starts.size() >= 2 and starts[1] == [&"x2", 2]
        t.check(chained == case[1], "%s X1 must %s cancel into X2 (got %s)" % [CombatTypes.result_name(case[0]), "" if case[1] else "not", starts])
        if guard_double != null:
            b.combat.guard.set_script(load("res://scripts/fighter/fighter_guard.gd"))
        await t.ticks(60)

## Tampon X de 6 ticks.
func test_buffer() -> void:
    var x1: AttackData = a.stats.attack_x1
    var total := x1.total_ticks()
    for case in [[total - 6, true], [total - 7, false]]:
        await place(0.0, 8.0)
        starts.clear()
        press()
        await t.ticks(1)
        await wait_attack_tick(case[0] - 1)
        press()
        await t.ticks(1)
        t.check(starts.size() == 1, "A buffered press must wait for the recovery end")
        await wait_attack_tick(total - 1)
        await t.ticks(1)
        t.check((starts.size() == 2 and a.combat.attack_tick == 0) == case[1], "X pressed %d ticks before the end must %s" % [total - case[0], "start on the first free tick" if case[1] else "expire"])
        await t.ticks(30)
    # Sur touche : pressé pendant l'active, X2 part au premier tick de recovery.
    await place(0.0, 1.2)
    starts.clear()
    press()
    await t.ticks(1)
    await t.wait_until(func() -> bool: return b.health < 100, 10)
    press()
    var last_x1_tick := 0
    for _i in 20:
        await t.ticks(1)
        if a.combat.current_attack == x1:
            last_x1_tick = a.combat.attack_tick
        if starts.size() == 2:
            break
    t.check(starts.size() == 2 and starts[1] == [&"x2", 2] and last_x1_tick == x1.startup + x1.active - 1, "X buffered during the active frames must cancel on the first recovery tick (last X1 tick %d)" % last_x1_tick)
    await t.ticks(60)

# --- Géométrie -----------------------------------------------------------------------

## Portée réelle de X1 : la hitbox (bord à 1,30 m) doit chevaucher la hurtbox (CMB-05, CMB-07).
func test_range() -> void:
    for case in [[1.2, true], [1.7, true], [1.8, false], [2.5, false], [-0.6, false]]:
        await place(0.0, case[0])
        press()
        await t.ticks(12)
        t.check((b.health < 100) == case[1], "X1 on a target at %.1f m must %s" % [case[0], "hit" if case[1] else "miss"])
        await t.ticks(20)

## Hauteur (CMB-04) : cible 1,5 m plus haut, sur un support : X et Bas+X ratent, Haut+X touche.
func test_height() -> void:
    var ledge := add_box(Vector3(31.2, 1.25, 0), Vector3(1.0, 0.5, 2.0))
    for case in [[Vector2.ZERO, false], [Vector2(0, -1), false], [Vector2(0, 1), true]]:
        await place(30.0, 8.0)
        b.global_position = Vector3(31.2, 1.55, 0)
        await t.settle(b)
        t.check(absf(b.global_position.y - 1.5) < 0.05, "Fixture: target standing 1.5 m higher")
        press(case[0])
        await t.ticks(14)
        t.check((b.health < 100) == case[1], "Move %s on a target 1.5 m above must %s" % [case[0], "hit" if case[1] else "miss"])
        a.input.set_axis(SRC, Vector2.ZERO)
        await t.ticks(30)
    ledge.free()

## Une cible au plus une fois par activation (CMB-06), même sur 3 à 6 frames actives.
func test_one_hit_per_activation() -> void:
    for move in [Vector2.ZERO, Vector2(0, 1)]:
        await place(0.0, 1.2)
        hits.clear()
        press(move)
        await t.ticks(40)
        t.check(hits.size() == 1, "One activation must hit once (move %s, got %d)" % [move, hits.size()])
        a.input.set_axis(SRC, Vector2.ZERO)
        await t.ticks(20)

## Avantage sur hit mesuré en ticks propres (CMB-10) : stun de la cible − ticks occupés
## de l'attaquant après le coup = hitstun − (active − 1 + recovery).
func test_frame_advantage() -> void:
    for name in ["x1", "up", "down"]:
        await place(0.0, 1.2)
        var attack: AttackData = a.stats.get("attack_" + name)
        press(Vector2(0, 1) if name == "up" else (Vector2(0, -1) if name == "down" else Vector2.ZERO))
        await t.ticks(1)
        a.input.set_axis(SRC, Vector2.ZERO)
        t.check(a.combat.current_attack == attack, "Fixture: %s started" % name)
        await t.wait_until(func() -> bool: return b.health < 100, 20)
        var stunned := 0
        var busy := 0
        var a_free := false
        var b_free := false
        for _i in 80:
            var a_frozen: bool = a.combat.hitstop_ticks > 0
            var b_frozen: bool = b.combat.hitstop_ticks > 0
            await t.ticks(1)
            if not a_frozen and not a_free:
                if a.combat.current_attack == null:
                    a_free = true
                else:
                    busy += 1
            if not b_frozen and not b_free:
                if b.combat.can_act():
                    b_free = true
                else:
                    stunned += 1
            if a_free and b_free:
                break
        var expected: int = attack.hitstun - (attack.active - 1 + attack.recovery)
        t.check(stunned == attack.hitstun, "%s target must stay stunned exactly %d own ticks (got %d)" % [name, attack.hitstun, stunned])
        t.check(stunned - busy == expected, "%s on-hit advantage must be %+d (got %+d)" % [name, expected, stunned - busy])
        await t.ticks(20)

# --- Anti-infini ---------------------------------------------------------------------

func test_hitstun_decay() -> void:
    var x1: AttackData = a.stats.attack_x1
    # Plancher de 8 ticks.
    await place(0.0, 1.2)
    hits.clear()
    b.combat.combo_hits_taken = 10
    press()
    await t.wait_until(func() -> bool: return hits.size() == 1, 20)
    t.check(hits.size() == 1 and hits[0].hitstun == 8, "Decayed hitstun must not go under 8 ticks (got %s)" % [hits.map(func(h): return h.hitstun)])
    # Jamais au-dessus du hitstun d'origine quand il est plus court que le plancher.
    var short := AttackData.new()
    short.hitstun = 5
    short.hitstop = 0
    short.knockback = Vector2.ZERO
    b.combat.combo_hits_taken = 3
    a.combat.deliver_hit(b, HitInfo.from_attack(short, a, 1.0))
    t.check(hits.back().hitstun == 5, "A hitstun shorter than the floor must stay as is")
    # Retour au neutre : 10 ticks actionnables remettent le compteur à zéro.
    await t.wait_until(func() -> bool: return b.combat.can_act(), 60)
    await t.ticks(8)
    t.check(b.combat.combo_hits_taken > 0, "9 actionable ticks must not reset the decay counter")
    await t.ticks(2)
    t.check(b.combat.combo_hits_taken == 0, "10 actionable ticks must reset the decay counter")
    await t.ticks(30)
    await place(0.0, 1.2)
    hits.clear()
    press()
    await t.wait_until(func() -> bool: return hits.size() == 1, 20)
    t.check(hits.size() == 1 and hits[0].hitstun == x1.hitstun, "A fresh X1 must use its full hitstun")
    await t.ticks(40)

## X spammé sur une cible passive maintenue à portée : après X3 la cible n'est pas reprise
## avant 10 ticks actionnables ; aucune séquence de plus de 4 coups sans 10 ticks
## actionnables (CMB-11, BAL-05).
func test_anti_infinite() -> void:
    await place(0.0, 1.2)
    hits.clear()
    var protected_seen := false
    for _i in 400:
        press()
        await t.ticks(1)
        b.global_position.x = a.global_position.x + 1.2
        b.recoil = 0.0
        protected_seen = protected_seen or b.combat.chain_protected
    t.check(protected_seen, "X3 must protect its target against a ground chain")
    t.check(hits.size() >= 6, "Fixture: the attacker resumes after the protection (%d hits)" % hits.size())
    var run := 0
    var longest := 0
    var after_finisher_ok := true
    var previous: RefCounted = null
    for i in hits.size():
        var gap: int = hits[i].get_meta("actionable", 0)
        if previous != null and previous.attack.id == &"x3" and gap < 10:
            after_finisher_ok = false
        run = 1 if gap >= 10 else run + 1
        longest = maxi(longest, run)
        previous = hits[i]
    print("BAL-05 hits: ", hits.map(func(h): return "%s/%d" % [h.attack.id, h.get_meta("actionable", 0)]))
    t.check(after_finisher_ok, "No ground hit after X3 before 10 actionable ticks")
    t.check(longest <= 4, "No sequence of more than 4 hits without 10 actionable ticks (longest %d)" % longest)
    await t.ticks(60)

# --- Aérien, facing ------------------------------------------------------------------

## X aérien qui atterrit : 6 ticks de landing lag, puis X redevient possible (CMB-08).
func test_landing_lag() -> void:
    await place(0.0, 8.0)
    a.input.tap(SRC, FighterInput.JUMP)
    await t.ticks(2)
    t.check(await t.wait_until(func() -> bool: return a.velocity.y < 0.0 and a.global_position.y < 0.9, 90), "Fixture: falling close to the ground")
    press()
    await t.ticks(1)
    t.check(a.combat.current_attack == a.stats.attack_air, "Fixture: aerial attack started")
    t.check(await t.wait_until(func() -> bool: return a.combat.attack_phase() == Phase.LANDING_LAG, 30), "Landing during an aerial must start the landing lag")
    var lag := 0
    starts.clear()
    while a.combat.attack_phase() == Phase.LANDING_LAG and lag < 30:
        lag += 1
        press()
        await t.ticks(1)
    t.check(lag == a.stats.attack_air.landing_lag, "Landing lag must last %d ticks (got %d)" % [a.stats.attack_air.landing_lag, lag])
    t.check(starts == [[&"x1", 1]], "X must be accepted on the first tick after the landing lag (got %s)" % [starts])
    await t.ticks(40)

## Facing verrouillé de la startup à la fin des frames actives (§6).
func test_facing_lock() -> void:
    # Reculer pendant la startup ne retourne pas le coup : la cible devant est touchée.
    await place(0.0, 1.2)
    press(Vector2(-0.3, 0))
    var locked := true
    for _i in a.stats.attack_x1.startup + a.stats.attack_x1.active:
        await t.ticks(1)
        locked = locked and a.combat._attack_facing == 1.0 and a.combat.is_facing_locked()
    t.check(locked and b.health < 100, "Backing off during the startup must keep the attack forward")
    await t.wait_until(func() -> bool: return a.combat.attack_phase() == Phase.RECOVERY, 20)
    await t.ticks(1)
    t.check(not a.combat.is_facing_locked() and a.facing == -1.0, "The facing must follow the movement again in recovery")
    a.input.set_axis(SRC, Vector2.ZERO)
    await t.ticks(30)
    # Cible derrière : ratée, même si l'IA ou l'entrée retourne le combattant.
    await place(0.0, -1.2)
    press()
    await t.ticks(1)
    for _i in a.stats.attack_x1.startup + 2:
        a.facing = -1.0
        await t.ticks(1)
    t.check(b.health == 100, "Turning after the start must not redirect the hitbox")
    await t.ticks(30)
    # Se retourner au lancement (axe franc) est permis.
    await place(0.0, -1.2)
    press(Vector2(-0.6, 0))
    await t.ticks(1)
    a.input.set_axis(SRC, Vector2.ZERO)
    await t.ticks(10)
    t.check(b.health < 100 and a.combat._attack_facing == -1.0, "A clear direction at the press must turn the attack")
    await t.ticks(30)

## Correctif historique dans l'arène : Bot sur LeftPlatform, Frost dessous ; aucun
## normal au sol (X-X-X, Bas+X) ne le touche à travers la plateforme.
func test_arena_platform() -> void:
    var arena := t.instance_arena()
    var frost: CharacterBody3D = arena.get_node("Frost")
    var bot: CharacterBody3D = arena.get_node("Bot")
    var platform: Node3D = arena.get_node("LeftPlatform")
    var top: float = OneWayPlatform.box_top(platform)
    var cx: float = OneWayPlatform.box_center_x(platform)
    bot.global_position = Vector3(cx, top + 0.05, 0)
    frost.global_position = Vector3(cx - 1.0, 0.55, 0)
    await t.ticks(20)
    t.check(absf(bot.global_position.y - top) < 0.05 and frost.is_on_floor(), "Fixture: Bot on LeftPlatform, Frost below")
    frost.facing = 1.0
    for move in [Vector2.ZERO, Vector2(0, -1)]:
        for _i in 70:
            frost.input.set_axis(SRC, move)
            frost.input.tap(SRC, FighterInput.ATTACK)
            await t.ticks(1)
    frost.input.release_all()
    t.check(bot.health == 100, "No ground normal may hit a target standing on the platform above (Bot %d)" % bot.health)
    t.free_node(arena)

# --- Outils --------------------------------------------------------------------------

func press(move := Vector2.ZERO) -> void:
    a.input.set_axis(SRC, move)
    a.input.tap(SRC, FighterInput.ATTACK)

func wait_attack_tick(tick: int) -> void:
    await t.wait_until(func() -> bool: return a.combat.attack_tick >= tick and a.combat.hitstop_ticks == 0, 60)

func place(ax: float, bx: float) -> void:
    for f in [a, b]:
        f.reset_fighter()
        f.input.release_all()
        f.velocity = Vector3.ZERO
        f.recoil = 0.0
    a.global_position = Vector3(ax, 0.0, 0)
    b.global_position = Vector3(bx, 0.0, 0)
    a.facing = 1.0
    b.facing = -1.0
    await t.ticks(2)
    hits.clear()

func build_stage() -> void:
    stage = Node3D.new()
    add_box(Vector3(0, -0.5, 0), Vector3(120, 1, 4))
    a = spawn(Vector3(0, 0.3, 0))
    b = spawn(Vector3(1.2, 0.3, 0))
    a.opponent = b
    b.opponent = a
    root.add_child(stage)
    # Ticks actionnables avant chaque coup, relevés au moment du coup (BAL-05).
    b.combat.hit_resolved.connect(func(_f, hit): hit.set_meta("actionable", b.combat.actionable_before_last_hit))

func add_box(at: Vector3, size: Vector3) -> StaticBody3D:
    var body := StaticBody3D.new()
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = size
    shape.shape = box
    body.add_child(shape)
    body.position = at
    stage.add_child(body)
    return body

func spawn(at: Vector3) -> CharacterBody3D:
    var f: CharacterBody3D = load("res://scenes/fighter_3d.tscn").instantiate()
    f.ai_enabled = false
    f.position = at
    f.spawn_position = at
    stage.add_child(f)
    return f
