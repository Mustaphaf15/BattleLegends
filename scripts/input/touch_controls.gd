extends Control

## Multitouch controls for Android (issue #6), an input source of the S1 contract
## (docs/architecture/INPUT_CONTRACT.md). Writes ONLY through `target` (fighter.input):
## - analog joystick -> set_axis(&"touch_joystick"), radial dead zone, y up = +1;
## - A/X/Y/B buttons -> press/release on touch-down/touch-up, one source id per button.
##
## Fingers are tracked by InputEventScreenTouch/ScreenDrag index, so the joystick and
## several buttons act at the same time. It does not use Button nodes: in Godot 4.4 a
## Button only reacts to the single emulated mouse pointer (no multitouch).
## mouse_filter is IGNORE so the regular HUD buttons keep working.

const FighterInput = preload("res://scripts/input/fighter_input.gd")

signal pause_requested

const JOYSTICK_SOURCE := &"touch_joystick"
## Button id -> source id, action, label, caption, accent (palette of BIBLE §1.4).
const BUTTONS := {
    &"a": {"source": &"touch_a", "action": FighterInput.JUMP, "label": "A", "caption": "SAUT", "accent": Color("#a2f2ff")},
    &"x": {"source": &"touch_x", "action": FighterInput.ATTACK, "label": "X", "caption": "ATTAQUE", "accent": Color("#73a6ff")},
    &"y": {"source": &"touch_y", "action": FighterInput.SPECIAL, "label": "Y", "caption": "SPÉCIAL", "accent": Color("#ffc857")},
    &"b": {"source": &"touch_b", "action": FighterInput.GUARD, "label": "B", "caption": "GARDE", "accent": Color("#6bcca3")},
}
## Diamond offsets (right-handed): A bottom, B right, X left, Y top. The diamond is
## flattened (button_spacing_y < button_spacing) so it stays below the side platforms.
const DIAMOND := {&"a": Vector2(0, 1), &"b": Vector2(1, 0), &"x": Vector2(-1, 0), &"y": Vector2(0, -1)}
const BASE_FILL := Color("#091221")
const RIM := Color("#d0eaff")
const PRESSED_FILL := Color("#287dba")

@export var config: TouchControlsConfig
## Sizes in UI units (base viewport 1280x720) at control_scale 1.
@export var joystick_radius := 80.0
@export var button_radius := 42.0
## Horizontal (X/B) and vertical (Y/A) distance from the diamond centre to a button.
## Raised when needed so that neighbours never overlap (gap: button_gap).
@export var button_spacing := 90.0
@export var button_spacing_y := 50.0
@export var button_gap := 8.0
## Minimum distance to the screen edge (inside the safe area).
@export var edge_margin := Vector2(36.0, 20.0)
## Minimum touch target (Android guideline: 48 dp, about 9 mm).
@export var min_touch_dp := 48.0
## Gap kept around avoided rects (spring mushrooms, platforms) when moving the controls aside.
@export var decor_clearance := 14.0
## Minimum gap between the joystick and the button diamond.
@export var group_gap := 24.0
## Maximum inward shift to clear the décor; past it, the semi-transparency keeps it visible.
@export var max_avoid_shift := 360.0

var target: FighterInput:
    set(value):
        if target != value:
            reset_touches()
        target = value

## Layout, in local coordinates (computed by update_layout()).
var joystick_center := Vector2.ZERO
var joystick_size := 80.0
var button_centers := {}
var button_size := 44.0
var pause_rect := Rect2()
var avoid_rects: Array[Rect2] = []
var safe_insets := PackedFloat32Array([0.0, 0.0, 0.0, 0.0]) # left, top, right, bottom
## Display simulation for headless tests (tools/test_touch_layout.gd). Empty = real device.
## Keys: "window_size" (Vector2, pixels), "dpi" (int, Android densityDpi),
## "safe_area" (Rect2, pixels, in window coordinates).
var simulated_display := {}

var _joystick_finger := -1
var _knob := Vector2.ZERO           # raw stick position, screen orientation, length <= 1
var _finger_button := {}            # finger index -> button id (&"" after sliding off)
var _button_fingers := {}           # button id -> {finger index: true}

