extends SceneTree
## #10 : spéciaux Y de Frost et de Cinder Warden (COMBAT_SPEC §9, COMBAT_CONTRACT §5).
## Scène minimale : un sol plein, Frost (a) et Cinder Warden (b), IA coupée.
## Couvre : déclenchement par direction, dégâts, cooldowns, projectiles (une touche,
## durée de vie bornée, nettoyage au reset et en fin de manche), dash ≈ 4 m, une fois
## par vol, mur contre projectile, interruption, ralenti non cumulable, armure, anti-infini.

const TestHelpers = preload("res://tools/lib/test_helpers.gd")
const FighterInput = preload("res://scripts/input/fighter_input.gd")
const CombatTypes = preload("res://scripts/combat/combat_types.gd")
const AttackData = preload("res://scripts/combat/attack_data.gd")
const HitInfo = preload("res://scripts/combat/hit_info.gd")
const SpecialData = preload("res://scripts/combat/special_data.gd")
const SRC := &"specials_test"
const CINDER := "res://data/fighters/cinder_warden.tres"

const UP := Vector2(0, 1)
const DOWN := Vector2(0, -1)
const FORWARD := Vector2(1, 0)
const NEUTRAL := Vector2.ZERO

## Garde de test : renvoie ARMORED quand le porteur a l'armure de son spécial
## (interface proposée à #9 : combat.specials.has_armor()).
const ARMOR_GUARD := """
extends "res://scripts/fighter/fighter_guard.gd"
func resolve_incoming(hit: RefCounted) -> int:
    if combat.specials.has_armor():
        return 3
    return 0
"""

const KITS := {
    &"frost": {&"neutral": "Éclat de givre", &"side": "Glissade de glace", &"up": "Ascension cristalline", &"down": "Mur de glace"},
    &"cinder_warden": {&"neutral": "Braise lancée", &"side": "Charge du marteau", &"up": "Éruption", &"down": "Frappe sismique"},
}

var t: TestHelpers
var stage: Node3D
var a: CharacterBody3D  # Frost
var b: CharacterBody3D  # Cinder Warden

func _initialize() -> void:
    call_deferred("run_tests")

func run_tests() -> void:
    t = TestHelpers.new(self, "Specials")
    build_stage()
    t.check(await t.settle(a) and await t.settle(b), "Both fighters must land")
    test_kits()
    await test_frost_shard()
    await test_frost_glide()
    await test_frost_ascent()
    await test_frost_wall()
    await test_cinder_ember()
    await test_cinder_hammer()
    await test_cinder_eruption()
    await test_cinder_seismic()
    await test_projectile_lifetime_and_cleanup()
    await test_interruption()
    await test_slow_not_cumulative()
    await test_anti_infinite()
    t.finish()

# --- données -------------------------------------------------------------------------

func test_kits() -> void:
    for f in [a, b]:
        var sp: Node = f.combat.specials
        var kit: Dictionary = KITS[f.stats.id]
        for slot in kit:
            var data: SpecialData = sp.special_for(slot)
            t.check(data != null and data.display_name == kit[slot], "%s %s must be %s" % [f.stats.id, slot, kit[slot]])
            if data != null:
                t.check(data.is_special and data.startup >= 1, "%s must be a special with a startup" % data.id)
    var sp: Node = a.combat.specials
    t.check(sp.slot_for(NEUTRAL) == &"neutral" and sp.slot_for(Vector2(0.3, 0.2)) == &"neutral", "Small stick must give the neutral special")
    t.check(sp.slot_for(FORWARD) == &"side" and sp.slot_for(Vector2(-1, 0)) == &"side", "Left/right must give the side special")
    t.check(sp.slot_for(UP) == &"up" and sp.slot_for(Vector2(0.6, 0.7)) == &"up", "Up (|y| >= |x|) must give the up special")
    t.check(sp.slot_for(DOWN) == &"down" and sp.slot_for(Vector2(-0.6, -0.7)) == &"down", "Down must give the down special")

# --- Frost ---------------------------------------------------------------------------

