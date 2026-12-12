extends SceneTree

## Issue #6 (S1 fixes): layout of the touch controls on the target screen formats.
## For each format, safe area and handedness:
## - every control (joystick, A/X/Y/B, pause) inside the screen AND the safe area;
## - every touch target >= 48 dp (Android dp: px = dp * densityDpi / 160);
## - no overlap between controls, nor with the health bars, the pause button, REJOUER;
## - at the default size, no overlap with the side/upper platforms and the spring mushrooms.
##
## Simulation (headless, no real display):
## - the root window is resized (root.size) so stretch "canvas_items" + aspect "expand"
##   computes the real UI viewport (e.g. 2400x1080 -> 1600x720 UI units) and the camera
##   projects the platforms for that aspect;
## - the screen density and the safe area are injected through
##   TouchControls.simulated_display (DisplayServer has no DPI/safe area in headless);
##   densities are typical Android densityDpi buckets, cutouts are generous assumptions;
## - rectangles are compared, not pixels: a real phone can still differ (rounded corners,
##   OEM cutout shapes, gesture bar behaviour). Physical validation stays required.

const BASE := Vector2(1280, 720)
## name, window pixels, densityDpi (typical bucket, high side of the range).
const FORMATS := [
    ["20:9 2400x1080", Vector2(2400, 1080), 440],
    ["19.5:9 2340x1080", Vector2(2340, 1080), 440],
    ["16:9 1920x1080", Vector2(1920, 1080), 420],
    ["4:3 tablet 2048x1536", Vector2(2048, 1536), 320],
    ["18:9 low-end 1440x720", Vector2(1440, 720), 320],
]

var failures := 0
var checks := 0
var arena: Node3D
var controls: Control

func check(condition: bool, description: String) -> void:
    checks += 1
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
    controls = arena.get_node("Interface/TouchControls")
    controls.show()
    for format in FORMATS:
        await _test_format(format[0], format[1], format[2])
    print("Touch layout: %d checks on %d formats" % [checks, FORMATS.size()])
    print("Touch layout tests: ", "PASS" if failures == 0 else "FAIL", " (", failures, " failures)")
    quit(0 if failures == 0 else 1)

## Safe areas in window pixels: none, then a landscape camera cutout of 10 % of the
## height on the left (rotation 90) or on the right (rotation 270). The app runs in
## immersive mode and Godot 4.4 reports the display cutout as the safe area, so no
## navigation bar inset is simulated; a 3 % top/bottom inset covers rounded corners.
func _safe_areas(window: Vector2) -> Array:
    var cutout := roundf(window.y * 0.1)
    var corner := roundf(window.y * 0.03)
    return [
        ["full screen", Rect2(Vector2.ZERO, window)],
        ["cutout left", Rect2(Vector2(cutout, corner), window - Vector2(cutout, corner * 2.0))],
        ["cutout right", Rect2(Vector2(0, corner), window - Vector2(cutout, corner * 2.0))],
    ]

func _test_format(name: String, window: Vector2, dpi: int) -> void:
    root.size = Vector2i(window)
    await process_frame
    await process_frame
    var view: Vector2 = root.get_visible_rect().size
    var aspect := window.x / window.y
    var expected_view := Vector2(BASE.y * aspect, BASE.y) if aspect >= BASE.x / BASE.y else Vector2(BASE.x, BASE.x / aspect)
    check(view.is_equal_approx(expected_view), "%s: stretch expand must give %s UI units (got %s)" % [name, expected_view, view])
    check(controls.size.is_equal_approx(view), "%s: touch controls must cover the viewport (%s)" % [name, controls.size])
    var px_per_unit := minf(window.x / view.x, window.y / view.y)
    var min_units := 48.0 * dpi / 160.0 / px_per_unit
    var decor: Array[Rect2] = _mushroom_rects()
    var platforms: Array[Rect2] = _platform_rects()
    check(decor.size() == 2 and platforms.size() == 3, "%s: mushrooms and platforms must be projected" % name)
    var hud := _hud_rects()
    for safe in _safe_areas(window):
        var safe_ui := Rect2(safe[1].position / px_per_unit, safe[1].size / px_per_unit)
        for left_handed in [false, true]:
            for scale in [1.0, 0.75, 1.5]:
                var label := "%s, %s, %s, scale %.2f" % [name, safe[0], "left-handed" if left_handed else "right-handed", scale]
                controls.config.left_handed = left_handed
                controls.config.control_scale = scale
                if "simulated_display" in controls:
                    controls.simulated_display = {"window_size": window, "dpi": dpi, "safe_area": safe[1]}
                arena._update_decor_avoidance()
                _check_layout(label, view, safe_ui, min_units, hud, decor, platforms, scale == 1.0)
    controls.config.left_handed = false
    controls.config.control_scale = 1.0

