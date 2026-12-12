extends SceneTree
## Issue #7, M1 : FighterStats (Resource) et copies locales par combattant.

const TestHelpers = preload("res://tools/lib/test_helpers.gd")
const FighterStatsScript = preload("res://scripts/fighter/fighter_stats.gd")
const FROST := "res://data/fighters/frost.tres"
const CINDER := "res://data/fighters/cinder_warden.tres"

## Valeurs d'avant M1 (exports de fighter_3d.gd, constantes du code et surcharges du
## nœud Bot dans arena_3d.tscn). Elles doivent rester STRICTEMENT identiques.
const COMMON := {
    "jump_speed": 11.0, "gravity": 26.0, "double_jump_speed": 9.5, "max_air_jumps": 1,
    "coyote_ticks": 6, "jump_buffer_ticks": 6, "jump_release_multiplier": 0.36,
    "max_fall_speed": 16.0, "drop_through_ticks": 12, "drop_through_depth": 0.3,
    "drop_axis_threshold": -0.5, "one_way_min_tolerance": 0.1, "max_health": 100,
    "attack_windup": 0.14, "hitstun": 0.35, "recoil_speed": 3.0,
}
const FROST_VALUES := {"id": &"frost", "move_speed": 7.0, "attack_interval": 0.65, "attack_damage": 12}
const CINDER_VALUES := {"id": &"cinder_warden", "move_speed": 4.4, "attack_interval": 0.9, "attack_damage": 9}

var t: TestHelpers

func _initialize() -> void:
    call_deferred("run_tests")

func run_tests() -> void:
    t = TestHelpers.new(self, "Fighter stats")
    var defaults := FighterStatsScript.new()
    check_values(defaults, "defaults", FROST_VALUES)
    for path in [FROST, CINDER]:
        var res: Resource = load(path)
        t.check(res != null and res.get_script() == FighterStatsScript, path + " must load as FighterStats")
        check_values(res, path, FROST_VALUES if path == FROST else CINDER_VALUES)

    var arena := t.instance_arena()
    var frost: CharacterBody3D = arena.get_node("Frost")
    var bot: CharacterBody3D = arena.get_node("Bot")
    # Chaque combattant a sa propre copie, distincte du .tres en cache.
    t.check(frost.stats != load(FROST) and bot.stats != load(CINDER), "Fighters must work on a local copy")
    check_values(frost.stats, "Frost.stats", FROST_VALUES)
    check_values(bot.stats, "Bot.stats", CINDER_VALUES)
    # Proxys historiques (lecture) = surcharges d'avant M1.
    t.check(frost.move_speed == 7.0 and frost.attack_interval == 0.65 and frost.attack_damage == 12, "Frost proxies must keep the old values")
    t.check(bot.move_speed == 4.4 and bot.attack_interval == 0.9 and bot.attack_damage == 9, "Bot proxies must keep the old overrides")
    t.check(frost.health == 100 and bot.health == 100, "Health must start at max_health")

    # Écrire par un proxy ne touche ni le .tres ni un autre combattant du même .tres.
    var twin: CharacterBody3D = load("res://scenes/fighter_3d.tscn").instantiate()
    twin.ai_enabled = false
    twin.position = Vector3(0, 6, 0)
    arena.add_child(twin)
    frost.move_speed = 1.5
    frost.stats.gravity = 3.0
    t.check(frost.stats.move_speed == 1.5 and frost.gravity == 3.0, "Proxy and stats must stay in sync")
    t.check(twin.move_speed == 7.0 and twin.gravity == 26.0, "Another fighter with frost.tres must not share the change")
    t.check(load(FROST).move_speed == 7.0 and load(FROST).gravity == 26.0, "frost.tres must not be modified at runtime")
    # Réaffecter un .tres partagé donne une nouvelle copie.
    var shared: Resource = load(CINDER)
    twin.stats = shared
    t.check(twin.stats != shared and twin.move_speed == 4.4, "Assigning stats must keep a local copy")
    twin.attack_damage = 1
    t.check(shared.attack_damage == 9 and bot.attack_damage == 9, "Bot must not see another fighter's change")
    t.free_node(arena)
    t.finish()

func check_values(res: Resource, label: String, specific: Dictionary) -> void:
    for key in COMMON:
        t.check(res.get(key) == COMMON[key], "%s.%s must be %s (got %s)" % [label, key, COMMON[key], res.get(key)])
    for key in specific:
        t.check(res.get(key) == specific[key], "%s.%s must be %s (got %s)" % [label, key, specific[key], res.get(key)])
