extends SceneTree
## Auto-test du mini-harnais tools/lib/test_helpers.gd (issue #7, M0).

const TestHelpers = preload("res://tools/lib/test_helpers.gd")

func _initialize() -> void:
    call_deferred("run_tests")

func run_tests() -> void:
    var t := TestHelpers.new(self, "Harness")

    # check() compte les vérifications et les échecs (sans push_error en mode muet).
    var probe := TestHelpers.new(self, "Probe")
    probe.report_failures = false
    t.check(probe.check(true, "ok") and not probe.check(false, "attendu"), "check() must return the condition")
    t.check(probe.checks == 2 and probe.failures == 1, "check() must count checks and failures")

    # ticks(n) attend exactement n ticks physiques.
    var counter := [0]
    var on_tick := func() -> void: counter[0] += 1
    physics_frame.connect(on_tick)
    await t.ticks(5)
    t.check(counter[0] == 5, "ticks(5) must wait exactly 5 physics ticks (got %d)" % counter[0])

    # wait_until() : retour immédiat si vrai, false après la borne sinon.
    counter[0] = 0
    t.check(await t.wait_until(func() -> bool: return true, 10) and counter[0] == 0, "wait_until must return at once when true")
    t.check(not await t.wait_until(func() -> bool: return false, 4) and counter[0] == 4, "wait_until must stop after max_ticks")
    counter[0] = 0
    t.check(await t.wait_until(func() -> bool: return counter[0] >= 3, 30) and counter[0] == 3, "wait_until must stop on the first true tick")
    physics_frame.disconnect(on_tick)

    # instance_arena() coupe l'IA avant _ready ; settle() attend l'appui.
    var arena := t.instance_arena()
    var frost: CharacterBody3D = arena.get_node("Frost")
    var bot: CharacterBody3D = arena.get_node("Bot")
    t.check(not bot.ai_enabled, "instance_arena must disable the bot AI")
    t.check(await t.settle(frost) and frost.is_on_floor(), "settle must wait for the landing")
    t.free_node(arena)
    t.check(not is_instance_valid(arena), "free_node must free the arena")

    t.finish()
