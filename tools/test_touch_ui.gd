extends SceneTree

## Issue #6 (S1 fixes): HUD and pause-menu buttons under multitouch, and settings persistence.
## - REJOUER / REPRENDRE / pause-menu controls must answer a tap from ANY finger, even while
##   finger 0 holds the joystick (Godot only emulates the mouse for one finger);
## - a tap must fire exactly once (no touch + emulated-mouse double trigger);
## - the settings file is written when the pause menu closes, not at every slider step.
## Events go through the real viewport pipeline (Window.push_input) and, for the mouse
## emulation, through Input.parse_input_event. Headless: logic only, not a phone.

var failures := 0
var arena: Node3D
var controls: Control
var pause_menu: Control
var replay: Button
var replay_count := 0
var resume_count := 0

func check(condition: bool, description: String) -> void:
    if not condition:
        failures += 1
        push_error(description)

func _initialize() -> void:
    call_deferred("run_tests")

func run_tests() -> void:
    root.size = Vector2i(1920, 1080)
    arena = load("res://scenes/arena_3d.tscn").instantiate()
    arena.persist_touch_config = false
    arena.get_node("Bot").ai_enabled = false
    root.add_child(arena)
    controls = arena.get_node("Interface/TouchControls")
    pause_menu = arena.get_node("Interface/PauseMenu")
    replay = arena.get_node("Interface/Replay")
    replay.pressed.connect(func() -> void: replay_count += 1)
    pause_menu.get_node("%Resume").pressed.connect(func() -> void: resume_count += 1)
    controls.show()
    controls.update_layout()
    await _frames(10)
    await _test_replay_second_finger_while_joystick_held()
    await _test_replay_single_finger_no_double_trigger()
    await _test_replay_desktop_mouse()
    await _test_pause_menu_second_finger()
    await _test_settings_saved_on_close()
    print("Touch UI tests: ", "PASS" if failures == 0 else "FAIL", " (", failures, " failures)")
    quit(0 if failures == 0 else 1)

func _frames(count: int) -> void:
    for i in count:
        await process_frame

func _touch(index: int, position: Vector2, pressed: bool) -> void:
    var event := InputEventScreenTouch.new()
    event.index = index
    event.position = position
    event.pressed = pressed
    root.push_input(event, true)

func _drag(index: int, position: Vector2) -> void:
    var event := InputEventScreenDrag.new()
    event.index = index
    event.position = position
    root.push_input(event, true)

func _mouse(position: Vector2, pressed: bool, device: int) -> void:
    var event := InputEventMouseButton.new()
    event.device = device
    event.button_index = MOUSE_BUTTON_LEFT
    event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
    event.position = position
    event.global_position = position
    event.pressed = pressed
    root.push_input(event, true)

func _center(control: Control) -> Vector2:
    return control.get_global_rect().get_center()

func _end_match() -> void:
    arena._on_defeated(arena.get_node("Bot"))
    check(replay.visible, "Setup: REJOUER must show at the end of the match")

func _test_replay_second_finger_while_joystick_held() -> void:
    _end_match()
    replay_count = 0
    var stick: Vector2 = controls.joystick_center
    _touch(0, stick, true)
    _drag(0, stick + Vector2(controls.joystick_size, 0))
    check(arena.get_node("Frost").input.get_axis().x > 0.9, "Setup: finger 0 holds the joystick")
    _touch(1, _center(replay), true)
    _touch(1, _center(replay), false)
    await _frames(2)
    check(replay_count == 1, "Finger 1 tap on REJOUER while finger 0 holds the joystick must fire exactly once (got %d)" % replay_count)
    check(not replay.visible and not arena.match_finished, "REJOUER from finger 1 must restart the match")
    _touch(0, stick, false)
    # A finger that starts on the button and lifts elsewhere cancels the tap.
    _end_match()
    replay_count = 0
    _touch(2, _center(replay), true)
    _touch(2, Vector2(20, 700), false)
    await _frames(2)
    check(replay_count == 0, "Lifting outside REJOUER must cancel the tap (got %d)" % replay_count)

func _test_replay_single_finger_no_double_trigger() -> void:
    _end_match()
    replay_count = 0
    # Real engine path: one finger alone is ALSO turned into an emulated mouse click
    # (device -1, delivered before the touch).
    var at := _center(replay)
    var down := InputEventScreenTouch.new()
    down.index = 0
    # Input.parse_input_event takes window pixels (root is 1920x1080, UI is 1280x720).
    down.position = root.get_final_transform() * at
    down.pressed = true
    Input.parse_input_event(down)
    await _frames(2)
    var up := down.duplicate() as InputEventScreenTouch
    up.pressed = false
    Input.parse_input_event(up)
    await _frames(3)
    check(replay_count == 1, "Single-finger tap (touch + emulated mouse) must fire REJOUER exactly once (got %d)" % replay_count)
    # Same pair injected explicitly, in the engine order: emulated mouse, then touch.
    _end_match()
    replay_count = 0
    _mouse(at, true, InputEvent.DEVICE_ID_EMULATION)
    _touch(0, at, true)
    _mouse(at, false, InputEvent.DEVICE_ID_EMULATION)
    _touch(0, at, false)
    await _frames(2)
    check(replay_count == 1, "Touch + emulated mouse pair must fire exactly once (got %d)" % replay_count)
    arena.restart_match()
    # REJOUER hides itself after the first trigger, which could mask a double trigger:
    # the left-handed toggle stays visible, so a double trigger would flip it twice.
    pause_menu.open()
    await _frames(2)
    var toggle: CheckButton = pause_menu.get_node("%LeftHanded")
    var toggles := [0]
    var count_toggle := func(_on: bool) -> void: toggles[0] += 1
    toggle.toggled.connect(count_toggle)
    var before := toggle.button_pressed
    var spot := _center(toggle)
    down = InputEventScreenTouch.new()
    down.index = 0
    down.position = root.get_final_transform() * spot
    down.pressed = true
    Input.parse_input_event(down)
    await _frames(2)
    up = down.duplicate() as InputEventScreenTouch
    up.pressed = false
    Input.parse_input_event(up)
    await _frames(3)
    check(toggles[0] == 1 and toggle.button_pressed != before, "Single-finger tap on the toggle must flip it exactly once (got %d)" % toggles[0])
    _mouse(spot, true, InputEvent.DEVICE_ID_EMULATION)
    _touch(0, spot, true)
    _mouse(spot, false, InputEvent.DEVICE_ID_EMULATION)
    _touch(0, spot, false)
    await _frames(2)
    check(toggles[0] == 2 and toggle.button_pressed == before, "Touch + emulated mouse pair must flip the toggle exactly once (got %d)" % (toggles[0] - 1))
    toggle.toggled.disconnect(count_toggle)
    pause_menu.close()
    controls.config.left_handed = false
    controls.apply_config()

