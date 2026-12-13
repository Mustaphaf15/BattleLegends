extends Control

## Pause overlay (issue #6): pauses the tree, offers resume and the settings. Runs while
## the tree is paused. The arena listens to `opened`/`closed` to release every input.
## - Commandes (#6): left-handed mode, size, opacity -> `config` (TouchControlsConfig).
## - Affichage et confort (S3, #11): « effets réduits », secousses de l'écran -> `settings`
##   (GameSettings, which owns `config`). Every change emits `config_changed`; the arena
##   applies it live and saves once, when the menu closes.
## Every control is at least one touch target high (48 dp, see apply_touch_target()) and
## answers any finger through TouchUiBridge.

signal opened
signal closed
signal config_changed
## « MODES » (#14) : retour à l'écran de sélection des modes (l'arène s'en charge).
signal modes_requested

var config: TouchControlsConfig
var settings: GameSettings:
    set(value):
        settings = value
        if settings != null:
            config = settings.touch
var _syncing := false
## Row height bounds (UI units): the menu must still fit 720 units high.
const MIN_ROW := 56.0
const MAX_ROW := 104.0

@onready var resume_button: Button = %Resume
@onready var modes_button: Button = %Modes
@onready var left_handed_toggle: CheckButton = %LeftHanded
@onready var size_slider: HSlider = %Size
@onready var opacity_slider: HSlider = %Opacity
@onready var reduced_effects_toggle: CheckButton = %ReducedEffects
@onready var screen_shake_toggle: CheckButton = %ScreenShake

func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    hide()
    resume_button.pressed.connect(close)
    modes_button.pressed.connect(_on_modes_pressed)
    left_handed_toggle.toggled.connect(_on_setting_changed.unbind(1))
    size_slider.value_changed.connect(_on_setting_changed.unbind(1))
    opacity_slider.value_changed.connect(_on_setting_changed.unbind(1))
    reduced_effects_toggle.toggled.connect(_on_setting_changed.unbind(1))
    screen_shake_toggle.toggled.connect(_on_setting_changed.unbind(1))
    # Any finger can use the menu, even while another one is still on the screen.
    for control in interactive_controls():
        TouchUiBridge.attach(control)

## Every control a finger can use (tests check their size against 48 dp).
func interactive_controls() -> Array[Control]:
    return [resume_button, modes_button, left_handed_toggle, size_slider, opacity_slider, reduced_effects_toggle, screen_shake_toggle]

## Sets the height of every interactive row to one touch target (48 dp converted to UI
## units by TouchControls.min_touch_size()), within [MIN_ROW, MAX_ROW].
func apply_touch_target(units: float) -> void:
    var row := clampf(units, MIN_ROW, MAX_ROW)
    for control in interactive_controls():
        control.custom_minimum_size.y = row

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

func _on_modes_pressed() -> void:
    close()
    modes_requested.emit()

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
    if settings != null:
        reduced_effects_toggle.button_pressed = settings.reduced_effects
        screen_shake_toggle.button_pressed = settings.screen_shake
    _syncing = false

func _on_setting_changed() -> void:
    if _syncing or config == null:
        return
    config.left_handed = left_handed_toggle.button_pressed
    config.control_scale = size_slider.value
    config.opacity = opacity_slider.value
    if settings != null:
        settings.reduced_effects = reduced_effects_toggle.button_pressed
        settings.screen_shake = screen_shake_toggle.button_pressed
    config_changed.emit()