func test_frost_shard() -> void:
    await place(0.0, 4.0)
    var data: SpecialData = a.combat.specials.special_for(&"neutral")
    var shots := spy_projectiles(a)
    t.check(await press_special(a, NEUTRAL) and a.combat.specials.active_slot == &"neutral", "Y must start Frost's neutral special")
    t.check(a.combat.specials.is_busy() and a.action_state == "Parry", "Shard: busy with the Parry pose")
    a.request_attack()
    t.check(not a.attack_pending, "X must be refused while a special is busy")
    await t.ticks(data.startup - 2)
    t.check(shots.is_empty(), "No projectile before the startup ends")
    t.check(await t.wait_until(func() -> bool: return shots.size() == 1, 3), "Shard must spawn after %d startup ticks" % data.startup)
    t.check(await t.wait_until(func() -> bool: return b.health < 100, 30), "Shard must reach a target 4 m ahead")
    t.check(b.health == 100 - data.damage, "Shard must deal %d (hp %d)" % [data.damage, b.health])
    t.check(shots[0].hit_result == CombatTypes.Result.HIT and shots[0].dead, "Shard must stop on its single hit")
    t.check(b.combat.specials.is_slowed() and is_equal_approx(b.combat.specials.move_speed_multiplier(), 0.8) and is_equal_approx(b.motor.speed_multiplier(), 0.8), "Shard must slow the target by 20 %% (x%.2f)" % b.motor.speed_multiplier())
    t.check(a.combat.hitstop_ticks == 0, "A projectile hit must not freeze its shooter")
    await check_cooldown(a, NEUTRAL, data)
    await reset_both()

func test_frost_glide() -> void:
    # Distance : aucune cible devant.
    await place(0.0, -20.0)
    var data: SpecialData = a.combat.specials.special_for(&"side")
    var x0 := a.global_position.x
    t.check(await press_special(a, FORWARD) and a.combat.specials.active_slot == &"side", "Side+Y must start Frost's glide")
    await t.wait_until(func() -> bool: return not a.combat.specials.is_busy(), 60)
    var dash := a.global_position.x - x0
    t.check(dash > 3.7 and dash < 4.3, "Glide must dash about 4 m (got %.2f)" % dash)
    # Dégâts : cible 2,5 m devant.
    await reset_both()
    await place(0.0, 2.5)
    a.combat.specials.cooldowns.clear()
    t.check(await press_special(a, FORWARD), "Glide must start again")
    t.check(await t.wait_until(func() -> bool: return b.health < 100, 40), "Glide must hit a target on its path")
    t.check(b.health == 100 - data.damage, "Glide must deal %d once (hp %d)" % [data.damage, b.health])
    t.check(not b.combat.specials.is_slowed(), "Only the shard slows")
    await check_cooldown(a, FORWARD, data)
    await reset_both()
    # Côté arrière : le dash part dans le sens du stick.
    await place(0.0, 20.0)
    x0 = a.global_position.x
    await press_special(a, Vector2(-1, 0))
    await t.wait_until(func() -> bool: return not a.combat.specials.is_busy(), 60)
    t.check(a.global_position.x - x0 < -3.7, "Back+Y must glide backwards")
    await reset_both()

func test_frost_ascent() -> void:
    await place(0.0, 0.8)
    var data: SpecialData = a.combat.specials.special_for(&"up")
    var y0 := a.global_position.y
    t.check(await press_special(a, UP) and a.combat.specials.active_slot == &"up", "Up+Y must start Frost's ascent")
    var peak := y0
    for _i in 50:
        await t.ticks(1)
        peak = maxf(peak, a.global_position.y)
    t.check(b.health == 100 - data.damage, "Ascent must deal %d once (hp %d)" % [data.damage, b.health])
    t.check(peak - y0 > 3.2 and peak - y0 < 3.9, "Ascent must rise about 3.5 m (got %.2f)" % (peak - y0))
    t.check(data.cooldown_ticks == 0 and data.once_per_air, "Ascent: no cooldown, once per flight")
    await check_once_per_air(a, data)
    await reset_both()

