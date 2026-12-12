extends Node

## Keyboard source for the S1 input contract (docs/architecture/INPUT_CONTRACT.md).
## Desktop/debug only. The axis is written under the source id "keyboard"; each action
## key gets its own source id ("keyboard_<keycode>") so that Space and A, which both
## map to JUMP, never release each other.
## Mapping (AZERTY-friendly, unchanged from the prototype): Q/D or arrows move,
## S or Down = down, Space or A = jump, X = attack, Y = special, B = guard (held).

const FighterInput = preload("res://scripts/input/fighter_input.gd")
const SOURCE := &"keyboard"
const ACTION_KEYS := {
    KEY_SPACE: FighterInput.JUMP,
    KEY_A: FighterInput.JUMP,
    KEY_X: FighterInput.ATTACK,
    KEY_Y: FighterInput.SPECIAL,
    KEY_B: FighterInput.GUARD,
}

var target: FighterInput

func _physics_process(_delta: float) -> void:
    if target == null:
        return
    var x := float(int(Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D)) - int(Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_Q)))
    var y := float(int(Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_Z)) - int(Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S)))
    target.set_axis(SOURCE, Vector2(x, y))

func _unhandled_key_input(event: InputEvent) -> void:
    if target == null or not event is InputEventKey or event.echo:
        return
    var action = ACTION_KEYS.get(event.keycode)
    if action == null:
        return
    var key_source := key_source_id(event.keycode)
    if event.pressed:
        target.press(key_source, action)
    else:
        target.release(key_source, action)

static func key_source_id(keycode: int) -> StringName:
    return StringName("%s_%d" % [SOURCE, keycode])

func _notification(what: int) -> void:
    if target != null and (what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED):
        target.release_source(SOURCE)
        for keycode in ACTION_KEYS:
            target.release_source(key_source_id(keycode))
