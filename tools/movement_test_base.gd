extends SceneTree
## S1 #5: shared fixture for tools/test_movement_*.gd (not a test itself:
## run_tests.sh only runs tools/test_*.gd).
## Inputs go through the S1 contract (source &"test"). Timing convention: after
## `await physics_frame` the state is the one left by the previous tick, and an
## input written now is consumed by the tick that follows immediately.

const FighterInput = preload("res://scripts/input/fighter_input.gd")
const OneWayPlatform = preload("res://scripts/one_way_platform.gd")
const SRC := &"test"
const DT := 1.0 / 60.0

var failures := 0
var arena: Node3D
var frost: CharacterBody3D

## Visual layout before S1 (node position + former non-uniform scale): must not move.
const LAYOUT := {
    "MainPlatform": [Vector3(0, 0, 0), Vector3(18, 1, 4), 0.5],
    "UpperPlatform": [Vector3(0, 3, 0), Vector3(4, 0.5, 2), 3.25],
    "LeftPlatform": [Vector3(-5.5, 1.8, 0), Vector3(3, 0.4, 2), 2.0],
    "RightPlatform": [Vector3(5.5, 1.8, 0), Vector3(3, 0.4, 2), 2.0],
}

func check(condition: bool, description: String) -> void:
    if not condition:
        failures += 1
        push_error(description)

func _initialize() -> void:
    call_deferred("run_tests")

func step(n := 1) -> void:
    for i in range(n):
        await physics_frame

func clear_input() -> void:
    frost.input.release_all()

## Teleport without stale floor or movement state: a zero-motion move_and_slide() refreshes
## is_on_floor() for the new position before the next tick reads it.
func teleport(pos: Vector3, vel: Vector3) -> void:
    clear_input()
    frost.global_position = pos
    frost.velocity = Vector3.ZERO
    frost.recoil = 0.0
    frost.move_and_slide()
    frost.global_position = pos
    frost.velocity = vel
    # Fixture only: forget buffered presses / coyote from the previous scenario.
    frost._movement_reset()

## Standing start: feet slightly above `y`, settled on whatever is below.
func place(pos: Vector3, settle := 6) -> void:
    teleport(pos + Vector3(0, 0.02, 0), Vector3.ZERO)
    await step(settle)

## Steps until the fighter stands on a floor again (after having left it).
func until_landed(max_ticks := 150) -> void:
    var left_floor := not frost.is_on_floor()
    for i in range(max_ticks):
        await step()
        if not frost.is_on_floor():
            left_floor = true
        elif left_floor and frost.velocity.y <= 0.0:
            return

## Airborne start: waits past the coyote window so no stale floor state remains.
func place_air(pos: Vector3, vel := Vector3.ZERO) -> void:
    teleport(pos, vel)
    await step(frost.coyote_ticks + 2)

var suite_name := "Movement"

## Implemented by each suite.
func run_suite() -> void:
    pass

func run_tests() -> void:
    arena = load("res://scenes/arena_3d.tscn").instantiate()
    root.add_child(arena)
    frost = arena.get_node("Frost")
    var bot: CharacterBody3D = arena.get_node("Bot")
    bot.ai_enabled = false
    bot.set_physics_process(false)
    bot.global_position = Vector3(0, -20, 0)
    frost.opponent = null
    await step(10)
    await run_suite()
    arena.free()
    print(suite_name, " tests: ", "PASS" if failures == 0 else "FAIL", " (", failures, " failures)")
    quit(0 if failures == 0 else 1)