func _ready() -> void:
    if config == null:
        config = TouchControlsConfig.new()
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    visible = should_show(config)
    update_layout()

## Touch controls are shown on mobile / touch screens, or when forced (debug, tests).
static func should_show(settings: TouchControlsConfig) -> bool:
    return (settings != null and settings.force_visible) or OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()

## Radial dead zone, rescaled so the output ramps from 0 at the edge of the zone.
static func apply_dead_zone(stick: Vector2, dead: float) -> Vector2:
    var magnitude := stick.length()
    if magnitude <= dead or dead >= 1.0:
        return Vector2.ZERO
    return stick / magnitude * minf((magnitude - dead) / (1.0 - dead), 1.0)

## Re-applies the configuration (side, size, opacity). Releases what was held.
func apply_config() -> void:
    reset_touches()
    update_layout()

func set_avoid_rects(rects: Array[Rect2]) -> void:
    avoid_rects = rects
    update_layout()

## Releases every touch source and forgets the fingers (pause, focus loss, hide).
func reset_touches() -> void:
    if target != null:
        target.release_source(JOYSTICK_SOURCE)
        for id in BUTTONS:
            target.release_source(BUTTONS[id]["source"])
    _joystick_finger = -1
    _knob = Vector2.ZERO
    _finger_button.clear()
    _button_fingers.clear()
    queue_redraw()

func is_button_held(id: StringName) -> bool:
    return _button_fingers.has(id)

func active_finger_count() -> int:
    return _finger_button.size() + (1 if _joystick_finger >= 0 else 0)

func _notification(what: int) -> void:
    match what:
        NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_EXIT_TREE:
            reset_touches()
        NOTIFICATION_VISIBILITY_CHANGED:
            if not is_visible_in_tree():
                reset_touches()
        NOTIFICATION_RESIZED:
            update_layout()

func _input(event: InputEvent) -> void:
    if handle_input_event(event):
        get_viewport().set_input_as_handled()

## Entry point for touch events (also called directly by tests). Returns true when consumed.
func handle_input_event(event: InputEvent) -> bool:
    if target == null or not is_visible_in_tree():
        return false
    if event is InputEventScreenTouch:
        var touch := event as InputEventScreenTouch
        if touch.pressed:
            return _touch_down(touch.index, _to_local(touch.position))
        return _touch_up(touch.index)
    if event is InputEventScreenDrag:
        var drag := event as InputEventScreenDrag
        return _touch_drag(drag.index, _to_local(drag.position))
    return false

func _to_local(viewport_position: Vector2) -> Vector2:
    return get_global_transform_with_canvas().affine_inverse() * viewport_position

func _touch_down(index: int, point: Vector2) -> bool:
    # A press on a finger we still track means its release was lost: release it first.
    _touch_up(index)
    if pause_rect.has_point(point):
        pause_requested.emit()
        return true
    if _joystick_finger < 0 and point.distance_to(joystick_center) <= _joystick_hit_radius():
        _joystick_finger = index
        _update_joystick(point)
        return true
    var id := _button_at(point, 1.0)
    if id == &"":
        return false
    _finger_button[index] = id
    _hold_button(index, id)
    return true

func _touch_drag(index: int, point: Vector2) -> bool:
    if index == _joystick_finger:
        _update_joystick(point)
        return true
    if not _finger_button.has(index):
        return false
    # A finger that started on a button stays tracked (current may be &"" once it slid off).
    var current: StringName = _finger_button[index]
    # Small slop keeps the press while the thumb rolls; leaving it releases (no stuck press).
    if current != &"" and point.distance_to(button_centers[current]) <= _button_hit_radius() * 1.25:
        return true
    var next := _button_at(point, 1.0)
    if next == current:
        return true
    if current != &"":
        _release_button(index, current)
    _finger_button[index] = next
    if next != &"":
        _hold_button(index, next)
    return true

