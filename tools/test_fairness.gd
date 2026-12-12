extends SceneTree
## Retour téléphone (2026-12-12) : « à chaque fois que j'attaque, c'est moi qui perds plus ».
## 1. Un combattant protégé après un X3 qui ATTAQUE redevient touchable (pas de riposte
##    gratuite). 2. L'IA a un temps de réaction à l'approche (pas de X à chaque tick).

const TestHelpers = preload("res://tools/lib/test_helpers.gd")
const FighterInput = preload("res://scripts/input/fighter_input.gd")
const SRC := &"fair_test"

var t: TestHelpers

func _initialize() -> void:
    call_deferred("run_tests")

func run_tests() -> void:
    t = TestHelpers.new(self, "Fairness")
    var arena := t.instance_arena(false)
    var frost: CharacterBody3D = arena.get_node("Frost")
    var bot: CharacterBody3D = arena.get_node("Bot")
    t.check(await t.settle(frost) and await t.settle(bot), "Fighters must land")
    var y: float = frost.global_position.y
    # 1. Protection ends when the protected fighter acts.
    bot.combat.chain_protected = true
    bot.input.tap(SRC, FighterInput.ATTACK)
    await t.ticks(1)
    t.check(bot.combat.is_busy() and not bot.combat.chain_protected, "Attacking must end the anti-chain protection")
    await t.ticks(60)
    # 2. AI reaction time: no attack during the first ai_reaction_ticks in range.
    frost.global_position = Vector3(-6.0, y, 0)
    bot.global_position = Vector3(6.0, y, 0)
    await t.ticks(2)
    var started := []
    bot.attack_started.connect(func(_f): started.append(Engine.get_physics_frames()))
    bot.ai_enabled = true
    frost.global_position = Vector3(bot.global_position.x - 1.2, y, 0)
    var entered := Engine.get_physics_frames()
    await t.ticks(bot.ai_reaction_ticks - 2)
    t.check(started.is_empty(), "The AI must not attack before its reaction time")
    t.check(await t.wait_until(func() -> bool: return not started.is_empty(), 40), "The AI must attack after its reaction time")
    t.free_node(arena)
    t.finish()
