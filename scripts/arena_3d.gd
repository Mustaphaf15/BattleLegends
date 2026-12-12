extends Node3D

const FighterInput = preload("res://scripts/input/fighter_input.gd")
const KeyboardInputSource = preload("res://scripts/input/keyboard_input_source.gd")

## Loads/saves the player's touch settings (user://touch_controls.cfg). Tests disable it.
## Settings apply live; the file is written once when the pause menu closes (or when the
## app is suspended/closed with unsaved changes), never on every slider step.
@export var persist_touch_config := true
## Orchestrator decision (S1): losing focus (home button, notification shade) opens the pause menu.
@export var pause_on_focus_loss := true

## Arena coordinates baseline rounds; formal modes arrive in task08.
@onready var player = $Frost
@onready var bot = $Bot
var match_finished := false
var touch_config := TouchControlsConfig.new()
var _touch_config_dirty := false
@onready var touch_controls = $Interface/TouchControls
@onready var pause_menu = $Interface/PauseMenu

func _ready() -> void:
    player.opponent = bot
    bot.opponent = player
    player.defeated.connect(_on_defeated)
    bot.defeated.connect(_on_defeated)
    $Interface/ReferenceButton.pressed.connect(_open_reference)
    var keyboard := KeyboardInputSource.new()
    keyboard.name = "KeyboardInput"
    keyboard.target = player.input
    add_child(keyboard)
    # Multitouch controls (#6): an input source writing only through player.input.
    if persist_touch_config:
        touch_config.load_from_disk()
    touch_controls.config = touch_config
    touch_controls.target = player.input
    touch_controls.visible = touch_controls.should_show(touch_config)
    touch_controls.pause_requested.connect(pause_menu.open)
    pause_menu.config = touch_config
    pause_menu.opened.connect(release_inputs)
    pause_menu.closed.connect(release_inputs)
    pause_menu.closed.connect(save_touch_config)
    pause_menu.config_changed.connect(_on_touch_config_changed)
    # Keyboard instructions only make sense without the touch controls.
    $Interface/Hint.visible = not touch_controls.visible
    _update_decor_avoidance()
    get_viewport().size_changed.connect(_update_decor_avoidance)
    $Interface/Replay.pressed.connect(restart_match)
    # HUD buttons answer any finger, even while another finger holds the joystick.
    TouchUiBridge.attach($Interface/Replay)
    TouchUiBridge.attach($Interface/ReferenceButton)

func _process(_delta: float) -> void:
    $Interface/PlayerHealth.value = player.health
    $Interface/BotHealth.value = bot.health

func _on_defeated(fighter) -> void:
    if match_finished:
        return
    match_finished = true
    player.match_active = false
    bot.match_active = false
    player.attack_pending = false
    bot.attack_pending = false
    $Interface/MatchMessage.text = "VICTOIRE !" if fighter == bot else "DÉFAITE !"
    $Interface/Replay.show()

func restart_match() -> void:
    match_finished = false
    touch_controls.reset_touches()
    player.reset_fighter()
    bot.reset_fighter()
    $Interface/MatchMessage.text = "FROST VS CINDER WARDEN"
    $Interface/Replay.hide()

func _notification(what: int) -> void:
    if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
        release_inputs()
        if pause_on_focus_loss and is_instance_valid(pause_menu) and is_inside_tree():
            pause_menu.open()
    # The app may be killed while suspended: keep pending settings.
    if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
        save_touch_config()

## Pause, resume, focus loss: nothing may stay held (joystick, B, pending edges).
func release_inputs() -> void:
    if is_instance_valid(touch_controls):
        touch_controls.reset_touches()
    if is_instance_valid(player):
        player.move_input = 0.0
        player.input.release_all()

func _on_touch_config_changed() -> void:
    touch_controls.apply_config()
    release_inputs()
    _touch_config_dirty = true

## Writes the touch settings if they changed since the last save. Returns true if written.
func save_touch_config() -> bool:
    if not _touch_config_dirty or not persist_touch_config:
        return false
    _touch_config_dirty = false
    return touch_config.save_to_disk() == OK

## Screen rects of the spring mushrooms, so the touch controls do not hide them.
## Their position belongs to the physics/level work (#5): it is read, never changed.
func decor_screen_rects() -> Array[Rect2]:
    var rects: Array[Rect2] = []
    var camera := get_viewport().get_camera_3d()
    if camera == null or not has_node("Forest"):
        return rects
    for decor in $Forest.get_children():
        if not String(decor.name).begins_with("Mushroom"):
            continue
        var bounds := Rect2()
        var first := true
        for mesh in decor.find_children("*", "MeshInstance3D", true, false):
            var box: AABB = mesh.global_transform * mesh.get_aabb()
            for corner in 8:
                var point := camera.unproject_position(box.get_endpoint(corner))
                bounds = Rect2(point, Vector2.ZERO) if first else bounds.expand(point)
                first = false
        if not first:
            rects.append(bounds)
    return rects

## Screen rects of the gameplay elements the touch controls must not hide: the side and
## upper platforms (read only, they belong to #5). The layout is checked against them by
## tools/test_touch_layout.gd.
func platform_screen_rects() -> Array[Rect2]:
    var rects: Array[Rect2] = []
    var camera := get_viewport().get_camera_3d()
    if camera == null:
        return rects
    for platform_name in ["LeftPlatform", "RightPlatform", "UpperPlatform"]:
        if has_node(platform_name):
            var rect := _screen_bounds(camera, get_node(platform_name))
            if rect.has_area():
                rects.append(rect)
    return rects

func _screen_bounds(camera: Camera3D, node: Node) -> Rect2:
    var bounds := Rect2()
    var first := true
    for mesh in node.find_children("*", "MeshInstance3D", true, false):
        var box: AABB = mesh.global_transform * mesh.get_aabb()
        for corner in 8:
            var point := camera.unproject_position(box.get_endpoint(corner))
            bounds = Rect2(point, Vector2.ZERO) if first else bounds.expand(point)
            first = false
    return bounds

func _update_decor_avoidance() -> void:
    var rects := decor_screen_rects()
    rects.append_array(platform_screen_rects())
    touch_controls.set_avoid_rects(rects)

func _open_reference() -> void:
    get_tree().change_scene_to_file("res://scenes/arena.tscn")