func test_frost_wall() -> void:
    # Cinder lance une braise en cloche vers Frost ; le mur de glace la détruit.
    await place(0.0, 5.0)
    b.facing = -1.0
    var walls := spy_projectiles(a)
    var embers := spy_projectiles(b)
    var data: SpecialData = a.combat.specials.special_for(&"down")
    t.check(await press_special(a, DOWN) and a.combat.specials.active_slot == &"down", "Down+Y must start Frost's ice wall")
    t.check(await t.wait_until(func() -> bool: return walls.size() == 1, data.startup + 2), "Ice wall must appear after its startup")
    var wall: Dictionary = walls[0]
    t.check(wall.is_barrier and is_equal_approx(pos_of(wall).x, 1.1), "Ice wall stands 1.1 m ahead")
    await press_special(b, NEUTRAL)
    t.check(await t.wait_until(func() -> bool: return embers.size() == 1 and embers[0].dead, 90), "The ember must be destroyed")
    t.check(a.health == 100 and embers[0].hit_result == -1, "The wall must block the projectile (Frost hp %d)" % a.health)
    t.check(not wall.dead, "The wall stays after blocking")
    # Durée bornée : 120 ticks au total.
    t.check(await t.wait_until(func() -> bool: return wall.dead, data.barrier_ticks), "Ice wall must vanish after %d ticks" % data.barrier_ticks)
    # Le mur ne bloque pas les projectiles de son propre lanceur.
    await reset_both()
    await place(0.0, 4.0)
    a.combat.specials.cooldowns.clear()
    walls = spy_projectiles(a)
    await press_special(a, DOWN)
    await t.wait_until(func() -> bool: return not a.combat.specials.is_busy(), 40)
    await press_special(a, NEUTRAL)
    t.check(await t.wait_until(func() -> bool: return b.health < 100, 40), "Frost's own shard must cross Frost's wall")
    await check_cooldown(a, DOWN, data, false)
    await reset_both()

# --- Cinder Warden -------------------------------------------------------------------

func test_cinder_ember() -> void:
    await place(6.0, 0.0)
    b.facing = 1.0
    var data: SpecialData = b.combat.specials.special_for(&"neutral")
    var embers := spy_projectiles(b)
    t.check(await press_special(b, NEUTRAL) and b.combat.specials.active_slot == &"neutral", "Y must start Cinder's ember toss")
    t.check(await t.wait_until(func() -> bool: return embers.size() == 1, data.startup + 2), "Ember must spawn after its startup")
    var start_y: float = pos_of(embers[0]).y
    var apex := start_y
    for _i in 60:
        if a.health < 100:
            break
        await t.ticks(1)
        apex = maxf(apex, pos_of(embers[0]).y)
    t.check(apex > start_y + 0.8, "Ember must fly in an arc (apex +%.2f)" % (apex - start_y))
    t.check(a.health == 100 - data.damage, "Ember must deal %d (hp %d)" % [data.damage, a.health])
    t.check(not a.combat.specials.is_slowed(), "Ember does not slow")
    await check_cooldown(b, NEUTRAL, data)
    await reset_both()
    # Sans cible : la braise s'éteint au sol, avant sa durée de vie maximale.
    await place(-20.0, 0.0)
    b.facing = 1.0
    embers = spy_projectiles(b)
    await press_special(b, NEUTRAL)
    t.check(await t.wait_until(func() -> bool: return embers.size() == 1 and embers[0].dead, 90), "Ember must die on the ground")
    t.check(embers[0].ticks_left > 0 and pos_of(embers[0]).y < 0.6, "Ember must stop on the floor (y %.2f)" % pos_of(embers[0]).y)
    await reset_both()

func test_cinder_hammer() -> void:
    await place(2.5, 0.0)
    b.facing = 1.0
    var data: SpecialData = b.combat.specials.special_for(&"side")
    t.check(await press_special(b, FORWARD) and b.combat.specials.active_slot == &"side", "Side+Y must start Cinder's hammer charge")
    t.check(await t.wait_until(func() -> bool: return a.health < 100, 40), "Hammer charge must hit")
    t.check(a.health == 100 - data.damage, "Hammer charge must deal %d (hp %d)" % [data.damage, a.health])
    await check_cooldown(b, FORWARD, data)
    await reset_both()
    # Armure d'un coup : une garde qui lit has_armor() renvoie ARMORED une seule fois.
    await place(-20.0, 0.0)
    b.facing = 1.0
    var guard_script := GDScript.new()
    guard_script.source_code = ARMOR_GUARD
    guard_script.reload()
    b.combat.guard.set_script(guard_script)
    var jab := AttackData.new()
    jab.damage = 3
    jab.hitstun = 20
    jab.hitstop = 0
    t.check(not b.combat.specials.has_armor(), "No armor outside the charge")
    await press_special(b, FORWARD)
    await t.ticks(3)
    t.check(b.combat.specials.has_armor(), "The charge must grant armor during startup")
    var first: int = a.combat.deliver_hit(b, HitInfo.from_attack(jab, a, 1.0))
    t.check(first == CombatTypes.Result.ARMORED and b.combat.specials.is_busy() and b.stun_time == 0.0 and b.health == 97, "First hit must be armored: damage, no hitstun, charge kept")
    t.check(not b.combat.specials.has_armor(), "Armor absorbs one hit only")
    var second: int = a.combat.deliver_hit(b, HitInfo.from_attack(jab, a, 1.0))
    t.check(second == CombatTypes.Result.HIT and not b.combat.specials.is_busy() and b.stun_time > 0.0, "Second hit must interrupt the charge")
    b.combat.guard.set_script(load("res://scripts/fighter/fighter_guard.gd"))
    await reset_both()

