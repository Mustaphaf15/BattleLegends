extends SceneTree
## Retour téléphone (2026-12-12) : « Tu peux traverser ton adversaire ».
## Les combattants ne se traversent plus en courant ; superposés, ils se séparent ;
## sauter par-dessus reste possible (pas de collision dure entre corps).

const TestHelpers = preload("res://tools/lib/test_helpers.gd")
const FighterInput = preload("res://scripts/input/fighter_input.gd")
const SRC := &"push_test"

var t: TestHelpers

func _initialize() -> void:
    call_deferred("run_tests")

func run_tests() -> void:
    t = TestHelpers.new(self, "Body push")
    var arena := t.instance_arena(false)
    var frost: CharacterBody3D = arena.get_node("Frost")
    var bot: CharacterBody3D = arena.get_node("Bot")
    t.check(await t.settle(frost) and await t.settle(bot), "Fighters must land")
    var y: float = frost.global_position.y
    # 1. Frost runs into a standing bot for 2 s: he must stay on his side.
    frost.global_position = Vector3(-2.0, y, 0)
    bot.global_position = Vector3(0.0, y, 0)
    frost.input.set_axis(SRC, Vector2(1, 0))
    var crossed := false
    for i in 120:
        await physics_frame
        if frost.global_position.x >= bot.global_position.x:
            crossed = true
    var gap: float = bot.global_position.x - frost.global_position.x
    t.check(not crossed and gap > 0.3, "Running into the opponent must not pass through (gap %.2f)" % gap)
    frost.input.release_all()
    # 2. Overlapping fighters separate on their own.
    frost.global_position = Vector3(0.0, y, 0)
    bot.global_position = Vector3(0.05, y, 0)
    await t.ticks(40)
    gap = absf(bot.global_position.x - frost.global_position.x)
    t.check(gap >= 0.6, "Overlapping fighters must separate (gap %.2f)" % gap)
    # 3. Jumping over stays possible: no push with a large height difference.
    frost.global_position = Vector3(-1.5, y, 0)
    bot.global_position = Vector3(0.0, y, 0)
    await t.ticks(2)
    frost.input.set_axis(SRC, Vector2(1, 0))
    frost.input.tap(SRC, FighterInput.JUMP)
    await t.ticks(8)
    frost.input.tap(SRC, FighterInput.JUMP)
    var passed := false
    for i in 90:
        await physics_frame
        if frost.global_position.x > bot.global_position.x + 0.8:
            passed = true
            break
    t.check(passed, "A double jump over the opponent must still cross him")
    t.free_node(arena)
    t.finish()