func _touch_up(index: int) -> bool:
    if index == _joystick_finger:
        _joystick_finger = -1
        _knob = Vector2.ZERO
        target.set_axis(JOYSTICK_SOURCE, Vector2.ZERO)
        queue_redraw()
        return true
    if _finger_button.has(index):
        if _finger_button[index] != &"":
            _release_button(index, _finger_button[index])
        _finger_button.erase(index)
        return true
    return false

func _update_joystick(point: Vector2) -> void:
    _knob = ((point - joystick_center) / joystick_size).limit_length(1.0)
    # Screen y grows downward; the contract wants y = +1 up, -1 down.
    var axis := apply_dead_zone(Vector2(_knob.x, -_knob.y), config.dead_zone)
    target.set_axis(JOYSTICK_SOURCE, axis)
    queue_redraw()

func _hold_button(index: int, id: StringName) -> void:
    var fingers: Dictionary = _button_fingers.get(id, {})
    if fingers.is_empty():
        target.press(BUTTONS[id]["source"], BUTTONS[id]["action"])
    fingers[index] = true
    _button_fingers[id] = fingers
    queue_redraw()

func _release_button(index: int, id: StringName) -> void:
    var fingers: Dictionary = _button_fingers.get(id, {})
    fingers.erase(index)
    if fingers.is_empty():
        _button_fingers.erase(id)
        target.release(BUTTONS[id]["source"], BUTTONS[id]["action"])
    queue_redraw()

func _button_at(point: Vector2, reach: float) -> StringName:
    var best := &""
    var best_distance := _button_hit_radius() * reach
    for id in button_centers:
        var distance := point.distance_to(button_centers[id])
        if distance <= best_distance:
            best = id
            best_distance = distance
    return best

func _button_hit_radius() -> float:
    # Generous hit area, but never reaching into the nearest neighbour's centre half.
    return minf(maxf(button_size * 1.12, min_touch_size() * 0.5), _neighbour_distance() * 0.53)

func _neighbour_distance() -> float:
    var spacing := Vector2(button_spacing_scaled(), button_spacing_y_scaled())
    return minf(spacing.length(), 2.0 * minf(spacing.x, spacing.y))

func _joystick_hit_radius() -> float:
    return joystick_size * 1.35

## Vertical spacing of the diamond (Y/A), at least half a button plus half the gap.
func button_spacing_y_scaled() -> float:
    return maxf(button_spacing_y * config.control_scale, button_size + button_gap * 0.5)

## Horizontal spacing (X/B): diagonal neighbours (A-B, Y-X...) must not overlap either:
## spacing_x^2 + spacing_y^2 >= (2 * radius + gap)^2.
func button_spacing_scaled() -> float:
    var reach := button_size * 2.0 + button_gap
    var spacing_y := button_spacing_y_scaled()
    return maxf(maxf(button_spacing * config.control_scale, sqrt(maxf(reach * reach - spacing_y * spacing_y, 0.0))), button_size + button_gap * 0.5)

func _view_size() -> Vector2:
    return size if size.x > 0.0 else get_viewport_rect().size

func _uses_display_metrics() -> bool:
    return not simulated_display.is_empty() or OS.has_feature("mobile")

func _window_rect() -> Rect2:
    if simulated_display.has("window_size"):
        return Rect2(Vector2.ZERO, simulated_display["window_size"])
    return Rect2(Vector2(DisplayServer.window_get_position()), Vector2(DisplayServer.window_get_size()))

## Minimum touch target in UI units: 48 dp converted with the screen DPI and the stretch scale.
func min_touch_size() -> float:
    if not _uses_display_metrics():
        return min_touch_dp
    var dpi := float(simulated_display.get("dpi", DisplayServer.screen_get_dpi()))
    if dpi <= 0.0:
        dpi = 160.0
    var window_size := _window_rect().size
    var view := _view_size()
    if window_size.x <= 0.0 or view.x <= 0.0:
        return min_touch_dp
    var pixels_per_unit := minf(window_size.x / view.x, window_size.y / view.y)
    return clampf(min_touch_dp * dpi / 160.0 / pixels_per_unit, min_touch_dp * 0.5, min_touch_dp * 2.5)