func test_cinder_eruption() -> void:
    await place(0.8, 0.0)
    b.facing = 1.0
    var data: SpecialData = b.combat.specials.special_for(&"up")
    var y0 := b.global_position.y
    t.check(await press_special(b, UP) and b.combat.specials.active_slot == &"up", "Up+Y must start Cinder's eruption")
    var peak := y0
    for _i in 50:
        await t.ticks(1)
        peak = maxf(peak, b.global_position.y)
    t.check(a.health == 100 - data.damage, "Eruption must deal %d once (hp %d)" % [data.damage, a.health])
    t.check(peak - y0 > 2.7 and peak - y0 < 3.4, "Eruption must rise about 3 m (got %.2f)" % (peak - y0))
    await check_once_per_air(b, data)
    await reset_both()

func test_cinder_seismic() -> void:
    # L'onde touche des deux côtés : la cible est derrière, à 2 m.
    await place(-2.0, 0.0)
    b.facing = 1.0
    var data: SpecialData = b.combat.specials.special_for(&"down")
    t.check(await press_special(b, DOWN) and b.combat.specials.active_slot == &"down", "Down+Y must start Cinder's seismic strike")
    t.check(await t.wait_until(func() -> bool: return a.health < 100, data.startup + 4), "Seismic wave must hit 2 m behind")
    t.check(a.health == 100 - data.damage, "Seismic wave must deal %d once (hp %d)" % [data.damage, a.health])
    t.check(a.recoil < 0.0, "The wave pushes outwards")
    await check_cooldown(b, DOWN, data, false)
    await reset_both()
    # Portée ±2,5 m : une cible à 3,5 m n'est pas touchée.
    await place(3.5, 0.0)
    await press_special(b, DOWN)
    await t.wait_until(func() -> bool: return not b.combat.specials.is_busy(), 60)
    t.check(a.health == 100, "Seismic wave must not reach 3.5 m")
    await reset_both()

# --- projectiles ---------------------------------------------------------------------

func test_projectile_lifetime_and_cleanup() -> void:
    # Durée de vie bornée : un éclat sans cible disparaît après projectile_lifetime ticks.
    await place(0.0, -20.0)
    var data: SpecialData = a.combat.specials.special_for(&"neutral")
    var shots := spy_projectiles(a)
    await press_special(a, NEUTRAL)
    await t.wait_until(func() -> bool: return shots.size() == 1, data.startup + 2)
    var x_spawn: float = pos_of(shots[0]).x
    t.check(await t.wait_until(func() -> bool: return shots[0].dead, data.projectile_lifetime + 2), "Shard must expire after %d ticks" % data.projectile_lifetime)
    t.check(shots[0].hit_result == -1 and pos_of(shots[0]).x - x_spawn < 12.5, "Expired shard must not have hit")
    await t.ticks(1)
    t.check(not is_instance_valid(shots[0].node) and a.combat.specials.live_projectiles().is_empty(), "Expired shard must be freed")
    await reset_both()
    # Nettoyage au reset du combattant.
    await place(0.0, -20.0)
    shots = spy_projectiles(a)
    await press_special(a, NEUTRAL)
    await t.wait_until(func() -> bool: return shots.size() == 1, data.startup + 2)
    a.reset_fighter()
    t.check(shots[0].dead and a.combat.specials.live_projectiles().is_empty(), "reset_fighter must clean the projectiles")
    await t.ticks(1)
    t.check(not is_instance_valid(shots[0].node) and get_projectile_count() == 0, "Cleaned projectiles must leave the scene")
    await reset_both()
    # Fin de manche : match_active faux fait disparaître les projectiles en vol.
    await place(0.0, -20.0)
    shots = spy_projectiles(a)
    await press_special(a, NEUTRAL)
    await t.wait_until(func() -> bool: return shots.size() == 1, data.startup + 2)
    a.match_active = false
    b.match_active = false
    await t.ticks(2)
    t.check(get_projectile_count() == 0, "End of round must clear the projectiles")
    t.check(not a.combat.specials.try_start(make_frame(NEUTRAL)), "No special once the round is over")
    await reset_both()
    # Une seule touche : même en restant dans la cible, un projectile ne frappe qu'une fois.
    await place(0.0, 2.0)
    var calls := [0]
    var count := func(_f, _hit): calls[0] += 1
    b.combat.hit_resolved.connect(count)
    shots = spy_projectiles(a)
    await press_special(a, NEUTRAL)
    await t.wait_until(func() -> bool: return shots.size() == 1, data.startup + 2)
    await t.ticks(20)
    t.check(calls[0] == 1 and b.health == 100 - data.damage, "A projectile must hit once (%d hits)" % calls[0])
    b.combat.hit_resolved.disconnect(count)
    await reset_both()

