extends SceneTree

## Issue #13 : sauvetage de Luna (scripts/world/luna_rescue.gd), sur la vraie scène 3D.
## 1. Sauvetage unique : chute sous le seuil -> portage -> retour sur la plateforme
##    principale, sans dégâts, intouchable pendant le portage, puis actif à l'atterrissage.
## 2. Deuxième chute : pas de second sauvetage ; la règle de chute du mode s'applique
##    (#14/#48, Survival par défaut : réapparition au point de départ sous y = -8,
##    −fall_damage PV, sans défaite). Avant #14 : réapparition sans dégâts.
## 3. Désactivé à 0 (mode compétition) : aucun sauvetage, aucune silhouette.
## 4. Symétrie : deux chutes en miroir -> mêmes ticks, trajectoires en miroir exact.
## 5. Luna n'est pas un combattant ; le redémarrage du match rend le sauvetage ;
##    aucun aléa dans le code.
## 6. #48 : un projectile tiré avant la chute continue sa course pendant le sauvetage et
##    disparaît à la fin de manche (cancel_all).
## 7. #48 : seuil et chemin viennent de la ressource d'arène (ArenaTheme).

const LUNA_SCRIPT := "res://scripts/world/luna_rescue.gd"

var failures := 0

func check(condition: bool, description: String) -> void:
    if not condition:
        failures += 1
        push_error(description)

func _initialize() -> void:
    call_deferred("run_tests")

func _new_arena() -> Node3D:
    var arena = load("res://scenes/arena_3d.tscn").instantiate()
    arena.persist_touch_config = false
    arena.pause_on_focus_loss = false
    arena.get_node("Bot").ai_enabled = false
    root.add_child(arena)
    await physics_frame
    await physics_frame
    return arena

func _drop(fighter, x: float) -> void:
    fighter.global_position = Vector3(x, 0.6, 0.0)
    fighter.velocity = Vector3.ZERO

func run_tests() -> void:
    await _test_single_rescue()
    await _test_disabled()
    await _test_symmetry()
    await _test_projectile_survives_rescue()
    await _test_arena_theme_parameters()
    _test_no_randomness()
    print("Luna rescue tests: ", "PASS" if failures == 0 else "FAIL", " (", failures, " failures)")
    quit(0 if failures == 0 else 1)

func _test_single_rescue() -> void:
    var arena = await _new_arena()
    var luna = arena.get_node("LunaRescue")
    var frost = arena.get_node("Frost")
    var bot = arena.get_node("Bot")
    check(luna.rescues_per_fighter == 1, "Default: one rescue per fighter and per match")
    check(luna.fighters.size() == 2 and frost in luna.fighters and bot in luna.fighters, "Luna watches both fighters")
    var started := []
    var finished := []
    luna.rescue_started.connect(func(f): started.append(f))
    luna.rescue_finished.connect(func(f): finished.append(f))
    var health: int = frost.health
    _drop(frost, 12.0)
    var carried_ticks := 0
    var hit_while_carried := false
    var min_y := 100.0
    for tick in 240:
        await physics_frame
        min_y = minf(min_y, frost.global_position.y)
        if luna.is_rescuing(frost):
            carried_ticks += 1
            check(not frost.match_active, "Carried fighter must be inactive (intangible, no control)")
            if carried_ticks == 20:
                # A hit through the S2 pipeline is ignored while carried.
                var before: int = frost.health
                frost.receive_hit(15, 1.0)
                hit_while_carried = frost.health != before
                var visual: Node3D = luna.visual_of(frost)
                check(visual != null and visual.visible, "Luna's silhouette must be visible during the rescue")
                check(visual != null and not visual.is_ancestor_of(frost) and not frost.is_ancestor_of(visual), "Luna is never part of a fighter")
        if finished.size() > 0:
            break
    check(started == [frost], "First fall below the threshold starts exactly one rescue (%s)" % [started])
    check(finished == [frost], "The rescue must finish (%s)" % [finished])
    check(min_y > -8.0 and min_y <= luna.fall_threshold_y, "Rescue starts under the threshold, before the -8 safety net (min y %.2f)" % min_y)
    check(not hit_while_carried, "No hit lands while carried")
    check(frost.health == health, "No extra damage from the fall or the rescue (%d -> %d)" % [health, frost.health])
    check(frost.match_active and frost.is_on_floor(), "Back in control on the floor after the rescue")
    check(absf(frost.global_position.y - 0.5) < 0.05 and absf(frost.global_position.x) < 9.0, "Landed on the main platform (%s)" % frost.global_position)
    check(absf(frost.global_position.x - luna.release_point(frost).x) < 0.05, "Landed right under the fixed release point")
    check(luna.rescues_used(frost) == 1 and luna.rescues_left(frost) == 0 and luna.rescues_used(bot) == 0, "Counters are per fighter")
    # Luna is not a fighter: no body, no health, not an opponent, not watched by the HUD.
    var visual: Node3D = luna.visual_of(frost)
    check(visual != null and visual.find_children("*", "CollisionObject3D", true, false).is_empty(), "Luna has no physics body")
    check(not ("health" in luna) and not ("health" in visual), "Luna has no health")
    check(frost.opponent == bot and bot.opponent == frost, "Opponents unchanged")
    for _i in 30:
        await physics_frame
    check(not visual.visible, "Silhouette fades out after the rescue")
    # Second fall: no second rescue. #14/#48: the mode's fall rule applies (Survival:
    # respawn at the start point, −fall_damage HP, no defeat). Before #14 it was free.
    _drop(frost, 12.0)
    var respawned := false
    for tick in 120:
        await physics_frame
        if frost.global_position.distance_to(frost.spawn_position) < 0.05:
            respawned = true
            break
    check(started.size() == 1, "No second rescue in the same match")
    var penalty: int = arena.match_rules.fall_damage
    check(respawned and frost.health == health - penalty and frost.match_active and not frost.defeated_state, "Second fall: Survival respawn (spawn point, -%d HP, no defeat; was free before #14) (%d)" % [penalty, frost.health])
    # A new match gives the rescue back.
    arena.restart_match()
    check(luna.rescues_left(frost) == 1 and not luna.is_rescuing(frost), "restart_match gives the rescue back")
    _drop(frost, 12.0)
    for tick in 90:
        await physics_frame
    check(started.size() == 2, "After a restart the first fall is rescued again")
    # KO during a rescue: the rescue stops and the arena keeps the fighters inactive.
    arena._on_defeated(bot)
    for tick in 5:
        await physics_frame
    check(not luna.is_rescuing(frost) and not frost.match_active, "Match over cancels the rescue")
    arena.free()