func _test_replay_desktop_mouse() -> void:
    _end_match()
    replay_count = 0
    var at := _center(replay)
    _mouse(at, true, 0)
    _mouse(at, false, 0)
    await _frames(2)
    check(replay_count == 1, "A real mouse click must still fire REJOUER once (got %d)" % replay_count)

func _test_pause_menu_second_finger() -> void:
    var config: TouchControlsConfig = controls.config
    config.left_handed = false
    controls.apply_config()
    var frost_input = arena.get_node("Frost").input
    var stick: Vector2 = controls.joystick_center
    _touch(0, stick, true)
    _drag(0, stick + Vector2(controls.joystick_size, 0))
    _touch(1, controls.pause_rect.get_center(), true)
    _touch(1, controls.pause_rect.get_center(), false)
    check(pause_menu.is_open() and paused, "Setup: finger 1 opens the pause menu while finger 0 holds the joystick")
    await _frames(2)
    # Finger 0 is still on the screen (the OS keeps emulating it), finger 2 uses the menu.
    var toggle: CheckButton = pause_menu.get_node("%LeftHanded")
    _touch(2, _center(toggle), true)
    _touch(2, _center(toggle), false)
    await _frames(1)
    check(toggle.button_pressed and config.left_handed, "Finger 2 must toggle the left-handed mode once")
    var size_slider: HSlider = pause_menu.get_node("%Size")
    var rect := size_slider.get_global_rect()
    _touch(2, Vector2(rect.position.x + 2.0, rect.get_center().y), true)
    _drag(2, Vector2(rect.end.x - 2.0, rect.get_center().y))
    _touch(2, Vector2(rect.end.x - 2.0, rect.get_center().y), false)
    await _frames(1)
    check(is_equal_approx(size_slider.value, size_slider.max_value) and is_equal_approx(config.control_scale, size_slider.max_value), "Finger 2 must drag the size slider (got %s)" % size_slider.value)
    # Touches on the HUD under the menu must not reach REJOUER (it is paused and covered).
    _end_match()
    replay_count = 0
    var resume: Button = pause_menu.get_node("%Resume")
    var probe := replay.get_global_rect().position + Vector2(8, replay.size.y - 8)
    if not resume.get_global_rect().has_point(probe):
        _touch(3, probe, true)
        _touch(3, probe, false)
        await _frames(1)
        check(replay_count == 0 and replay.visible, "A tap on REJOUER under the pause menu must be ignored")
    resume_count = 0
    _touch(3, _center(resume), true)
    _touch(3, _center(resume), false)
    await _frames(2)
    check(resume_count == 1 and not pause_menu.is_open() and not paused, "Finger 3 must press REPRENDRE exactly once (got %d)" % resume_count)
    check(frost_input.get_axis() == Vector2.ZERO, "Pause must have released the joystick")
    _touch(0, stick, false)
    config.left_handed = false
    config.control_scale = 1.0
    controls.apply_config()
    arena.restart_match()

func _test_settings_saved_on_close() -> void:
    var path := TouchControlsConfig.SAVE_PATH
    var backup: PackedByteArray = FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
    var had_file := FileAccess.file_exists(path)
    if had_file:
        DirAccess.remove_absolute(path)
    arena.persist_touch_config = true
    pause_menu.open()
    var opacity: HSlider = pause_menu.get_node("%Opacity")
    var steps := 0
    var value := 0.3
    while value <= 0.951:
        opacity.value = value
        steps += 1
        value += 0.05
    await _frames(1)
    check(is_equal_approx(arena.touch_config.opacity, opacity.value), "Setup: the opacity applies live (%s)" % arena.touch_config.opacity)
    check(not FileAccess.file_exists(path), "The settings file must not be written at every slider step (%d steps)" % steps)
    pause_menu.close()
    check(FileAccess.file_exists(path), "Closing the pause menu must write the settings once")
    var saved := TouchControlsConfig.new()
    saved.load_from_disk(path)
    check(is_equal_approx(saved.opacity, opacity.value), "Saved opacity must be the last value (%s vs %s)" % [saved.opacity, opacity.value])
    # Closing again without change does not rewrite (no dirty state).
    DirAccess.remove_absolute(path)
    pause_menu.open()
    pause_menu.close()
    check(not FileAccess.file_exists(path), "Closing without change must not write the file")
    arena.persist_touch_config = false
    if had_file:
        var file := FileAccess.open(path, FileAccess.WRITE)
        file.store_buffer(backup)
        file.close()
    elif FileAccess.file_exists(path):
        DirAccess.remove_absolute(path)
