class_name TouchUiBridge
extends Node

## Multitouch support for one regular HUD/menu Control (issue #6, S1 fixes).
##
## Godot 4.4 GUI controls only receive the *emulated* mouse, and
## `pointing/emulate_mouse_from_touch` emulates a single finger: the first one that
## goes down while no other finger is emulated. While the joystick is held by finger 0,
## a tap on REJOUER/REPRENDRE with finger 1 never reaches the Button.
##
## The bridge is a child node of the control (it inherits its pause mode):
## - it handles InputEventScreenTouch/ScreenDrag of ANY finger index on the control;
## - it swallows the emulated mouse events (device == DEVICE_ID_EMULATION) that start on
##   the control, so a tap from the emulated finger is not delivered twice;
## - real mouse, keyboard and gamepad events are untouched (desktop keeps working).
##
## Buttons fire on release inside (like Button's default ACTION_MODE_BUTTON_RELEASE);
## toggle buttons (CheckButton) flip their state; Range controls (HSlider) follow the
## finger. Tests call handle_input_event() or inject events with Window.push_input.

## Brightness applied while a finger holds the control (feedback; Button cannot be
## put in its "pressed" draw mode from outside).
const HELD_MODULATE := Color(0.78, 0.9, 1.0)

var control: Control

var _fingers := {}              # finger index -> true, for touches that started on the control
var _swallow_emulated := false  # an emulated mouse press started on the control
var _base_modulate := Color.WHITE

## Adds a bridge under `target` and returns it. Calling it twice returns the same bridge.
static func attach(target: Control) -> TouchUiBridge:
    for child in target.get_children():
        if child is TouchUiBridge:
            return child
    var bridge := TouchUiBridge.new()
    bridge.name = "TouchUiBridge"
    bridge.control = target
    target.add_child(bridge, false, Node.INTERNAL_MODE_BACK)
    return bridge

func _ready() -> void:
    if control == null:
        control = get_parent() as Control
    _base_modulate = control.modulate

func _notification(what: int) -> void:
    if what == NOTIFICATION_EXIT_TREE or what == NOTIFICATION_PAUSED:
        _reset()

func _input(event: InputEvent) -> void:
    # Read the viewport first: the tap may leave the tree (a mode button changes scene),
    # and get_viewport() is null afterwards.
    var viewport := get_viewport()
    if handle_input_event(event) and viewport != null:
        viewport.set_input_as_handled()

## Returns true when the event belongs to this control (it must then be consumed).
func handle_input_event(event: InputEvent) -> bool:
    if not _is_active():
        _reset()
        return false
    var mouse := event as InputEventMouse
    if mouse != null:
        return _handle_emulated_mouse(mouse)
    if event is InputEventScreenTouch:
        var touch := event as InputEventScreenTouch
        if touch.pressed:
            return _touch_down(touch.index, touch.position)
        return _touch_up(touch.index, touch.position, touch.canceled)
    if event is InputEventScreenDrag:
        var drag := event as InputEventScreenDrag
        if not _fingers.has(drag.index):
            return false
        if control is Range:
            _set_range_from(drag.position)
        return true
    return false

func is_held() -> bool:
    return not _fingers.is_empty()

func _is_active() -> bool:
    if control == null or not control.is_visible_in_tree():
        return false
    if control is BaseButton:
        return not (control as BaseButton).disabled
    if control is Slider:
        return (control as Slider).editable
    return true

## The touch itself is handled by _touch_*; its emulated mouse twin is dropped here.
func _handle_emulated_mouse(mouse: InputEventMouse) -> bool:
    if mouse.device != InputEvent.DEVICE_ID_EMULATION:
        return false
    var button := mouse as InputEventMouseButton
    if button != null and button.pressed and _hit(button.position):
        _swallow_emulated = true
        return true
    if not _swallow_emulated:
        return false
    if button != null and not button.pressed and button.button_mask == 0:
        _swallow_emulated = false
    return true

func _touch_down(index: int, position: Vector2) -> bool:
    if not _hit(position):
        return false
    _fingers[index] = true
    control.modulate = _base_modulate * HELD_MODULATE
    if control is Range:
        _set_range_from(position)
    return true

func _touch_up(index: int, position: Vector2, canceled: bool) -> bool:
    if not _fingers.has(index):
        return false
    _fingers.erase(index)
    if _fingers.is_empty():
        control.modulate = _base_modulate
    if canceled or not _fingers.is_empty():
        return true
    if control is BaseButton and _hit(position):
        _activate(control as BaseButton)
    return true

func _activate(button: BaseButton) -> void:
    if button.focus_mode != Control.FOCUS_NONE:
        button.grab_focus()
    if button.toggle_mode:
        # Emits `toggled`, as a click would.
        button.button_pressed = not button.button_pressed
    button.pressed.emit()

func _set_range_from(position: Vector2) -> void:
    var range_control := control as Range
    var local := _to_local(position)
    var ratio := clampf(local.x / maxf(control.size.x, 1.0), 0.0, 1.0)
    range_control.value = lerpf(range_control.min_value, range_control.max_value, ratio)

func _hit(position: Vector2) -> bool:
    return Rect2(Vector2.ZERO, control.size).has_point(_to_local(position))

func _to_local(viewport_position: Vector2) -> Vector2:
    return control.get_global_transform_with_canvas().affine_inverse() * viewport_position

func _reset() -> void:
    if not _fingers.is_empty() and control != null:
        control.modulate = _base_modulate
    _fingers.clear()
    _swallow_emulated = false