func _test_disabled() -> void:
    var arena = await _new_arena()
    var luna = arena.get_node("LunaRescue")
    var frost = arena.get_node("Frost")
    var bot = arena.get_node("Bot")
    luna.rescues_per_fighter = 0
    var started := []
    luna.rescue_started.connect(func(f): started.append(f))
    _drop(frost, 12.0)
    _drop(bot, -12.0)
    var respawned := {frost: false, bot: false}
    for tick in 120:
        await physics_frame
        for fighter in [frost, bot]:
            if fighter.global_position.distance_to(fighter.spawn_position) < 0.05:
                respawned[fighter] = true
    check(started.is_empty(), "rescues_per_fighter = 0 disables Luna (competition)")
    check(respawned[frost] and respawned[bot], "Disabled: falls keep the old respawn")
    check(luna.visual_of(frost) == null and luna.visual_of(bot) == null, "Disabled: no silhouette is ever created")
    arena.free()

func _test_symmetry() -> void:
    var arena = await _new_arena()
    var luna = arena.get_node("LunaRescue")
    var frost = arena.get_node("Frost")
    var bot = arena.get_node("Bot")
    var events := []
    luna.rescue_started.connect(func(f): events.append(["start", f.name, Engine.get_physics_frames()]))
    luna.rescue_finished.connect(func(f): events.append(["end", f.name, Engine.get_physics_frames()]))
    # Mirrored falls: Frost to the right, Cinder Warden (other stats) to the left.
    _drop(frost, 11.5)
    _drop(bot, -11.5)
    var max_gap := 0.0
    for tick in 240:
        await physics_frame
        var a: Vector3 = frost.global_position
        var b: Vector3 = bot.global_position
        max_gap = maxf(max_gap, absf(a.x + b.x) + absf(a.y - b.y))
        check(luna.is_rescuing(frost) == luna.is_rescuing(bot), "Both rescues run in lockstep (tick %d)" % tick)
        if events.size() >= 4:
            break
    check(events.size() == 4, "Both fighters rescued once (%s)" % [events])
    if events.size() == 4:
        check(events[0][2] == events[1][2] and events[2][2] == events[3][2], "Same start and end ticks for both fighters (%s)" % [events])
    check(max_gap < 0.001, "Mirrored trajectories (max gap %.5f)" % max_gap)
    check(frost.health == bot.health and frost.health == frost.stats.max_health, "Neither fighter loses health")
    check(luna.release_point(frost).is_equal_approx(Vector3(-luna.release_point(bot).x, luna.release_point(bot).y, 0.0)), "Mirrored release points")
    arena.free()

