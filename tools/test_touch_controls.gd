extends SceneTree

## Issue #6: multitouch controls (scripts/input/touch_controls.gd) as an S1 input source.
## Injects InputEventScreenTouch/ScreenDrag with several finger indexes through the real
## viewport pipeline (Window.push_input -> _input) and, where noted, the handler directly.
## Headless only proves the logic; INP-06..INP-12 still require a physical phone.

const FighterInput = preload("res://scripts/input/fighter_input.gd")

var failures := 0
var arena: Node3D
var frost: CharacterBody3D
var controls: Control
var input: FighterInput

func check(condition: bool, description: String) -> void:
    if not condition:
        failures += 1
        push_error(description)

func _initialize() -> void:
    call_deferred("run_tests")

func run_tests() -> void:
    arena = load("res://scenes/arena_3d.tscn").instantiate()
    arena.persist_touch_config = false
    arena.get_node("Bot").ai_enabled = false
    root.add_child(arena)
    frost = arena.get_node("Frost")
    controls = arena.get_node("Interface/TouchControls")
    input = frost.input
    controls.show()
    controls.update_layout()
    for frame in range(60):
        await physics_frame
    _test_desktop_visibility()
    _test_layout()
    _test_dead_zone()
    _test_simultaneous_through_viewport()
    await _test_fighter_moves_jumps_and_attacks()
    _test_press_is_immediate()
    await _test_guard_held_then_released()
    _test_finger_slides_off_button()
    _test_same_button_two_fingers()
    _test_lost_release_and_hidden()
    _test_left_handed()
    await _test_focus_out_releases_everything()
    await _test_pause_button()
    print("Touch controls tests: ", "PASS" if failures == 0 else "FAIL", " (", failures, " failures)")
    quit(0 if failures == 0 else 1)

func _touch(index: int, position: Vector2, pressed: bool, through_viewport := true) -> void:
    var event := InputEventScreenTouch.new()
    event.index = index
    event.position = position
    event.pressed = pressed
    _send(event, through_viewport)

func _drag(index: int, position: Vector2, through_viewport := true) -> void:
    var event := InputEventScreenDrag.new()
    event.index = index
    event.position = position
    _send(event, through_viewport)

func _send(event: InputEvent, through_viewport: bool) -> void:
    if through_viewport:
        # in_local_coords: positions are already in UI units of the root viewport.
        root.push_input(event, true)
    else:
        controls.handle_input_event(event)

func _clear() -> void:
    controls.reset_touches()
    input.release_all()
    input.consume()

func _button(id: StringName) -> Vector2:
    return controls.button_centers[id]

func _test_desktop_visibility() -> void:
    # Headless desktop: no touchscreen, so the controls are hidden by default and the
    # keyboard Hint is shown; on Android the controls show and the Hint is hidden.
    var config := TouchControlsConfig.new()
    check(controls.should_show(config) == (OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()), "Visibility must follow the touch capability")
    config.force_visible = true
    check(controls.should_show(config), "force_visible must show the controls on desktop")
    check(arena.get_node("Interface/Hint").visible != controls.should_show(TouchControlsConfig.new()), "Keyboard Hint must be hidden exactly when touch controls show")
    for name in ["Left", "Right", "Jump", "Attack"]:
        check(not arena.has_node("Interface/" + name), "Provisional Button %s must be removed" % name)

func _test_layout() -> void:
    var base_rects: Array[Rect2] = arena.decor_screen_rects()
    check(base_rects.size() == 2, "Both spring mushrooms must be projected on screen")
    var original_size: Vector2 = controls.size
    # Stretch "expand" on a 1280x720 base: 16:9, 19.5:9, 20:9 phones and a 16:10 tablet.
    for view in [Vector2(1280, 720), Vector2(1560, 720), Vector2(1600, 720), Vector2(1280, 800)]:
        for left_handed in [false, true]:
            controls.config.left_handed = left_handed
            controls.size = view
            # Keep-height orthographic camera: the world is centred, scale unchanged.
            var shifted: Array[Rect2] = []
            for rect in base_rects:
                shifted.append(Rect2(rect.position + (view - Vector2(1280, 720)) * 0.5, rect.size))
            controls.set_avoid_rects(shifted)
            var rects: Array[Rect2] = controls.control_rects()
            var screen := Rect2(Vector2.ZERO, view)
            var label := "%s %s" % [view, "left-handed" if left_handed else "right-handed"]
            for i in rects.size():
                check(screen.encloses(rects[i]), "Control %d off-screen at %s: %s" % [i, label, rects[i]])
                check(rects[i].size.x >= controls.min_touch_dp and rects[i].size.y >= controls.min_touch_dp, "Touch target below 48 dp at %s" % label)
                for j in range(i + 1, rects.size()):
                    check(not rects[i].intersects(rects[j]), "Controls %d and %d overlap at %s" % [i, j, label])
                for decor in shifted:
                    check(not rects[i].intersects(decor), "Control %d hides a mushroom at %s" % [i, label])
            var stick_left: bool = controls.joystick_center.x < view.x * 0.5
            check(stick_left == not left_handed, "Joystick side must follow the handedness at %s" % label)
    controls.config.left_handed = false
    controls.size = original_size
    arena._update_decor_avoidance()

