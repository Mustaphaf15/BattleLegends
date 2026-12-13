extends SceneTree
## Issue #14 — mode Smash (éjection), sur la vraie scène 3D (data/modes/smash.tres).
## 1. Les dégâts font monter le pourcentage ; les PV ne bougent pas ; Luna est désactivée.
## 2. Knockback croissant : à coup égal, la vitesse et la distance d'éjection croissent
##    avec le pourcentage ; plus lourd = moins loin (formule PROPOSITION, MatchRules).
## 3. Éjection : hors zone (x ±14, y > 12, y < −6) = une vie en moins, réapparition sur la
##    plateforme haute à 0 %, intangible 90 ticks (coups IGNORED), jouable.
## 4. Dernière vie perdue = KO, VICTOIRE ; REJOUER rend 3 vies.
## 5. HUD : « NOM  45 % » (dégâts) et une pastille par vie.
## 6. Mesure BAL-09 : pourcentage minimal de KO par un X3 au centre (cible passive).

const TestHelpers = preload("res://tools/lib/test_helpers.gd")
const HitInfo = preload("res://scripts/combat/hit_info.gd")
const CombatTypes = preload("res://scripts/combat/combat_types.gd")
const SMASH := "res://data/modes/smash.tres"

var t: TestHelpers

func _initialize() -> void:
    call_deferred("run_tests")

func _arena() -> Node3D:
    var arena: Node3D = load("res://scenes/arena_3d.tscn").instantiate()
    arena.persist_touch_config = false
    arena.pause_on_focus_loss = false
    arena.match_rules = load(SMASH)
    arena.get_node("Bot").ai_enabled = false
    root.add_child(arena)
    await t.ticks(2)
    await t.settle(arena.get_node("Bot"))
    return arena

func run_tests() -> void:
    t = TestHelpers.new(self, "Modes Smash")
    var arena := await _arena()
    await _test_percent(arena)
    await _test_growing_knockback(arena)
    await _test_ejection(arena)
    await _test_last_stock(arena)
    await _measure_ko_percent(arena)
    t.free_node(arena)
    t.finish()

func _x3(attacker, facing := 1.0):
    return HitInfo.from_attack(attacker.stats.attack_x3, attacker, facing)

## Remet les deux combattants en place, au repos, sans timers.
func _place(arena, bot_x: float, percent: int) -> void:
    var frost = arena.get_node("Frost")
    var bot = arena.get_node("Bot")
    for fighter in [frost, bot]:
        fighter.reset_fighter()
    arena.match_controller.reset_match()
    frost.global_position = Vector3(bot_x - 1.0, 0.55, 0.0)
    bot.global_position = Vector3(bot_x, 0.55, 0.0)
    bot.combat.damage_percent = percent
    await t.ticks(3)

func _test_percent(arena) -> void:
    var frost = arena.get_node("Frost")
    var bot = arena.get_node("Bot")
    t.check(arena.is_smash() and frost.combat.match_rules.is_smash(), "Smash rules applied")
    t.check(arena.get_node("LunaRescue").rescues_per_fighter == 0, "Smash disables Luna (ejection replaces the rescue)")
    t.check(arena.match_controller.stocks_left(bot) == 3 and arena.match_controller.stocks_left(frost) == 3, "3 stocks each")
    var hit = _x3(frost)
    t.check(frost.combat.deliver_hit(bot, hit) == CombatTypes.Result.HIT, "X3 lands")
    t.check(bot.combat.damage_percent == hit.damage and bot.health == bot.stats.max_health, "Damage raises the percentage (%d %%), health unchanged (%d)" % [bot.combat.damage_percent, bot.health])
    await process_frame
    await process_frame
    var label: String = arena.get_node("Interface/BotHealth/Name").text
    t.check(label == "CINDER WARDEN  %d %%" % hit.damage, "Smash HUD shows the damage percentage (%s)" % label)
    var row: Node = arena.get_node_or_null("Interface/BotHealth/Stocks")
    t.check(row != null and row.get_child_count() == 3, "Smash HUD shows one icon per stock")
    t.check(arena.get_node_or_null("Interface/PlayerHealth/Stocks") != null, "Player HUD shows its stocks too")

## Horizontal distance travelled by the bot after an X3 at `percent` (60 ticks).
func _travel(arena, percent: int) -> float:
    await _place(arena, -6.0, percent)
    var bot = arena.get_node("Bot")
    var start: float = bot.global_position.x
    arena.get_node("Frost").combat.deliver_hit(bot, _x3(arena.get_node("Frost")))
    await t.ticks(60)
    return bot.global_position.x - start

