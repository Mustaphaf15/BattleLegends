class_name FighterInput
extends RefCounted

## Shared intent contract between input sources and one fighter.
## See docs/architecture/INPUT_CONTRACT.md (S1 contract, issues #5 #6 #7).
##
## Several sources (keyboard, touch joystick, touch buttons, gamepad, AI, tests)
## write independently, each under its own source id. The fighter reads one
## merged Frame per physics tick with consume(). Press/release edges are latched
## until consumed, so a tap shorter than a physics tick is never lost.

const JUMP := &"jump"
const ATTACK := &"attack"
const SPECIAL := &"special"
const GUARD := &"guard"
const ACTIONS: Array[StringName] = [JUMP, ATTACK, SPECIAL, GUARD]

## Snapshot consumed by the fighter once per physics tick.
class Frame:
    ## x: -1 left .. +1 right; y: -1 down .. +1 up (analog, length <= 1).
    var move := Vector2.ZERO
    var pressed := {}
    var held := {}
    var released := {}

    func is_pressed(action: StringName) -> bool:
        return pressed.has(action)

    func is_held(action: StringName) -> bool:
        return held.has(action)

    func is_released(action: StringName) -> bool:
        return released.has(action)

var _axes := {}      # source id -> Vector2
var _holders := {}   # action -> {source id: true}
var _pressed := {}   # action -> true, latched until consume()
var _released := {}  # action -> true, latched until consume()

## Sets the analog axis of one source. Values are clamped to the unit circle.
func set_axis(source: StringName, axis: Vector2) -> void:
    if axis.length_squared() > 1.0:
        axis = axis.normalized()
    if axis == Vector2.ZERO:
        _axes.erase(source)
    else:
        _axes[source] = axis

## Starts holding an action. A press edge is latched when no source held it before.
func press(source: StringName, action: StringName) -> void:
    var holders: Dictionary = _holders.get(action, {})
    if holders.has(source):
        return
    if holders.is_empty():
        _pressed[action] = true
    holders[source] = true
    _holders[action] = holders

## Stops holding an action. A release edge is latched when no source holds it any more.
func release(source: StringName, action: StringName) -> void:
    var holders: Dictionary = _holders.get(action, {})
    if not holders.has(source):
        return
    holders.erase(source)
    if holders.is_empty():
        _holders.erase(action)
        _released[action] = true

## One-shot press and release (AI, tests, legacy callers).
func tap(source: StringName, action: StringName) -> void:
    press(source, action)
    release(source, action)

## Releases everything a source holds (finger lifted, device disconnected).
func release_source(source: StringName) -> void:
    _axes.erase(source)
    for action in _holders.keys():
        release(source, action)

## Releases every source: pause, focus loss, round reset. Pending edges are dropped.
func release_all() -> void:
    _axes.clear()
    _holders.clear()
    _pressed.clear()
    _released.clear()

func is_held(action: StringName) -> bool:
    return _holders.has(action)

## Merged axis: per component, the source with the largest magnitude wins.
func get_axis() -> Vector2:
    var merged := Vector2.ZERO
    for axis in _axes.values():
        if absf(axis.x) > absf(merged.x):
            merged.x = axis.x
        if absf(axis.y) > absf(merged.y):
            merged.y = axis.y
    return merged.limit_length(1.0)

## Returns the merged state for this tick and clears the latched edges.
func consume() -> Frame:
    var frame := Frame.new()
    frame.move = get_axis()
    frame.pressed = _pressed.duplicate()
    frame.released = _released.duplicate()
    for action in _holders.keys():
        frame.held[action] = true
    _pressed.clear()
    _released.clear()
    return frame
