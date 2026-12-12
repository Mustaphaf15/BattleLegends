class_name TouchControlsConfig
extends Resource

## Player-facing settings of the touch controls (issue #6). PROPOSITION defaults,
## all adjustable from the pause menu and persisted in user://touch_controls.cfg.

const SAVE_PATH := "user://touch_controls.cfg"

## Mirror the layout: joystick on the right, buttons on the left.
@export var left_handed := false
## Global size multiplier of the joystick and buttons.
@export_range(0.75, 1.5, 0.05) var control_scale := 1.0
## Opacity of the controls at rest; touched controls are drawn brighter.
@export_range(0.25, 1.0, 0.05) var opacity := 0.6
## Radial dead zone of the joystick (COMBAT_SPEC §2: 0.20), output rescaled past it.
@export_range(0.0, 0.6, 0.01) var dead_zone := 0.2
## Shows the controls on desktop too (debug, screenshots, tests).
@export var force_visible := false

func save_to_disk(path := SAVE_PATH) -> int:
    var file := ConfigFile.new()
    file.set_value("touch", "left_handed", left_handed)
    file.set_value("touch", "control_scale", control_scale)
    file.set_value("touch", "opacity", opacity)
    file.set_value("touch", "dead_zone", dead_zone)
    return file.save(path)

func load_from_disk(path := SAVE_PATH) -> void:
    var file := ConfigFile.new()
    if file.load(path) != OK:
        return
    left_handed = bool(file.get_value("touch", "left_handed", left_handed))
    control_scale = clampf(float(file.get_value("touch", "control_scale", control_scale)), 0.75, 1.5)
    opacity = clampf(float(file.get_value("touch", "opacity", opacity)), 0.25, 1.0)
    dead_zone = clampf(float(file.get_value("touch", "dead_zone", dead_zone)), 0.0, 0.6)
