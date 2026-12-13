extends SceneTree
## Issue #14 — mode Survival (PV), sur la vraie scène 3D.
## 1. Par défaut l'arène joue Survival (data/modes/survival.tres), Luna active (1 sauvetage).
## 2. Victoire au KO à 0 PV (VICTOIRE / DÉFAITE, REJOUER relance le même mode).
## 3. Chute après le dernier sauvetage (#48) : réapparition au départ, −15 PV, intangible
##    90 ticks (PROPOSITION, COMBAT_SPEC §10.1) ; une chute à ≤ 15 PV met KO.
## 4. HUD : « NOM  78 % » inchangé, pas de pastilles de vie.

const TestHelpers = preload("res://tools/lib/test_helpers.gd")
const HitInfo = preload("res://scripts/combat/hit_info.gd")
const CombatTypes = preload("res://scripts/combat/combat_types.gd")

var t: TestHelpers

func _initialize() -> void:
    call_deferred("run_tests")

func _arena(rules_path := "") -> Node3D:
    var arena: Node3D = load("res://scenes/arena_3d.tscn").instantiate()
    arena.persist_touch_config = false
    arena.pause_on_focus_loss = false
    if rules_path != "":
        arena.match_rules = load(rules_path)
    arena.get_node("Bot").ai_enabled = false
    root.add_child(arena)
    await t.ticks(2)
    return arena

func run_tests() -> void:
    t = TestHelpers.new(self, "Modes Survival")
    await _test_default_and_ko()
    await _test_fall_penalty()
    t.finish()

func _test_default_and_ko() -> void:
    var arena := await _arena()
    var frost = arena.get_node("Frost")
    var bot = arena.get_node("Bot")
    var rules: Resource = arena.match_rules
    t.check(rules != null and rules.id == &"survival" and not rules.is_smash(), "Default mode is Survival")
    t.check(arena.get_node("LunaRescue").rescues_per_fighter == 1, "Survival keeps one Luna rescue")
    t.check(frost.combat.match_rules == rules and bot.combat.match_rules == rules, "Both fighters get the rules")
    t.check(arena.get_node("Interface/BotHealth").get_node_or_null("Stocks") == null, "Survival HUD has no stock icons")
    # Damage lowers the health, the percentage stays at 0.
    var hit = HitInfo.from_attack(frost.stats.attack_x3, frost, 1.0)
    t.check(frost.combat.deliver_hit(bot, hit) == CombatTypes.Result.HIT, "X3 lands")
    t.check(bot.health == 100 - hit.damage and bot.combat.damage_percent == 0, "Survival: health goes down (%d), no percentage" % bot.health)
    await process_frame
    await process_frame
    var shown: String = arena.get_node("Interface/BotHealth/Name").text
    t.check(shown == "CINDER WARDEN  %d %%" % bot.health, "Survival HUD keeps « NOM  PV %% » (%s)" % shown)
    # KO at 0 HP: victory.
    var guard := 0
    while not bot.defeated_state and guard < 40:
        await t.ticks(40)
        # Alternate sides: the bot stays on the platform.
        frost.combat.deliver_hit(bot, HitInfo.from_attack(frost.stats.attack_x3, frost, 1.0 if guard % 2 == 0 else -1.0))
        guard += 1
    t.check(bot.defeated_state and bot.health == 0, "Bot is KO at 0 HP")
    t.check(arena.get_node("Interface/MatchMessage").text == "VICTOIRE !" and arena.get_node("Interface/Replay").visible, "KO at 0 HP = victory + replay")
    arena.restart_match()
    t.check(arena.match_rules == rules and bot.health == bot.stats.max_health and not bot.defeated_state, "REJOUER restarts the same mode")
    t.free_node(arena)

func _test_fall_penalty() -> void:
    var arena := await _arena()
    var frost = arena.get_node("Frost")
    var luna = arena.get_node("LunaRescue")
    var rules: Resource = arena.match_rules
    luna.rescues_per_fighter = 0  # last rescue already used
    await t.settle(frost)
    var outs := []
    arena.match_controller.fighter_out.connect(func(f, _s): outs.append(f))
    frost.global_position = Vector3(12.0, 0.6, 0.0)
    var respawned := await t.wait_until(func() -> bool: return outs.size() > 0, 240)
    t.check(respawned and frost.global_position.distance_to(frost.spawn_position) < 0.3, "Fall: respawn at the start point (%s)" % frost.global_position)
    t.check(frost.health == 100 - rules.fall_damage, "Fall costs %d HP (%d)" % [rules.fall_damage, frost.health])
    t.check(frost.combat.is_intangible() and frost.combat.intangible_ticks > rules.respawn_intangible_ticks - 3, "Respawn: intangible ~%d ticks (%d)" % [rules.respawn_intangible_ticks, frost.combat.intangible_ticks])
    t.check(frost.match_active and frost.combat.can_act(), "Respawned fighter keeps control")
    # Symmetric: the bot pays the same price.
    var bot = arena.get_node("Bot")
    bot.global_position = Vector3(-12.0, 0.6, 0.0)
    await t.wait_until(func() -> bool: return outs.size() > 1, 240)
    t.check(bot.health == frost.health, "Same fall penalty for both fighters (%d / %d)" % [bot.health, frost.health])
    # A fall at <= fall_damage HP is a KO (defeat for the player).
    frost.combat.health = rules.fall_damage
    frost.global_position = Vector3(12.0, 0.6, 0.0)
    await t.wait_until(func() -> bool: return frost.defeated_state, 240)
    t.check(frost.defeated_state and frost.health == 0, "Fall at %d HP = KO" % rules.fall_damage)
    t.check(arena.get_node("Interface/MatchMessage").text == "DÉFAITE !", "Fall KO ends the match (defeat)")
    t.free_node(arena)