## Safe area insets in UI units (Android/iOS only in Godot 4.4; zero elsewhere).
func _compute_safe_insets() -> PackedFloat32Array:
    if not _uses_display_metrics():
        return PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
    var window := _window_rect()
    var safe: Rect2 = simulated_display.get("safe_area", Rect2(DisplayServer.get_display_safe_area()))
    var inner := safe.intersection(window)
    if inner.size.x <= 0.0 or inner.size.y <= 0.0:
        return PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
    var to_ui := _view_size() / window.size
    return PackedFloat32Array([
        (inner.position.x - window.position.x) * to_ui.x,
        (inner.position.y - window.position.y) * to_ui.y,
        (window.end.x - inner.end.x) * to_ui.x,
        (window.end.y - inner.end.y) * to_ui.y,
    ])

func update_layout() -> void:
    if config == null:
        return
    safe_insets = _compute_safe_insets()
    var view := _view_size()
    var scale_factor := config.control_scale
    joystick_size = maxf(joystick_radius * scale_factor, min_touch_size())
    button_size = maxf(button_radius * scale_factor, min_touch_size() * 0.5)
    var spacing := Vector2(button_spacing_scaled(), button_spacing_y_scaled())
    var left := safe_insets[0] + edge_margin.x
    var right := view.x - safe_insets[2] - edge_margin.x
    var bottom := view.y - safe_insets[3] - edge_margin.y
    var stick_on_left := not config.left_handed
    # Joystick group (one circle) and button group (diamond), each anchored to a bottom corner.
    var stick_x := left + joystick_size if stick_on_left else right - joystick_size
    joystick_center = Vector2(stick_x, bottom - joystick_size)
    var cluster_half := spacing + Vector2.ONE * button_size
    var cluster_x := right - cluster_half.x if stick_on_left else left + cluster_half.x
    var cluster_center := Vector2(cluster_x, bottom - cluster_half.y)
    var mirror := 1.0 if stick_on_left else -1.0
    button_centers.clear()
    for id in DIAMOND:
        button_centers[id] = cluster_center + Vector2(DIAMOND[id].x * mirror, DIAMOND[id].y) * spacing
    # Keep the décor (spring mushrooms) visible: slide each group towards the centre.
    var stick_shift := _avoid_shift([joystick_center], joystick_size, 1.0 if stick_on_left else -1.0)
    joystick_center.x += stick_shift
    var buttons: Array = button_centers.values()
    var cluster_shift := _avoid_shift(buttons, button_size, -1.0 if stick_on_left else 1.0)
    # Never slide the diamond onto the joystick: a hidden décor is better than two
    # controls under the same thumb.
    var max_shift := 0.0
    if stick_on_left:
        var left_edge := INF
        for center in buttons:
            left_edge = minf(left_edge, center.x - button_size)
        max_shift = maxf(left_edge - (joystick_center.x + joystick_size + group_gap), 0.0)
    else:
        var right_edge := -INF
        for center in buttons:
            right_edge = maxf(right_edge, center.x + button_size)
        max_shift = maxf(joystick_center.x - joystick_size - group_gap - right_edge, 0.0)
    cluster_shift = clampf(cluster_shift, -max_shift, max_shift)
    for id in button_centers:
        button_centers[id] = button_centers[id] + Vector2(cluster_shift, 0.0)
    var pause_side := maxf(min_touch_size(), 60.0)
    pause_rect = Rect2(Vector2(view.x * 0.5 - pause_side * 0.5, safe_insets[1] + 14.0), Vector2(pause_side, pause_side))
    queue_redraw()