func _test_growing_knockback(arena) -> void:
    var rules: Resource = arena.match_rules
    # Formula: monotonic in percent, heavier = slower.
    var previous := -1.0
    for percent in [0, 50, 100, 150, 200]:
        var speed: float = rules.launch_speed(4.0, 9.0, percent, 115.0)
        t.check(speed > previous, "Launch speed grows with the percentage (%d %% -> %.2f m/s)" % [percent, speed])
        previous = speed
    t.check(is_equal_approx(rules.launch_speed(4.0, 9.0, 100.0, 100.0), 13.0), "X3, 100 %%, weight 100: 4 + 9 = 13 m/s (spec §10.2)")
    t.check(rules.launch_speed(4.0, 9.0, 100.0, 115.0) < rules.launch_speed(4.0, 9.0, 100.0, 95.0), "Heavier fighters fly less far")
    # In the arena: same hit, more percent, further.
    var distances := []
    for percent in [0, 40, 80]:
        distances.append(await _travel(arena, percent))
    t.check(distances[0] < distances[1] and distances[1] < distances[2], "Knockback distance grows with the percentage (%s)" % [distances])
    t.check(distances[0] < 1.5, "At 0 %% an X3 only pushes back (%.2f m)" % distances[0])

func _test_ejection(arena) -> void:
    var frost = arena.get_node("Frost")
    var bot = arena.get_node("Bot")
    var controller = arena.match_controller
    var rules: Resource = arena.match_rules
    await _place(arena, 3.5, 60)
    var outs := []
    controller.fighter_out.connect(func(f, left): outs.append([f, left]))
    # Side blast zone.
    bot.global_position = Vector3(rules.blast_right + 0.5, 3.0, 0.0)
    await t.ticks(2)
    t.check(outs.size() == 1 and outs[0][0] == bot and outs[0][1] == 2, "Leaving x > %.0f costs one stock (%s)" % [rules.blast_right, outs])
    var respawn: Vector3 = controller.smash_respawn_point(bot)
    t.check(bot.global_position.distance_to(respawn) < 0.6 and respawn.y > 3.0, "Respawn above the upper platform (%s)" % bot.global_position)
    t.check(bot.combat.damage_percent == 0, "Respawn at 0 %%")
    t.check(bot.combat.is_intangible(), "Respawn: intangible")
    # Invulnerable but playable.
    var hit = _x3(frost)
    t.check(frost.combat.deliver_hit(bot, hit) == CombatTypes.Result.IGNORED and bot.combat.damage_percent == 0, "Hits are IGNORED while respawn-intangible")
    await t.settle(bot)
    t.check(bot.combat.can_act() and bot.is_on_floor() and absf(bot.global_position.y - 3.0) < 0.7, "Lands on the upper platform with control (%s)" % bot.global_position)
    var ticks_left: int = bot.combat.intangible_ticks
    t.check(ticks_left > 0 and ticks_left <= rules.respawn_intangible_ticks, "Intangibility counts down (%d)" % ticks_left)
    await t.ticks(ticks_left + 1)
    t.check(not bot.combat.is_intangible() and frost.combat.deliver_hit(bot, _x3(frost)) == CombatTypes.Result.HIT, "After %d ticks the fighter is hittable again" % rules.respawn_intangible_ticks)
    # Bottom blast zone (falls off the island) and top.
    bot.global_position = Vector3(12.0, 0.6, 0.0)
    await t.wait_until(func() -> bool: return outs.size() >= 2, 240)
    t.check(outs.size() == 2 and outs[1][1] == 1, "Falling below y = %.0f costs one stock (%s)" % [rules.blast_bottom, outs])
    t.check(controller.stocks_left(bot) == 1 and controller.stocks_left(frost) == 3, "Stocks are per fighter")
    await t.ticks(rules.respawn_intangible_ticks + 2)
    bot.global_position = Vector3(0.0, rules.blast_top + 0.5, 0.0)
    await t.ticks(2)
    t.check(outs.size() == 3 and outs[2][1] == 0, "Leaving through the top (y > %.0f) costs the last stock" % rules.blast_top)

func _test_last_stock(arena) -> void:
    var bot = arena.get_node("Bot")
    t.check(bot.defeated_state and not bot.visible, "No stock left: KO, out of the screen")
    t.check(arena.get_node("Interface/MatchMessage").text == "VICTOIRE !" and arena.get_node("Interface/Replay").visible, "Last stock lost = victory")
    await t.ticks(30)
    t.check(bot.global_position.y > -8.0, "A KO fighter stays parked (no endless fall)")
    arena.restart_match()
    t.check(arena.match_rules.is_smash() and arena.match_controller.stocks_left(bot) == 3 and bot.visible and not bot.defeated_state and bot.combat.damage_percent == 0, "REJOUER restarts Smash with 3 stocks")

## BAL-09 : X3 de Frost au centre sur Cinder Warden passif ; premier pourcentage qui éjecte.
func _measure_ko_percent(arena) -> void:
    var bot = arena.get_node("Bot")
    var controller = arena.match_controller
    var ko_percent := -1
    for percent in range(0, 301, 10):
        await _place(arena, 0.0, percent)
        var start_stocks: int = controller.stocks_left(bot)
        arena.get_node("Frost").combat.deliver_hit(bot, _x3(arena.get_node("Frost")))
        var out := await t.wait_until(func() -> bool: return controller.stocks_left(bot) < start_stocks, 240)
        if out:
            ko_percent = percent
            break
    print("BAL-09 : X3 Frost au centre éjecte Cinder Warden passif à partir de %d %%" % ko_percent)
    t.check(ko_percent >= 100 and ko_percent <= 170, "BAL-09: X3 KO percentage at the centre in [100; 170] (%d %%)" % ko_percent)