func _test_dead_zone() -> void:
    _clear()
    var center: Vector2 = controls.joystick_center
    var radius: float = controls.joystick_size
    # INP-01: 0.15 is inside the 0.20 radial dead zone, 0.25 moves.
    _touch(0, center + Vector2(radius * 0.15, 0), true)
    check(input.get_axis() == Vector2.ZERO, "Axis 0.15 must stay in the dead zone")
    _drag(0, center + Vector2(radius * 0.25, 0))
    check(input.get_axis().x > 0.0, "Axis 0.25 must move")
    # INP-02: 0.6 gives (0.6 - 0.2) / 0.8 = 0.5 of move_speed.
    _drag(0, center + Vector2(radius * 0.6, 0))
    check(absf(input.get_axis().x - 0.5) < 0.025, "Axis 0.6 must map to 0.5 (got %s)" % input.get_axis())
    # Down on screen is y = -1 in the contract (voluntary drop of #5: move.y < -0.5).
    _drag(0, center + Vector2(0, radius * 2.0))
    check(input.get_axis().y < -0.95 and absf(input.get_axis().x) < 0.01, "Dragging down must give y = -1")
    _drag(0, center + Vector2(0, -radius))
    check(input.get_axis().y > 0.95, "Dragging up must give y = +1")
    _touch(0, center, false)
    check(input.get_axis() == Vector2.ZERO, "Lifting the joystick finger must zero the axis")

func _test_simultaneous_through_viewport() -> void:
    _clear()
    var center: Vector2 = controls.joystick_center
    _touch(0, center, true)
    _drag(0, center + Vector2(controls.joystick_size, 0))
    _touch(1, _button(&"a"), true)
    _touch(2, _button(&"x"), true)
    check(controls.active_finger_count() == 3, "Window.push_input must reach the touch controls (3 fingers tracked)")
    var frame: FighterInput.Frame = input.consume()
    check(frame.move.x > 0.95, "Joystick must keep moving while A and X are pressed")
    check(frame.is_pressed(FighterInput.JUMP) and frame.is_pressed(FighterInput.ATTACK), "A and X must both press in the same tick as the joystick")
    _touch(1, _button(&"a"), false)
    _touch(2, _button(&"x"), false)
    frame = input.consume()
    check(frame.move.x > 0.95 and frame.is_released(FighterInput.JUMP) and frame.is_released(FighterInput.ATTACK), "Lifting A/X must not stop the joystick")
    _touch(0, center, false)

func _test_fighter_moves_jumps_and_attacks() -> void:
    _clear()
    frost.position = Vector3(-3.5, 0.6, 0.0)
    frost.velocity = Vector3.ZERO
    for frame in range(20):
        await physics_frame
    var start_x: float = frost.position.x
    var center: Vector2 = controls.joystick_center
    _touch(0, center + Vector2(controls.joystick_size, 0), true)
    for frame in range(3):
        await physics_frame
    _touch(1, _button(&"a"), true)
    await physics_frame
    await physics_frame
    check(frost.velocity.y > 0.0, "A must jump while the joystick is held (INP-06 logic)")
    _touch(2, _button(&"x"), true)
    await physics_frame
    await physics_frame
    check(frost.animation_state == "Attack", "X must attack during the jump while moving (INP-07 logic)")
    check(frost.velocity.x > 0.0, "Movement must continue during jump + attack")
    _touch(1, _button(&"a"), false)
    _touch(2, _button(&"x"), false)
    _touch(0, center, false)
    check(frost.position.x > start_x + 0.3, "Frost must have moved right")
    for frame in range(60):
        await physics_frame