## Horizontal shift (towards `direction`) so that no circle overlaps an avoid rect.
func _avoid_shift(centers: Array, radius: float, direction: float) -> float:
    var shift := 0.0
    for _pass in 4:
        var needed := 0.0
        for center in centers:
            var moved: Vector2 = center + Vector2(shift, 0.0)
            for rect in avoid_rects:
                var grown := rect.grow(decor_clearance)
                var closest := Vector2(clampf(moved.x, grown.position.x, grown.end.x), clampf(moved.y, grown.position.y, grown.end.y))
                if moved.distance_to(closest) >= radius:
                    continue
                var target_x := grown.end.x + radius if direction > 0.0 else grown.position.x - radius
                needed = maxf(needed, absf(target_x - moved.x))
        if needed <= 0.0:
            break
        shift += needed * direction
        if absf(shift) >= max_avoid_shift:
            return clampf(shift, -max_avoid_shift, max_avoid_shift)
    return shift

## Screen rects of every control (for layout tests and overlap checks).
func control_rects() -> Array[Rect2]:
    var rects: Array[Rect2] = [Rect2(joystick_center - Vector2.ONE * joystick_size, Vector2.ONE * joystick_size * 2.0)]
    for id in button_centers:
        rects.append(Rect2(button_centers[id] - Vector2.ONE * button_size, Vector2.ONE * button_size * 2.0))
    rects.append(pause_rect)
    return rects

func _draw() -> void:
    if config == null:
        return
    var alpha := config.opacity
    var font := get_theme_default_font()
    # Joystick: dark translucent base, pale ice rim, faint dead-zone ring, knob.
    var stick_active := _joystick_finger >= 0
    var stick_alpha := maxf(alpha, 0.85) if stick_active else alpha
    draw_circle(joystick_center, joystick_size, Color(BASE_FILL, 0.45 * stick_alpha))
    draw_arc(joystick_center, joystick_size, 0.0, TAU, 48, Color(RIM, 0.55 * stick_alpha), 3.0, true)
    draw_arc(joystick_center, joystick_size * config.dead_zone, 0.0, TAU, 24, Color(RIM, 0.2 * stick_alpha), 1.5, true)
    var knob_center := joystick_center + _knob * joystick_size * 0.6
    draw_circle(knob_center, joystick_size * 0.4, Color(PRESSED_FILL if stick_active else RIM, 0.6 * stick_alpha))
    draw_arc(knob_center, joystick_size * 0.4, 0.0, TAU, 32, Color(RIM, 0.8 * stick_alpha), 2.0, true)
    # Buttons: letter + short caption so first-time players read the mapping.
    for id in button_centers:
        var info: Dictionary = BUTTONS[id]
        var center: Vector2 = button_centers[id]
        var held := is_button_held(id)
        var a := maxf(alpha, 0.9) if held else alpha
        var accent: Color = info["accent"]
        draw_circle(center, button_size, Color(PRESSED_FILL if held else BASE_FILL, (0.8 if held else 0.5) * a))
        draw_arc(center, button_size, 0.0, TAU, 40, Color(accent, 0.85 * a), 3.0, true)
        var letter_size := int(round(button_size * 0.62))
        var caption_size := int(round(maxf(button_size * 0.24, 10.0)))
        var width := button_size * 2.0
        draw_string(font, Vector2(center.x - button_size, center.y + letter_size * 0.22), info["label"], HORIZONTAL_ALIGNMENT_CENTER, width, letter_size, Color(accent, a))
        draw_string(font, Vector2(center.x - button_size, center.y + button_size * 0.62), info["caption"], HORIZONTAL_ALIGNMENT_CENTER, width, caption_size, Color(RIM, 0.85 * a))
    # Pause: two bars in a rounded translucent square.
    var pause_alpha := maxf(alpha, 0.5)
    draw_rect(pause_rect, Color(BASE_FILL, 0.55 * pause_alpha))
    draw_rect(pause_rect, Color(RIM, 0.55 * pause_alpha), false, 2.0)
    var bar := Vector2(pause_rect.size.x * 0.12, pause_rect.size.y * 0.42)
    var middle := pause_rect.get_center()
    draw_rect(Rect2(middle + Vector2(-bar.x * 1.8, -bar.y * 0.5), bar), Color(RIM, 0.9 * pause_alpha))
    draw_rect(Rect2(middle + Vector2(bar.x * 0.8, -bar.y * 0.5), bar), Color(RIM, 0.9 * pause_alpha))
