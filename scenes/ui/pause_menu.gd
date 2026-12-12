extends Control

## Pause overlay (issue #6): pauses the tree, offers resume and the touch settings
## (left-handed mode, size, opacity). Runs while the tree is paused.
## The arena listens to `opened`/`closed` to release every input (no stuck command).

signal opened
signal closed
signal config_changed

var config: TouchControlsConfig
var _syncing := false

@onready var resume_button: Button = %Resume
@onready var left_handed_toggle: CheckButton = %LeftHanded
@onready var size_slider: HSlider = %Size
@onready var opacity_slider: HSlider = %Opacity

func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    hide()
    resume_button.pressed.connect(close)
    left_handed_toggle.toggled.connect(_on_setting_changed.unbind(1))
    size_slider.value_changed.connect(_on_setting_changed.unbind(1))
    opacity_slider.value_changed.connect(_on_setting_changed.unbind(1))
    # Any finger can use the menu, even while another one is still on the screen.
    for control in [resume_button, left_handed_toggle, size_slider, opacity_slider]:
        TouchUiBridge.attach(control)

func is_open() -> bool:
    return visible

func open() -> void:
    if visible:
        return
    _sync_from_config()
    show()
    get_tree().paused = true
    resume_button.grab_focus()
    opened.emit()

func close() -> void:
    if not visible:
        return
    hide()
    get_tree().paused = false
    closed.emit()

func toggle() -> void:
    if visible:
        close()
    else:
        open()

func _unhandled_input(event: InputEvent) -> void:
    var key := event as InputEventKey
    if key != null and key.pressed and not key.echo and (key.keycode == KEY_ESCAPE or key.keycode == KEY_P):
        get_viewport().set_input_as_handled()
        toggle()

func _sync_from_config() -> void:
    if config == null:
        return
    _syncing = true
    left_handed_toggle.button_pressed = config.left_handed
    size_slider.value = config.control_scale
    opacity_slider.value = config.opacity
    _syncing = false

func _on_setting_changed() -> void:
    if _syncing or config == null:
        return
    config.left_handed = left_handed_toggle.button_pressed
    config.control_scale = size_slider.value
    config.opacity = opacity_slider.value
    config_changed.emit()