func _test_press_is_immediate() -> void:
    _clear()
    for id in [&"a", &"x", &"y", &"b"]:
        var action: StringName = controls.BUTTONS[id]["action"]
        _touch(5, _button(id), true, false)
        var frame: FighterInput.Frame = input.consume()
        check(frame.is_pressed(action) and frame.is_held(action) and not frame.is_released(action), "%s must fire on touch-down, before release" % id)
        _touch(5, _button(id), false, false)
        frame = input.consume()
        check(frame.is_released(action) and not frame.is_held(action), "%s must release on touch-up" % id)

func _test_guard_held_then_released() -> void:
    _clear()
    _touch(3, _button(&"b"), true)
    var center: Vector2 = controls.joystick_center
    _touch(4, center + Vector2(-controls.joystick_size, 0), true)
    for frame in range(30):
        await physics_frame
        _drag(4, center + Vector2(-controls.joystick_size, controls.joystick_size * 0.2 * sin(frame)))
        check(input.is_held(FighterInput.GUARD), "B must stay held while the joystick moves (frame %d)" % frame)
    check(frost.animation_state == "Block", "Held B must keep the guard pose")
    _touch(3, _button(&"b"), false)
    check(not input.is_held(FighterInput.GUARD), "Releasing B must release the guard")
    var frame_state: FighterInput.Frame = input.consume()
    check(frame_state.is_released(FighterInput.GUARD), "Releasing B must emit a release edge")
    _touch(4, center, false)

func _test_finger_slides_off_button() -> void:
    _clear()
    _touch(6, _button(&"x"), true)
    input.consume()
    # Sliding far away (top of the screen) releases: no stuck attack.
    _drag(6, Vector2(controls.size.x * 0.5, 200))
    check(not input.is_held(FighterInput.ATTACK), "Sliding off X must release it")
    check(input.consume().is_released(FighterInput.ATTACK), "Sliding off must emit a release edge")
    # Sliding onto another button presses it (thumb roll from X to Y).
    _drag(6, _button(&"y"))
    check(input.is_held(FighterInput.SPECIAL), "Sliding onto Y must press it")
    _touch(6, _button(&"y"), false)
    check(not input.is_held(FighterInput.SPECIAL) and controls.active_finger_count() == 0, "Lifting after a slide must release everything")
    # A drag from a finger that never touched a control is ignored.
    _drag(9, _button(&"a"))
    check(not input.is_held(FighterInput.JUMP), "An untracked finger dragging over A must not press it")

func _test_same_button_two_fingers() -> void:
    _clear()
    _touch(1, _button(&"a"), true, false)
    _touch(2, _button(&"a") + Vector2(6, 0), true, false)
    _touch(1, _button(&"a"), false, false)
    check(input.is_held(FighterInput.JUMP), "A stays held while a second finger is still on it")
    _touch(2, _button(&"a"), false, false)
    check(not input.is_held(FighterInput.JUMP), "A releases when the last finger lifts")

func _test_lost_release_and_hidden() -> void:
    _clear()
    var center: Vector2 = controls.joystick_center
    _touch(0, center + Vector2(controls.joystick_size, 0), true, false)
    # Same index pressed again without release (lost event): the old hold is dropped.
    _touch(0, _button(&"b"), true, false)
    check(input.get_axis() == Vector2.ZERO and input.is_held(FighterInput.GUARD), "A re-used finger index must drop its previous control")
    controls.hide()
    check(not input.is_held(FighterInput.GUARD) and controls.active_finger_count() == 0, "Hiding the controls must release them")
    _touch(1, _button(&"a"), true, false)
    check(not input.is_held(FighterInput.JUMP), "Hidden controls must ignore touches")
    controls.show()