# --- interruption, statut, anti-infini -----------------------------------------------

func test_interruption() -> void:
    await place(0.0, 4.0)
    var shots := spy_projectiles(a)
    await press_special(a, NEUTRAL)
    await t.ticks(4)
    a.receive_hit(5, -1.0)
    t.check(not a.combat.specials.is_busy(), "A HIT must cancel the special in startup")
    await t.ticks(30)
    t.check(shots.is_empty() and b.health == 100, "A cancelled shard must never spawn")
    t.check(a.combat.specials.cooldown_left(&"neutral") > 0, "The cooldown stays spent after an interruption")
    await reset_both()
    # Projectile déjà lancé : il reste en jeu malgré l'interruption du tireur.
    await place(0.0, 8.0)
    shots = spy_projectiles(a)
    await press_special(a, NEUTRAL)
    await t.wait_until(func() -> bool: return shots.size() == 1, 20)
    a.receive_hit(5, -1.0)
    t.check(not shots[0].dead, "A projectile in flight must survive its shooter's interruption")
    t.check(await t.wait_until(func() -> bool: return b.health < 100, 40), "That projectile must still hit")
    await reset_both()
    # Dash interrompu : le verrou de launch s'arrête, le combattant ne glisse plus.
    await place(0.0, -20.0)
    await press_special(a, FORWARD)
    await t.ticks(12)
    var x_hit := a.global_position.x
    a.receive_hit(1, 0.0)
    t.check(not a.combat.specials.is_busy() and a.motor.launch_lock_ticks == 0, "A HIT must end the glide")
    await t.ticks(15)
    t.check(a.global_position.x - x_hit < 1.0, "An interrupted glide must stop (%.2f m after the hit)" % (a.global_position.x - x_hit))
    await reset_both()

func test_slow_not_cumulative() -> void:
    await place(0.0, 4.0)
    var sp: Node = b.combat.specials
    var base: float = b.stats.move_speed
    sp.apply_slow(0.2, 90)
    sp.apply_slow(0.2, 90)
    t.check(is_equal_approx(b.stats.move_speed, base) and is_equal_approx(sp.move_speed_multiplier(), 0.8), "Two slows must not stack, stats untouched (x%.2f)" % sp.move_speed_multiplier())
    await t.ticks(30)
    sp.apply_slow(0.2, 90)
    t.check(sp.slow_ticks_left == 90 and is_equal_approx(sp.move_speed_multiplier(), 0.8), "A new slow refreshes the duration only")
    # Deux éclats : toujours 20 %, jamais 36 %.
    a.combat.specials.cooldowns.clear()
    await press_special(a, NEUTRAL)
    await t.wait_until(func() -> bool: return b.health < 100, 40)
    t.check(is_equal_approx(sp.move_speed_multiplier(), 0.8), "A shard on a slowed target must not stack (x%.2f)" % sp.move_speed_multiplier())
    # Effet réel sur la course, puis retour à la normale.
    b.input.set_axis(SRC, Vector2(1, 0))
    await t.wait_until(func() -> bool: return b.combat.hitstop_ticks == 0 and b.stun_time <= 0.0, 40)
    await t.ticks(2)
    t.check(absf(b.velocity.x - base * 0.8) < 0.3, "A slowed fighter must run at 80 %% (vx %.2f)" % b.velocity.x)
    t.check(await t.wait_until(func() -> bool: return not sp.is_slowed(), 100), "Slow must expire after 90 ticks")
    t.check(is_equal_approx(sp.move_speed_multiplier(), 1.0) and is_equal_approx(b.stats.move_speed, base), "Speed must be restored")
    b.input.release_all()
    # Le reset efface le statut.
    sp.apply_slow(0.2, 90)
    b.reset_fighter()
    t.check(not sp.is_slowed() and is_equal_approx(sp.move_speed_multiplier(), 1.0), "reset must clear the slow")
    await reset_both()

