extends SceneTree
## Issue #14 — préréglage compétitif sans aléa (data/modes/competitive.tres), et
## mannequin d'entraînement (data/modes/training.tres).
## 1. Luna désactivée : une chute n'est jamais rattrapée ; règle de chute du Survival
##    (réapparition, −15 PV).
## 2. Aucun aléa : aucun tirage dans les règles de mode ; deux simulations complètes (IA
##    Normal à graine fixe contre un joueur scripté) produisent une trace identique.
## 3. Entraînement : mannequin (TrainingConfig), PV infinis, chute sans pénalité.

const TestHelpers = preload("res://tools/lib/test_helpers.gd")
const HitInfo = preload("res://scripts/combat/hit_info.gd")
const COMPETITIVE := "res://data/modes/competitive.tres"
const TRAINING := "res://data/modes/training.tres"

var t: TestHelpers

func _initialize() -> void:
    call_deferred("run_tests")

func _arena(rules_path: String, ai := false) -> Node3D:
    var arena: Node3D = load("res://scenes/arena_3d.tscn").instantiate()
    arena.persist_touch_config = false
    arena.pause_on_focus_loss = false
    arena.match_rules = load(rules_path)
    arena.ai_level = &"normal"
    arena.get_node("Bot").ai_enabled = ai
    root.add_child(arena)
    await t.ticks(2)
    return arena

func run_tests() -> void:
    t = TestHelpers.new(self, "Modes Competitive")
    await _test_no_luna()
    _test_no_random_source()
    var first := await _simulate()
    var second := await _simulate()
    t.check(first.size() == second.size() and first.size() > 100, "Both simulations ran (%d / %d samples)" % [first.size(), second.size()])
    var same := first == second
    if first.size() > 0:
        print("Dernier échantillon (tick|Frost x,y|Bot x,y|PV|poses) : %s" % first[first.size() - 1])
    if not same:
        for index in mini(first.size(), second.size()):
            if first[index] != second[index]:
                print("Première divergence au tick %d : %s / %s" % [index, first[index], second[index]])
                break
    t.check(same, "Competitive: two identical simulations give identical traces")
    await _test_training()
    t.finish()

func _test_no_luna() -> void:
    var arena := await _arena(COMPETITIVE)
    var frost = arena.get_node("Frost")
    var luna = arena.get_node("LunaRescue")
    var rules: Resource = arena.match_rules
    t.check(rules.competitive and not rules.is_smash(), "Competitive preset: Survival rules, competitive flag")
    t.check(luna.rescues_per_fighter == 0, "Competitive: Luna disabled (rescues_per_fighter = 0)")
    t.check(arena.get_node("Bot").ai_profile.resource_path == "res://data/ai/normal.tres", "AI level applied (Normal)")
    var started := []
    luna.rescue_started.connect(func(f): started.append(f))
    await t.settle(frost)
    frost.global_position = Vector3(12.0, 0.6, 0.0)
    await t.wait_until(func() -> bool: return frost.global_position.distance_to(frost.spawn_position) < 0.3, 240)
    t.check(started.is_empty(), "Competitive: no rescue on a fall")
    t.check(frost.health == frost.stats.max_health - rules.fall_damage, "Competitive: the fall costs %d HP (%d)" % [rules.fall_damage, frost.health])
    t.free_node(arena)

func _test_no_random_source() -> void:
    for path in ["res://scripts/modes/match_rules.gd", "res://scripts/modes/match_controller.gd", "res://scripts/modes/mode_catalog.gd", "res://scripts/world/luna_rescue.gd"]:
        var source := FileAccess.get_file_as_string(path)
        t.check(source != "" and not source.contains("rand"), "%s must not draw any random number" % path)
    var rules: Resource = load(COMPETITIVE)
    t.check(rules.rescues_per_fighter == 0 and rules.training == null, "Competitive preset: no aid, no dummy")

## Full match slice: Normal AI (fixed seed) vs a scripted player. Returns one sample per tick.
func _simulate() -> Array:
    var arena := await _arena(COMPETITIVE, true)
    var frost = arena.get_node("Frost")
    var bot = arena.get_node("Bot")
    arena.restart_match()  # same starting state as a REJOUER
    var trace := []
    for tick in 720:
        # Scripted player: walks towards the bot, attacks, jumps, sometimes guards.
        var phase := tick % 120
        frost.move_input = signf(bot.global_position.x - frost.global_position.x) if phase < 70 else 0.0
        if tick % 17 == 0:
            frost.request_attack()
        if tick % 90 == 45:
            frost.jump_requested = true
        await physics_frame
        trace.append("%d|%.4f,%.4f|%.4f,%.4f|%d,%d|%s,%s" % [tick, frost.global_position.x, frost.global_position.y, bot.global_position.x, bot.global_position.y, frost.health, bot.health, frost.action_state, bot.action_state])
        if arena.match_finished:
            break
    t.free_node(arena)
    await t.ticks(2)
    return trace

func _test_training() -> void:
    var arena := await _arena(TRAINING, true)
    var frost = arena.get_node("Frost")
    var bot = arena.get_node("Bot")
    t.check(bot.training != null and bot.training == arena.match_rules.training, "Training: the bot is the dummy")
    t.check(arena.get_node("LunaRescue").rescues_per_fighter == 0, "Training: no Luna")
    for i in 20:
        frost.combat.deliver_hit(bot, HitInfo.from_attack(frost.stats.attack_x3, frost, 1.0 if i % 2 == 0 else -1.0))
        await t.ticks(30)
    t.check(not bot.defeated_state and not arena.match_finished, "Training: infinite health, the match never ends")
    await t.settle(frost)
    frost.global_position = Vector3(12.0, 0.6, 0.0)
    var health: int = frost.health
    await t.wait_until(func() -> bool: return frost.global_position.distance_to(frost.spawn_position) < 0.3, 240)
    t.check(frost.health == health, "Training: a fall is free")
    t.free_node(arena)
