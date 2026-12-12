extends SceneTree

## S1 input contract (docs/architecture/INPUT_CONTRACT.md): multi-source intents,
## latched edges, releases on focus loss, and fighter integration.

const FighterInput = preload("res://scripts/input/fighter_input.gd")

var failures := 0

func check(condition: bool, description: String) -> void:
    if not condition:
        failures += 1
        push_error(description)

func _initialize() -> void:
    call_deferred("run_tests")

func run_tests() -> void:
    _test_aggregator()
    _test_keyboard_keys()
    await _test_fighter_integration()
    print("Input contract tests: ", "PASS" if failures == 0 else "FAIL", " (", failures, " failures)")
    quit(0 if failures == 0 else 1)

func _test_aggregator() -> void:
    var input := FighterInput.new()
    # Independent sources act simultaneously: joystick moves while buttons press.
    input.set_axis(&"joystick", Vector2(0.6, -0.2))
    input.press(&"button_jump", FighterInput.JUMP)
    input.press(&"button_attack", FighterInput.ATTACK)
    var frame: FighterInput.Frame = input.consume()
    check(is_equal_approx(frame.move.x, 0.6) and is_equal_approx(frame.move.y, -0.2), "Analog axis must pass through unchanged")
    check(frame.is_pressed(FighterInput.JUMP) and frame.is_pressed(FighterInput.ATTACK), "Simultaneous presses from two sources must both register")
    check(frame.is_held(FighterInput.JUMP), "Held action must be reported as held")
    frame = input.consume()
    check(not frame.is_pressed(FighterInput.JUMP), "Press edge must be consumed exactly once")
    check(frame.is_held(FighterInput.JUMP), "Hold must persist across ticks")
    # A tap shorter than one physics tick is latched, never lost.
    input.tap(&"ai", FighterInput.SPECIAL)
    frame = input.consume()
    check(frame.is_pressed(FighterInput.SPECIAL) and frame.is_released(FighterInput.SPECIAL), "Sub-tick tap must keep both edges")
    check(not frame.is_held(FighterInput.SPECIAL), "Tapped action must not stay held")
    # Two sources holding the same action: one press edge, release only when both let go.
    input.press(&"keyboard", FighterInput.GUARD)
    input.press(&"touch", FighterInput.GUARD)
    frame = input.consume()
    check(frame.is_pressed(FighterInput.GUARD), "First holder must create the press edge")
    input.release(&"keyboard", FighterInput.GUARD)
    frame = input.consume()
    check(frame.is_held(FighterInput.GUARD) and not frame.is_released(FighterInput.GUARD), "Guard must stay held while another source holds it")
    input.release_source(&"touch")
    frame = input.consume()
    check(not frame.is_held(FighterInput.GUARD) and frame.is_released(FighterInput.GUARD), "Releasing the last holder must release the action")
    # Axis merge: strongest component wins, bounded to the unit circle.
    input.release_all()
    input.set_axis(&"a", Vector2(1, 0))
    input.set_axis(&"b", Vector2(-0.3, -1))
    check(input.get_axis().length() <= 1.0001, "Merged axis must stay in the unit circle")
    check(input.get_axis().x > 0.0 and input.get_axis().y < 0.0, "Each component must come from its strongest source")
    input.set_axis(&"a", Vector2(5, 0))
    input.set_axis(&"b", Vector2.ZERO)
    check(is_equal_approx(input.get_axis().x, 1.0), "Out-of-range axis must be clamped")
    # Pause / focus loss: nothing stays stuck.
    input.press(&"touch", FighterInput.GUARD)
    input.release_all()
    frame = input.consume()
    check(frame.move == Vector2.ZERO and frame.held.is_empty() and frame.pressed.is_empty(), "release_all must leave no held action, axis or pending edge")

func _key(source: Node, keycode: int, pressed: bool) -> void:
    var event := InputEventKey.new()
    event.keycode = keycode
    event.pressed = pressed
    source._unhandled_key_input(event)

# Space and A both map to JUMP: releasing one must not release the other.
func _test_keyboard_keys() -> void:
    var source = load("res://scripts/input/keyboard_input_source.gd").new()
    var input := FighterInput.new()
    source.target = input
    _key(source, KEY_SPACE, true)
    _key(source, KEY_A, true)
    _key(source, KEY_A, false)
    var frame: FighterInput.Frame = input.consume()
    check(frame.is_held(FighterInput.JUMP), "Space held must keep JUMP held after A is released")
    check(not frame.is_released(FighterInput.JUMP), "Releasing A while Space is held must not emit a JUMP release")
    source._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    check(not input.is_held(FighterInput.JUMP), "Focus loss must release every keyboard key source")
    source.free()

func _test_fighter_integration() -> void:
    var arena = load("res://scenes/arena_3d.tscn").instantiate()
    arena.get_node("Bot").ai_enabled = false
    root.add_child(arena)
    var frost = arena.get_node("Frost")
    for frame_index in range(10):
        await physics_frame
    var start: Vector3 = frost.global_position
    # Move with one source and jump with another during the same tick.
    frost.input.set_axis(&"joystick", Vector2(1, 0))
    frost.input.press(&"button_jump", FighterInput.JUMP)
    for frame_index in range(6):
        await physics_frame
    check(frost.global_position.x > start.x + 0.3, "Fighter must move while jump is pressed")
    check(frost.global_position.y > start.y + 0.2, "Fighter must jump while moving")
    frost.input.release(&"button_jump", FighterInput.JUMP)
    frost.input.set_axis(&"joystick", Vector2.ZERO)
    for frame_index in range(90):
        await physics_frame
    # Move and attack simultaneously from two sources.
    var attacks := [0]
    frost.attack_started.connect(func(_f) -> void: attacks[0] += 1)
    var before_x: float = frost.global_position.x
    frost.input.set_axis(&"joystick", Vector2(-1, 0))
    frost.input.press(&"button_attack", FighterInput.ATTACK)
    for frame_index in range(3):
        await physics_frame
    check(attacks[0] == 1, "Attack must fire on press while moving")
    check(frost.global_position.x < before_x - 0.1, "Fighter must keep moving while attacking")
    frost.input.release(&"button_attack", FighterInput.ATTACK)
    frost.input.set_axis(&"joystick", Vector2.ZERO)
    for frame_index in range(40):
        await physics_frame
    # Guard is maintained while B is held, and ends after release.
    frost.input.press(&"button_guard", FighterInput.GUARD)
    for frame_index in range(30):
        await physics_frame
    check(frost.animation_state == "Block", "Held guard must keep the Block pose")
    frost.input.release(&"button_guard", FighterInput.GUARD)
    for frame_index in range(12):
        await physics_frame
    check(frost.animation_state != "Block", "Guard must end after release")
    # Special (Y) is a distinct intent with its own signal.
    var specials := [0]
    frost.special_started.connect(func(_f) -> void: specials[0] += 1)
    frost.input.tap(&"button_special", FighterInput.SPECIAL)
    for frame_index in range(2):
        await physics_frame
    check(specials[0] == 1, "Special intent must start the special")
    # Focus loss releases every source: no stuck movement.
    for frame_index in range(30):
        await physics_frame
    frost.input.set_axis(&"joystick", Vector2(1, 0))
    frost.input.press(&"button_guard", FighterInput.GUARD)
    arena.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    var x_after_pause: float = frost.global_position.x
    for frame_index in range(10):
        await physics_frame
    check(absf(frost.global_position.x - x_after_pause) < 0.05, "Focus loss must stop movement")
    check(not frost.input.is_held(FighterInput.GUARD), "Focus loss must release held guard")
    arena.free()