func test_anti_infinite() -> void:
    # Statique : aucun spécial n'étourdit plus longtemps que son délai de réutilisation.
    for f in [a, b]:
        for slot in KITS[f.stats.id]:
            var data: SpecialData = f.combat.specials.special_for(slot)
            var reuse := maxi(data.cooldown_ticks, data.total_ticks())
            t.check(data.hitstun < reuse, "%s: hitstun %d must stay below its reuse delay %d" % [data.id, data.hitstun, reuse])
            t.check(data.cooldown_ticks > 0 or data.once_per_air, "%s: no cooldown requires once per flight" % data.id)
    # Dynamique : spam de Y (neutre puis bas) ; la cible récupère toujours ≥ 10 ticks
    # actionnables entre deux coups (BAL-05).
    for pair in [[a, b, NEUTRAL, 3.0], [b, a, NEUTRAL, 6.0], [b, a, DOWN, 2.0]]:
        var shooter: CharacterBody3D = pair[0]
        var target: CharacterBody3D = pair[1]
        if shooter == a:
            await place(0.0, pair[3])
        else:
            await place(pair[3], 0.0)
            b.facing = signf(pair[3])
        var hits := 0
        var free_ticks := 0
        var min_free := 1 << 30
        var was_stunned := false
        for _i in 420:
            shooter.input.set_axis(SRC, pair[2])
            shooter.input.tap(SRC, FighterInput.SPECIAL)
            await t.ticks(1)
            var stunned: bool = target.stun_time > 0.0 or target.combat.hitstop_ticks > 0
            if stunned and not was_stunned:
                hits += 1
                if hits > 1:
                    min_free = mini(min_free, free_ticks)
                free_ticks = 0
            elif not stunned:
                free_ticks += 1
            was_stunned = stunned
        shooter.input.release_all()
        t.check(hits >= 2, "Spam fixture %s must land several hits (%d)" % [shooter.stats.id, hits])
        t.check(min_free >= 10, "Spamming %s %s: target must get >= 10 free ticks between hits (min %d)" % [shooter.stats.id, pair[2], min_free])
        await reset_both()

# --- aides ---------------------------------------------------------------------------

## Vérifie la recharge : refus pendant le CD, acceptation après. `wait_end` attend la
## fin du spécial (et de sa pose) avant le test de refus.
func check_cooldown(f: CharacterBody3D, move: Vector2, data: SpecialData, wait_end := true) -> void:
    var sp: Node = f.combat.specials
    var slot: StringName = sp.slot_for(move)
    if wait_end:
        await t.wait_until(func() -> bool: return not sp.is_busy() and f.action_time <= 0.0, 90)
    t.check(sp.cooldown_left(slot) > 0 and sp.cooldown_left(slot) <= data.cooldown_ticks, "%s: cooldown running (%d)" % [data.id, sp.cooldown_left(slot)])
    t.check(not sp.try_start(make_frame(move)), "%s must be refused during its cooldown" % data.id)
    var ok := await t.wait_until(func() -> bool: return sp.cooldown_left(slot) == 0, data.cooldown_ticks + 1)
    await t.wait_until(func() -> bool: return f.action_time <= 0.0 and f.stun_time <= 0.0 and f.combat.hitstop_ticks == 0 and f.is_on_floor(), 60)
    t.check(ok and sp.try_start(make_frame(move)), "%s must be available after %d ticks" % [data.id, data.cooldown_ticks])

