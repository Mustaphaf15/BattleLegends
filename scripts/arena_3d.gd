extends Node3D

const FighterInput = preload("res://scripts/input/fighter_input.gd")
const KeyboardInputSource = preload("res://scripts/input/keyboard_input_source.gd")
const GameSettingsScript = preload("res://scripts/settings/game_settings.gd")
const CombatVfxScript = preload("res://scripts/vfx/combat_vfx.gd")
const SkyIslandScript = preload("res://scripts/arena/sky_island.gd")

## Loads/saves the player's settings (GameSettings: user://settings.cfg and, for the touch
## controls, user://touch_controls.cfg). Tests disable it. Settings apply live; the files
## are written once when the pause menu closes (or when the app is suspended/closed with
## unsaved changes), never on every slider step.
@export var persist_touch_config := true
## Orchestrator decision (S1): losing focus (home button, notification shade) opens the pause menu.
@export var pause_on_focus_loss := true

## Arena coordinates baseline rounds; formal modes arrive in task08.
@onready var player = $Frost
@onready var bot = $Bot
var match_finished := false
## Player settings (S3, #11). `touch_config` is the same object as `settings.touch`.
var settings: GameSettings = GameSettingsScript.new()
var touch_config: TouchControlsConfig = settings.touch
## HUD colour of each fighter (health bar fill, name), by FighterStats.id. PROPOSITION:
## the accent of the fighter's kingdom (BIBLE §2.4: Nivareth for Frost, Vulkhar for Cinder Warden).
@export var fighter_hud_colors := {&"frost": Color("#a2f2ff"), &"cinder_warden": Color("#ff9e46")}
var _forest_particles := {}    # CPUParticles3D -> full amount (reduced effects)
var _touch_config_dirty := false
@onready var touch_controls = $Interface/TouchControls
@onready var pause_menu = $Interface/PauseMenu
## Sauvetage de Luna (#13), mécanique d'arène ; absent = pas de sauvetage.
@onready var luna_rescue: Node = get_node_or_null("LunaRescue")

func _ready() -> void:
    player.opponent = bot
    bot.opponent = player
    player.defeated.connect(_on_defeated)
    bot.defeated.connect(_on_defeated)
    if luna_rescue != null:
        luna_rescue.setup([player, bot])
    var keyboard := KeyboardInputSource.new()
    keyboard.name = "KeyboardInput"
    keyboard.target = player.input
    add_child(keyboard)
    # Multitouch controls (#6): an input source writing only through player.input.
    settings.settings_changed.connect(_apply_settings)
    if persist_touch_config:
        settings.load_from_disk()
    touch_controls.config = touch_config
    touch_controls.target = player.input
    touch_controls.visible = touch_controls.should_show(touch_config)
    touch_controls.pause_requested.connect(pause_menu.open)
    pause_menu.settings = settings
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
    _style_health_bar($Interface/PlayerHealth, player)
    _style_health_bar($Interface/BotHealth, bot)
    _apply_settings()

func _process(_delta: float) -> void:
    _show_health($Interface/PlayerHealth, player)
    _show_health($Interface/BotHealth, bot)

## Bar fill + « NOM  78 % » : the player follows the points lost (phone feedback).
func _show_health(bar: ProgressBar, fighter) -> void:
    if bar.value == fighter.health and bar.has_meta(&"shown"):
        return
    bar.value = fighter.health
    bar.set_meta(&"shown", true)
    var label := bar.get_node_or_null("Name") as Label
    if label != null:
        var percent := roundi(100.0 * fighter.health / maxf(1.0, bar.max_value))
        label.text = "%s  %d %%" % [String(fighter.stats.display_name).to_upper(), percent]

## Health bar = fighter name + fighter colour (S3 #11 polish). The fill colour is the
## kingdom accent; the bar keeps its rect (tools/test_touch_layout.gd checks it).
func _style_health_bar(bar: ProgressBar, fighter) -> void:
    var stats = fighter.stats
    bar.max_value = stats.max_health
    var colour: Color = fighter_hud_colors.get(stats.id, Color("#d0eaff"))
    var fill := StyleBoxFlat.new()
    fill.bg_color = colour
    fill.set_corner_radius_all(4)
    var background := StyleBoxFlat.new()
    background.bg_color = Color(0.035, 0.07, 0.13, 0.85)
    background.border_color = Color(colour, 0.9)
    background.set_border_width_all(2)
    background.set_corner_radius_all(4)
    bar.add_theme_stylebox_override(&"fill", fill)
    bar.add_theme_stylebox_override(&"background", background)
    bar.show_percentage = false
    var label := bar.get_node_or_null("Name") as Label
    if label != null:
        label.text = String(stats.display_name).to_upper()

## Applies the player settings live (called at start and on settings.settings_changed).
func _apply_settings() -> void:
    var reduced := settings.reduced_effects
    var island := get_node_or_null("SkyIsland")
    if island != null and island.has_method("apply_reduced_effects"):
        island.apply_reduced_effects(reduced)
    # Forest dressing particles (fireflies): same ratio as the sky island's motes.
    if has_node("Forest"):
        for particles in $Forest.find_children("*", "CPUParticles3D", true, false):
            if not _forest_particles.has(particles):
                _forest_particles[particles] = particles.amount
            var full: int = _forest_particles[particles]
            var amount := SkyIslandScript.reduced_particle_amount(full) if reduced else full
            if particles.amount != amount:
                particles.amount = amount
    # #12 : VFX de combat. « Effets réduits » est global (CombatVfx statique) : moins de
    # particules, budget de 2 émetteurs, pas de shake. `screen_shake` coupe le shake caméra
    # de chaque combattant (CombatVfx.effects_shake).
    CombatVfxScript.set_reduced_effects(reduced)
    for fighter in [player, bot]:
        var fx: Node = fighter.get_node_or_null("CombatVfx") if is_instance_valid(fighter) else null
        if fx != null:
            fx.effects_shake = settings.screen_shake

func _on_defeated(fighter) -> void:
    if match_finished:
        return
    match_finished = true
    if luna_rescue != null:
        luna_rescue.cancel_all()
    player.match_active = false
    bot.match_active = false
    player.attack_pending = false
    bot.attack_pending = false
    $Interface/MatchMessage.text = "VICTOIRE !" if fighter == bot else "DÉFAITE !"
    $Interface/Replay.show()

func restart_match() -> void:
    match_finished = false
    touch_controls.reset_touches()
    if luna_rescue != null:
        luna_rescue.reset_match()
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
    settings.notify_changed()

## Writes the settings if they changed since the last save. Returns true if written.
func save_touch_config() -> bool:
    if not _touch_config_dirty or not persist_touch_config:
        return false
    _touch_config_dirty = false
    return settings.save_to_disk() == OK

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
    # Same 48 dp touch target for the pause menu rows as for the touch controls.
    pause_menu.apply_touch_target(touch_controls.min_touch_size())

