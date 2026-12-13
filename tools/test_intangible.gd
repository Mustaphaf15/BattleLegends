extends SceneTree
## Issue #48 — intangibilité (contrat : combat.set_intangible_ticks(n)).
## 1. Pendant n ticks propres, tout coup reçu est IGNORED (deliver_hit), sans dégâts, sans
##    hitstop, sans hooks de garde ; le combattant reste jouable (bouge, saute).
## 2. Elle s'arrête au bout de n ticks, ou dès qu'il attaque (pas d'attaque gratuite).
## 3. Jamais raccourcie par un appel plus court ; remise à zéro au reset.
## 4. Luna : au retour sur la plateforme, le combattant est intangible ~30 ticks
##    (release_intangible_ticks), puis touchable.

const TestHelpers = preload("res://tools/lib/test_helpers.gd")
const HitInfo = preload("res://scripts/combat/hit_info.gd")
const CombatTypes = preload("res://scripts/combat/combat_types.gd")

var t: TestHelpers

func _initialize() -> void:
    call_deferred("run_tests")

func run_tests() -> void:
    t = TestHelpers.new(self, "Intangible")
    var arena := t.instance_arena()
    arena.persist_touch_config = false
    var frost = arena.get_node("Frost")
    var bot = arena.get_node("Bot")
    await t.settle(frost)
    await t.settle(bot)
    await _test_window(frost, bot)
    await _test_ends_on_attack(frost, bot)
    t.free_node(arena)
    await _test_luna_release()
    t.finish()

func _x1(attacker, facing := 1.0):
    return HitInfo.from_attack(attacker.stats.attack_x1, attacker, facing)

func _test_window(frost, bot) -> void:
    t.check(not bot.combat.is_intangible(), "Not intangible by default")
    bot.combat.set_intangible_ticks(120)
    bot.combat.set_intangible_ticks(10)
    t.check(bot.combat.intangible_ticks == 120, "A shorter call never shortens it")
    var resolved := []
    bot.combat.hit_resolved.connect(func(_f, hit): resolved.append(hit.result))
    var health: int = bot.health
    var hit = _x1(frost)
    t.check(frost.combat.deliver_hit(bot, hit) == CombatTypes.Result.IGNORED, "deliver_hit returns IGNORED while intangible")
    t.check(bot.health == health and bot.combat.stun_ticks == 0 and frost.combat.hitstop_ticks == 0 and bot.combat.hitstop_ticks == 0, "No damage, stun or hitstop")
    t.check(resolved == [CombatTypes.Result.IGNORED], "hit_resolved reports IGNORED (%s)" % [resolved])
    # Still playable: moves and jumps.
    t.check(bot.combat.can_act() and bot.match_active, "Intangible but playable")
    var x: float = bot.global_position.x
    bot.move_input = 1.0
    await t.ticks(10)
    bot.move_input = 0.0
    t.check(bot.global_position.x > x + 0.5, "Moves while intangible")
    bot.jump_requested = true
    await t.ticks(4)
    t.check(bot.velocity.y > 0.0 or not bot.is_on_floor(), "Jumps while intangible")
    await t.settle(bot)
    var left: int = bot.combat.intangible_ticks
    t.check(left > 0 and left < 120, "Counts down in ticks (%d)" % left)
    await t.ticks(left)
    t.check(not bot.combat.is_intangible(), "Ends after its ticks")
    t.check(frost.combat.deliver_hit(bot, _x1(frost)) == CombatTypes.Result.HIT, "Hittable again afterwards")
    await t.ticks(40)
    bot.combat.set_intangible_ticks(30)
    bot.reset_fighter()
    t.check(not bot.combat.is_intangible(), "reset_fighter clears it")

func _test_ends_on_attack(frost, bot) -> void:
    await t.ticks(5)
    bot.combat.set_intangible_ticks(60)
    bot.request_attack()
    await t.ticks(1)
    t.check(bot.combat.is_attacking() and not bot.combat.is_intangible(), "Attacking ends the intangibility (no free attack)")
    await t.ticks(60)

func _test_luna_release() -> void:
    var arena: Node3D = load("res://scenes/arena_3d.tscn").instantiate()
    arena.persist_touch_config = false
    arena.pause_on_focus_loss = false
    arena.get_node("Bot").ai_enabled = false
    root.add_child(arena)
    await t.ticks(2)
    var frost = arena.get_node("Frost")
    var bot = arena.get_node("Bot")
    var luna = arena.get_node("LunaRescue")
    t.check(luna.release_intangible_ticks == arena.match_rules.rescue_intangible_ticks and luna.release_intangible_ticks == 30, "Luna release intangibility: 30 ticks (from the mode)")
    var finished := []
    luna.rescue_finished.connect(func(f): finished.append(f))
    frost.global_position = Vector3(12.0, 0.6, 0.0)
    frost.velocity = Vector3.ZERO
    await t.wait_until(func() -> bool: return finished.size() > 0, 300)
    t.check(finished == [frost], "Rescue finished")
    t.check(frost.match_active and frost.combat.is_intangible(), "Back on the platform: playable and intangible")
    var health: int = frost.health
    t.check(bot.combat.deliver_hit(frost, _x1(bot, -1.0)) == CombatTypes.Result.IGNORED and frost.health == health, "A waiting opponent cannot hit at the release point")
    await t.ticks(31)
    t.check(not frost.combat.is_intangible() and bot.combat.deliver_hit(frost, _x1(bot, -1.0)) == CombatTypes.Result.HIT, "Hittable ~0.5 s after the release")
    t.free_node(arena)