## Haut+Y une fois par vol : refusé en l'air après usage (même après un double saut),
## de nouveau disponible après l'atterrissage.
func check_once_per_air(f: CharacterBody3D, data: SpecialData) -> void:
    var sp: Node = f.combat.specials
    await t.wait_until(func() -> bool: return not sp.is_busy() and f.action_time <= 0.0, 60)
    t.check(not f.is_on_floor(), "%s fixture: still airborne after the special" % data.id)
    f.input.tap(SRC, FighterInput.JUMP)
    await t.ticks(2)
    t.check(not sp.try_start(make_frame(UP)), "%s must be refused twice in one flight" % data.id)
    t.check(await t.settle(f), "%s fixture: must land" % data.id)
    await t.wait_until(func() -> bool: return f.action_time <= 0.0, 30)
    await t.ticks(1)
    t.check(sp.try_start(make_frame(UP)), "%s must be available again after landing" % data.id)

## Appuie Y avec une direction (une Frame) ; vrai si special_started est émis.
func press_special(f: CharacterBody3D, move: Vector2) -> bool:
    var started := [false]
    var cb := func(_x): started[0] = true
    f.special_started.connect(cb)
    f.input.set_axis(SRC, move)
    f.input.tap(SRC, FighterInput.SPECIAL)
    await t.ticks(1)
    f.input.set_axis(SRC, Vector2.ZERO)
    f.special_started.disconnect(cb)
    return started[0]

func make_frame(move: Vector2) -> FighterInput.Frame:
    var frame := FighterInput.Frame.new()
    frame.move = move
    return frame

## Enregistre chaque projectile créé par `f` : un Dictionary par projectile, mis à
## jour à son expiration (le nœud est libéré juste après).
func spy_projectiles(f: CharacterBody3D) -> Array:
    var list: Array = []
    f.combat.specials.projectile_spawned.connect(func(p):
        var entry := {"node": p, "dead": false, "hit_result": -1, "ticks_left": 0, "pos": Vector3.ZERO, "is_barrier": p.is_barrier}
        p.expired.connect(func(_p):
            entry.dead = true
            entry.hit_result = p.hit_result
            entry.ticks_left = p.ticks_left
            entry.pos = p.global_position)
        list.append(entry))
    return list

func pos_of(entry: Dictionary) -> Vector3:
    return entry.node.global_position if is_instance_valid(entry.node) else entry.pos

func get_projectile_count() -> int:
    var n := 0
    for node in stage.get_children():
        if node.has_method(&"step") and is_instance_valid(node) and not node.is_queued_for_deletion():
            n += 1
    return n

func reset_both() -> void:
    for f in [a, b]:
        for c in f.combat.specials.projectile_spawned.get_connections():
            f.combat.specials.projectile_spawned.disconnect(c.callable)
        f.reset_fighter()
    await t.ticks(1)
    await place(0.0, 3.0)

## Frost en `ax` face à droite, Cinder en `bx` face à Frost.
func place(ax: float, bx: float) -> void:
    for f in [a, b]:
        f.input.release_all()
        f.velocity = Vector3.ZERO
        f.recoil = 0.0
        f.combat.hitstop_ticks = 0
    a.global_position = Vector3(ax, 0.0, 0)
    b.global_position = Vector3(bx, 0.0, 0)
    a.facing = 1.0
    b.facing = -1.0 if bx >= ax else 1.0
    await t.ticks(2)

func build_stage() -> void:
    stage = Node3D.new()
    var floor_body := StaticBody3D.new()
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(120, 1, 4)
    shape.shape = box
    floor_body.add_child(shape)
    floor_body.position = Vector3(0, -0.5, 0)
    stage.add_child(floor_body)
    a = spawn(Vector3(0, 0.3, 0), null)
    b = spawn(Vector3(3, 0.3, 0), load(CINDER))
    a.opponent = b
    b.opponent = a
    root.add_child(stage)

func spawn(at: Vector3, stats: Resource) -> CharacterBody3D:
    var f: CharacterBody3D = load("res://scenes/fighter_3d.tscn").instantiate()
    f.ai_enabled = false
    if stats != null:
        f.stats = stats
    f.position = at
    f.spawn_position = at
    stage.add_child(f)
    return f