func _check_layout(label: String, view: Vector2, safe_ui: Rect2, min_units: float, hud: Dictionary, decor: Array[Rect2], platforms: Array[Rect2], default_size: bool) -> void:
    var named := _control_rects()
    var names := named.keys()
    var screen := Rect2(Vector2.ZERO, view)
    for i in names.size():
        var rect: Rect2 = named[names[i]]
        check(screen.encloses(rect), "%s: %s off-screen %s" % [label, names[i], rect])
        check(safe_ui.grow(0.5).encloses(rect), "%s: %s outside the safe area %s (%s)" % [label, names[i], safe_ui, rect])
        check(rect.size.x >= min_units - 0.01 and rect.size.y >= min_units - 0.01, "%s: %s below 48 dp (%.1f < %.1f units)" % [label, names[i], rect.size.x, min_units])
        for j in range(i + 1, names.size()):
            check(not _shapes_overlap(names[i], rect, names[j], named[names[j]]), "%s: %s overlaps %s" % [label, names[i], names[j]])
        for hud_name in hud:
            if names[i] == "pause" and hud_name == "pause":
                continue
            check(not _shapes_overlap(names[i], rect, "", hud[hud_name]), "%s: %s overlaps %s" % [label, names[i], hud_name])
        if default_size and names[i] != "pause":
            for platform in platforms:
                check(not _shapes_overlap(names[i], rect, "", platform), "%s: %s hides a platform %s (%s)" % [label, names[i], platform, rect])
            for mushroom in decor:
                check(not _shapes_overlap(names[i], rect, "", mushroom), "%s: %s hides a mushroom %s (%s)" % [label, names[i], mushroom, rect])
    # Handedness and roles: joystick on the thumb side, diamond with Y above A.
    var left_handed: bool = controls.config.left_handed
    check((controls.joystick_center.x < view.x * 0.5) != left_handed, "%s: joystick on the wrong side" % label)
    var centers: Dictionary = controls.button_centers
    check(centers[&"y"].y < centers[&"a"].y and (centers[&"b"].x > centers[&"x"].x) != left_handed, "%s: diamond order must stay Y top, A bottom, B outer" % label)

## The joystick and A/X/Y/B are drawn as discs (their bounding square is given), the
## pause button and the HUD as rectangles: compare the real shapes.
func _is_disc(name: String) -> bool:
    return name != "" and name != "pause"

func _shapes_overlap(name_a: String, a: Rect2, name_b: String, b: Rect2) -> bool:
    if not a.intersects(b):
        return false
    if _is_disc(name_a) and _is_disc(name_b):
        return a.get_center().distance_to(b.get_center()) < (a.size.x + b.size.x) * 0.5
    if _is_disc(name_a) or _is_disc(name_b):
        var disc := a if _is_disc(name_a) else b
        var box := b if _is_disc(name_a) else a
        var center := disc.get_center()
        var closest := Vector2(clampf(center.x, box.position.x, box.end.x), clampf(center.y, box.position.y, box.end.y))
        return center.distance_to(closest) < disc.size.x * 0.5
    return true

func _control_rects() -> Dictionary:
    var rects := {}
    var stick: float = controls.joystick_size
    rects["joystick"] = Rect2(controls.joystick_center - Vector2.ONE * stick, Vector2.ONE * stick * 2.0)
    for id in controls.button_centers:
        var radius: float = controls.button_size
        rects[String(id).to_upper()] = Rect2(controls.button_centers[id] - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
    rects["pause"] = controls.pause_rect
    return rects

func _hud_rects() -> Dictionary:
    var interface := arena.get_node("Interface")
    var rects := {}
    for node_name in ["PlayerHealth", "BotHealth", "Replay", "ReferenceButton"]:
        rects[node_name] = (interface.get_node(node_name) as Control).get_global_rect()
    rects["pause"] = controls.pause_rect
    return rects

## Projected independently of the arena helpers (same maths: mesh AABB corners).
func _mushroom_rects() -> Array[Rect2]:
    var rects: Array[Rect2] = []
    for decor in arena.get_node("Forest").get_children():
        if String(decor.name).begins_with("Mushroom"):
            rects.append(_screen_bounds(decor))
    return rects

func _platform_rects() -> Array[Rect2]:
    var rects: Array[Rect2] = []
    for platform_name in ["LeftPlatform", "RightPlatform", "UpperPlatform"]:
        rects.append(_screen_bounds(arena.get_node(platform_name)))
    return rects

func _screen_bounds(node: Node) -> Rect2:
    var camera := root.get_camera_3d()
    var bounds := Rect2()
    var first := true
    for mesh in node.find_children("*", "MeshInstance3D", true, false):
        var box: AABB = mesh.global_transform * mesh.get_aabb()
        for corner in 8:
            var point := camera.unproject_position(box.get_endpoint(corner))
            bounds = Rect2(point, Vector2.ZERO) if first else bounds.expand(point)
            first = false
    return bounds