func _test_left_handed() -> void:
    _clear()
    var right_handed_stick: Vector2 = controls.joystick_center
    controls.config.left_handed = true
    controls.apply_config()
    check(controls.joystick_center.x > controls.size.x * 0.5, "Left-handed: joystick on the right")
    check(_button(&"a").x < controls.size.x * 0.5, "Left-handed: buttons on the left")
    check(_button(&"b").x < _button(&"x").x, "Left-handed: the diamond is mirrored (B on the outer side)")
    _touch(0, right_handed_stick + Vector2(controls.joystick_size, 0), true, false)
    check(input.get_axis() == Vector2.ZERO, "Left-handed: the old joystick place must not move")
    _touch(0, right_handed_stick, false, false)
    _touch(0, controls.joystick_center, true, false)
    _drag(0, controls.joystick_center + Vector2(-controls.joystick_size, 0), false)
    _touch(1, _button(&"a"), true, false)
    check(input.get_axis().x < -0.95 and input.is_held(FighterInput.JUMP), "Left-handed joystick + A must work together")
    _touch(0, controls.joystick_center, false, false)
    _touch(1, _button(&"a"), false, false)
    controls.config.left_handed = false
    controls.apply_config()

func _test_focus_out_releases_everything() -> void:
    _clear()
    var center: Vector2 = controls.joystick_center
    _touch(0, center + Vector2(controls.joystick_size, 0), true)
    _touch(1, _button(&"b"), true)
    _touch(2, _button(&"a"), true)
    check(input.get_axis().x > 0.9 and input.is_held(FighterInput.GUARD), "Setup: joystick and B held")
    # INP-05/INP-09 logic: the OS defocuses the app (home button, notification shade).
    arena.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    check(input.get_axis() == Vector2.ZERO, "Focus loss must zero the joystick")
    for action in FighterInput.ACTIONS:
        check(not input.is_held(action), "Focus loss must release %s" % action)
    check(controls.active_finger_count() == 0, "Focus loss must forget every finger")
    var pause_menu = arena.get_node("Interface/PauseMenu")
    check(pause_menu.is_open() and paused, "Focus loss must open the pause menu (orchestrator decision)")
    var frame: FighterInput.Frame = input.consume()
    check(frame.move == Vector2.ZERO and frame.pressed.is_empty() and frame.held.is_empty(), "No pending edge may survive the focus loss")
    # Touches while paused are ignored (controls are pausable), then resume.
    _touch(3, _button(&"x"), true)
    check(not input.is_held(FighterInput.ATTACK), "Touches during pause must not press")
    pause_menu.close()
    check(not paused, "Resume must unpause the tree")
    # Old fingers still moving after resume must not resurrect anything.
    _drag(0, center + Vector2(controls.joystick_size, 0))
    _touch(1, _button(&"b"), false)
    _touch(3, _button(&"x"), false)
    # The Block pose itself fades 0.1 s after the last held tick.
    for i in range(12):
        await physics_frame
    check(input.get_axis() == Vector2.ZERO and not input.is_held(FighterInput.GUARD), "No command may be stuck after resume")
    check(frost.action_state != "Block", "No guard pose may remain after resume")
    # Even without the arena pause, the source itself still releases on focus loss.
    _touch(0, center + Vector2(controls.joystick_size, 0), true)
    controls.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    check(input.get_axis() == Vector2.ZERO and controls.active_finger_count() == 0, "The touch source must release itself on focus loss")

func _test_pause_button() -> void:
    _clear()
    var pause_menu = arena.get_node("Interface/PauseMenu")
    _touch(0, controls.joystick_center + Vector2(controls.joystick_size, 0), true)
    _touch(1, _button(&"b"), true)
    # Pause with a second finger while the joystick and B are held.
    _touch(2, controls.pause_rect.get_center(), true)
    check(pause_menu.is_open() and paused, "Pause button must open the pause menu")
    check(input.get_axis() == Vector2.ZERO and not input.is_held(FighterInput.GUARD), "Pause must release joystick and B")
    _touch(2, controls.pause_rect.get_center(), false)
    pause_menu.close()
    await physics_frame
    var frame: FighterInput.Frame = input.consume()
    check(frame.move == Vector2.ZERO and frame.held.is_empty() and frame.pressed.is_empty(), "Resume must not replay any input")
    # Settings changed in the pause menu apply to the controls.
    controls.config.opacity = 0.4
    controls.config.control_scale = 1.3
    pause_menu.config_changed.emit()
    check(is_equal_approx(controls.button_size, controls.button_radius * 1.3), "Size setting must resize the buttons")
    controls.config.control_scale = 1.0
    pause_menu.config_changed.emit()