func _alive(projectile) -> bool:
    return is_instance_valid(projectile) and not projectile.dead

func _spawn_projectile(arena: Node3D, shooter: Node3D, at: Vector3) -> Node3D:
    var projectile: Node3D = load("res://scenes/combat/projectile.tscn").instantiate()
    projectile.setup(shooter, load("res://data/specials/frost/neutral.tres"), 1.0)
    arena.add_child(projectile)
    projectile.global_position = at
    # Long life, no motion, far from the opponent: only the rescue rule can end it.
    projectile.ticks_left = 100000
    projectile.velocity = Vector2.ZERO
    projectile.data = projectile.data.duplicate()
    projectile.data.projectile_gravity = 0.0
    return projectile

func _test_projectile_survives_rescue() -> void:
    var arena = await _new_arena()
    var luna = arena.get_node("LunaRescue")
    var frost = arena.get_node("Frost")
    var bot = arena.get_node("Bot")
    bot.global_position = Vector3(-6.0, 0.6, 0.0)
    var projectile := _spawn_projectile(arena, frost, Vector3(4.0, 6.0, 0.0))
    _drop(frost, 12.0)
    var carried := 0
    for tick in 240:
        await physics_frame
        if luna.is_rescuing(frost):
            carried += 1
            if not _alive(projectile):
                check(false, "#48: the shooter's projectile keeps flying while Luna carries them (lost at carried tick %d)" % carried)
                break
            if carried >= 30:
                break
    check(carried >= 30, "Rescue ran long enough to observe the projectile (%d ticks)" % carried)
    check(_alive(projectile), "#48: projectile still alive mid-rescue")
    # Match over during the rescue (KO): the projectile ends with the round.
    luna.cancel_all()
    await physics_frame
    await physics_frame
    check(not _alive(projectile), "#48: projectile removed at the end of the round (cancel_all)")
    # Without Luna, an inactive shooter (round over) still removes its projectiles.
    var other := _spawn_projectile(arena, bot, Vector3(-4.0, 6.0, 0.0))
    bot.match_active = false
    await physics_frame
    await physics_frame
    check(not _alive(other), "Projectile of an inactive shooter (not rescued) still expires")
    arena.free()

func _test_arena_theme_parameters() -> void:
    var arena = await _new_arena()
    var luna = arena.get_node("LunaRescue")
    var frost = arena.get_node("Frost")
    var theme: Resource = luna.arena_theme
    check(theme != null and theme.resource_path.ends_with("elyndor_suspendue.tres"), "#48: LunaRescue reads the arena resource (%s)" % [theme])
    if theme != null:
        check(is_equal_approx(luna.fall_threshold_y, theme.luna_fall_threshold_y) and is_equal_approx(luna.release_height, theme.luna_release_height), "#48: threshold and path come from the arena resource")
        check(is_equal_approx(theme.luna_fall_threshold_y, -2.2), "Elyndor keeps the S3 threshold (-2.2)")
    # Another island: a lower threshold and a higher release point, from a resource only.
    var other: Resource = load("res://scripts/arena/arena_theme.gd").new()
    other.luna_fall_threshold_y = -4.0
    other.luna_release_height = 2.5
    other.luna_column_margin = 2.5
    luna.apply_arena_theme(other)
    var start_y := []
    luna.rescue_started.connect(func(f): start_y.append(f.global_position.y))
    _drop(frost, 12.0)
    for tick in 240:
        await physics_frame
        if not start_y.is_empty():
            break
    check(start_y.size() == 1 and start_y[0] < -4.0 and start_y[0] > -4.6, "#48: rescue starts at the arena threshold -4.0 (%s)" % [start_y])
    var platform = arena.get_node("MainPlatform")
    var top: float = load("res://scripts/one_way_platform.gd").box_top(platform)
    check(is_equal_approx(luna.release_point(frost).y, top + 2.5), "#48: release height from the arena resource (%.3f vs %.3f)" % [luna.release_point(frost).y, top + 2.5])
    arena.free()

func _test_no_randomness() -> void:
    for path in [LUNA_SCRIPT, "res://scripts/mushroom.gd"]:
        var source := FileAccess.get_file_as_string(path)
        check(not source.contains("rand"), "%s must not use any random draw" % path)
