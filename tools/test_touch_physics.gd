extends SceneTree

## Cross-PR integration (#6 touch -> #5 physics): drop-through and double jump driven by real touch events.
var failures := 0
var arena; var frost; var controls

func check(c: bool, d: String) -> void:
    if not c:
        failures += 1
        push_error(d)

func _initialize() -> void:
    call_deferred("run")

func _touch(i: int, p: Vector2, down: bool) -> void:
    var e := InputEventScreenTouch.new(); e.index = i; e.position = p; e.pressed = down
    root.push_input(e, true)

func _ticks(n: int) -> void:
    for k in range(n):
        await physics_frame

func run() -> void:
    arena = load("res://scenes/arena_3d.tscn").instantiate()
    arena.persist_touch_config = false
    arena.get_node("Bot").ai_enabled = false
    root.add_child(arena)
    frost = arena.get_node("Frost")
    controls = arena.get_node("Interface/TouchControls")
    controls.show(); controls.update_layout()
    await _ticks(40)
    var a: Vector2 = controls.button_centers[&"a"]
    var stick: Vector2 = controls.joystick_center
    # 1. Drop through LeftPlatform with joystick down + A.
    frost.global_position = Vector3(-5.5, 2.1, 0); frost.velocity = Vector3.ZERO
    await _ticks(40)
    var top_y: float = frost.global_position.y
    check(frost.is_on_floor() and top_y > 1.9, "Frost must stand on LeftPlatform (y=%.2f)" % top_y)
    _touch(0, stick + Vector2(0, controls.joystick_size), true)
    await _ticks(3)
    _touch(1, a, true)
    var max_y := top_y
    for k in range(40):
        await physics_frame
        max_y = maxf(max_y, frost.global_position.y)
    _touch(1, a, false); _touch(0, stick, false)
    check(max_y < top_y + 0.05, "Down + A must not jump (max %.2f)" % max_y)
    check(frost.global_position.y < 1.0, "Down + A must drop through the platform (y=%.2f)" % frost.global_position.y)
    await _ticks(60)
    # 2. Double jump from the ground onto UpperPlatform (top 3.25) with touch A.
    frost.global_position = Vector3(0, 0.6, 0); frost.velocity = Vector3.ZERO
    await _ticks(40)
    _touch(1, a, true); await _ticks(24); _touch(1, a, false)
    await _ticks(2)
    _touch(1, a, true); await _ticks(30); _touch(1, a, false)
    await _ticks(60)
    check(frost.is_on_floor() and frost.global_position.y > 3.1, "Touch double jump must land on UpperPlatform (y=%.2f)" % frost.global_position.y)
    # 3. Single jump alone must NOT reach it.
    frost.global_position = Vector3(0, 0.6, 0); frost.velocity = Vector3.ZERO
    await _ticks(40)
    _touch(1, a, true); await _ticks(40); _touch(1, a, false)
    await _ticks(60)
    check(frost.global_position.y < 1.0, "Single touch jump must not reach UpperPlatform (y=%.2f)" % frost.global_position.y)
    arena.free()
    print("Touch-physics integration tests: ", "PASS" if failures == 0 else "FAIL", " (", failures, " failures)")
    quit(0 if failures == 0 else 1)
