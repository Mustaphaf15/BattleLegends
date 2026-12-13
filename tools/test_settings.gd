extends SceneTree

## S3, issue #11: player settings (GameSettings) and « effets réduits ».
## - persistence: write then read back user://settings.cfg (+ touch_controls.cfg), defaults
##   when the files are missing, values survive a new instance;
## - reduced effects applied live on the running arena: fighter outline removed, rim light
##   off, fewer transparent layers, fewer décor particles, fewer estimated draw calls
##   (tools/measure_arena_render.gd, estimate()); then restored when switched back off;
## - pause menu: the new toggles work with any finger (TouchUiBridge) and every row is at
##   least one 48 dp touch target on the target formats, the panel stays on screen;
## - touch layout when the control scale varies over the whole slider range (0.75 -> 1.5):
##   controls on screen, >= 48 dp, no overlap between them nor with the HUD; the opacity
##   never moves a control;
## - HUD polish: health bars show the fighter's name and colour.

const GameSettingsScript = preload("res://scripts/settings/game_settings.gd")
const Measure = preload("res://tools/measure_arena_render.gd")

const SETTINGS_PATH := "user://test_settings_tmp.cfg"
const TOUCH_PATH := "user://test_touch_tmp.cfg"
## name, window pixels, densityDpi (same formats as tools/test_touch_layout.gd).
const FORMATS := [
    ["20:9 2400x1080", Vector2(2400, 1080), 440],
    ["16:9 1920x1080", Vector2(1920, 1080), 420],
    ["18:9 low-end 1440x720", Vector2(1440, 720), 320],
]

var failures := 0
var checks := 0
var arena: Node3D

func check(condition: bool, description: String) -> void:
    checks += 1
    if not condition:
        failures += 1
        push_error(description)

func _initialize() -> void:
    call_deferred("run_tests")

func run_tests() -> void:
    _test_persistence()
    arena = load("res://scenes/arena_3d.tscn").instantiate()
    arena.persist_touch_config = false
    arena.pause_on_focus_loss = false
    arena.get_node("Bot").ai_enabled = false
    root.add_child(arena)
    await _frames(30)
    await _test_health_bars()
    await _test_reduced_effects_live()
    await _test_pause_menu_toggles()
    await _test_scale_range()
    print("Settings: %d checks" % checks)
    print("Settings tests: ", "PASS" if failures == 0 else "FAIL", " (", failures, " failures)")
    arena.free()
    quit(0 if failures == 0 else 1)

func _frames(count: int) -> void:
    for frame in count:
        await process_frame

func _remove(path: String) -> void:
    if FileAccess.file_exists(path):
        DirAccess.remove_absolute(path)

func _test_persistence() -> void:
    _remove(SETTINGS_PATH)
    _remove(TOUCH_PATH)
    var fresh = GameSettingsScript.new()
    fresh.load_from_disk(SETTINGS_PATH, TOUCH_PATH)
    check(not fresh.reduced_effects and fresh.screen_shake, "Defaults without file: reduced_effects false, screen_shake true")
    check(is_equal_approx(fresh.touch.control_scale, 1.0) and is_equal_approx(fresh.touch.opacity, 0.6), "Defaults without file: touch scale 1.0, opacity 0.6")
    var written = GameSettingsScript.new()
    written.reduced_effects = true
    written.screen_shake = false
    written.touch.left_handed = true
    written.touch.control_scale = 1.35
    written.touch.opacity = 0.4
    check(written.save_to_disk(SETTINGS_PATH, TOUCH_PATH) == OK, "Settings must be written")
    check(FileAccess.file_exists(SETTINGS_PATH) and FileAccess.file_exists(TOUCH_PATH), "Both files must exist after saving")
    var file := ConfigFile.new()
    check(file.load(SETTINGS_PATH) == OK and file.get_value("display", "reduced_effects", false) == true, "settings.cfg must hold display/reduced_effects")
    var read = GameSettingsScript.new()
    var emitted := [0]
    read.settings_changed.connect(func() -> void: emitted[0] += 1)
    read.load_from_disk(SETTINGS_PATH, TOUCH_PATH)
    check(read.reduced_effects and not read.screen_shake, "reduced_effects/screen_shake must be read back")
    check(read.touch.left_handed and is_equal_approx(read.touch.control_scale, 1.35) and is_equal_approx(read.touch.opacity, 0.4), "Touch settings must be read back")
    check(emitted[0] == 1, "Loading must emit settings_changed once (%d)" % emitted[0])
    _remove(SETTINGS_PATH)
    _remove(TOUCH_PATH)

func _test_health_bars() -> void:
    var interface := arena.get_node("Interface")
    var player_name := interface.get_node("PlayerHealth/Name") as Label
    var bot_name := interface.get_node("BotHealth/Name") as Label
    await process_frame
    check(player_name.text == "FROST  100 %" and bot_name.text == "CINDER WARDEN  100 %", "Health bars must show name and percentage (%s / %s)" % [player_name.text, bot_name.text])
    var frost = arena.get_node("Frost")
    var saved: int = frost.health
    frost.health = 78
    await process_frame
    check(player_name.text == "FROST  78 %", "The percentage must follow the health (%s)" % player_name.text)
    frost.health = saved
    await process_frame
    var fill := (interface.get_node("PlayerHealth") as ProgressBar).get_theme_stylebox(&"fill") as StyleBoxFlat
    check(fill != null and fill.bg_color == Color("#a2f2ff"), "Frost's bar must use Frost's colour")
    var bot_fill := (interface.get_node("BotHealth") as ProgressBar).get_theme_stylebox(&"fill") as StyleBoxFlat
    check(bot_fill != null and bot_fill.bg_color == Color("#ff9e46"), "Cinder Warden's bar must use Cinder Warden's colour")

func _outlined_parts(island) -> int:
    var count := 0
    for path in ["Frost", "Bot"]:
        for part in arena.get_node(path).find_children("*", "MeshInstance3D", true, false):
            if part.material_overlay != null and part.material_overlay == island._outline_material:
                count += 1
    return count

func _particle_amount() -> int:
    var total := 0
    for particles in arena.find_children("*", "CPUParticles3D", true, false):
        total += particles.amount
    return total

func _test_reduced_effects_live() -> void:
    var island = arena.get_node("SkyIsland")
    var rim := island.get_node("RimLight") as DirectionalLight3D
    var full: Dictionary = Measure.estimate(arena)
    var full_particles := _particle_amount()
    var full_outlined := _outlined_parts(island)
    check(full_outlined > 10 and rim.visible, "Setup: full effects have the outline (%d parts) and the rim light" % full_outlined)
    arena.settings.reduced_effects = true
    arena.settings.notify_changed()
    await _frames(2)
    var reduced: Dictionary = Measure.estimate(arena)
    check(island.reduced_effects, "SkyIsland must receive reduced_effects")
    check(_outlined_parts(island) == 0, "Reduced effects: the fighter outline must be removed")
    check(not rim.visible, "Reduced effects: the rim light must be off")
    check(reduced.visible_lights == full.visible_lights - 1, "Reduced effects: one visible light less (%d -> %d)" % [full.visible_lights, reduced.visible_lights])
    check(reduced.transparent_draws < full.transparent_draws, "Reduced effects: fewer transparent layers (%d -> %d)" % [full.transparent_draws, reduced.transparent_draws])
    # Each hidden transparent layer is one call less, and each outlined visible part one more.
    var expected_saving: int = full.transparent_draws - reduced.transparent_draws + 10
    check(reduced.draws <= full.draws - expected_saving, "Reduced effects: fewer estimated draw calls (%d -> %d, %d outlined parts)" % [full.draws, reduced.draws, full_outlined])
    check(_particle_amount() < full_particles, "Reduced effects: fewer décor particles (%d -> %d)" % [full_particles, _particle_amount()])
    print("Estimated draw calls: full %d (transparent %d, particles %d, lights %d) -> reduced %d (transparent %d, particles %d, lights %d)" % [
        full.draws, full.transparent_draws, full_particles, full.visible_lights,
        reduced.draws, reduced.transparent_draws, _particle_amount(), reduced.visible_lights])
    # The sky, the readability veil and the canopy stay: the arena keeps its identity.
    for layer in ["Sky", "ReadabilityVeil", "HorizonMist", "CanopyFrame"]:
        check(island.view_layers.get_node(layer).visible, "Reduced effects must keep the layer " + layer)
    arena.settings.reduced_effects = false
    arena.settings.notify_changed()
    await _frames(2)
    var restored: Dictionary = Measure.estimate(arena)
    check(_outlined_parts(island) == full_outlined and rim.visible, "Back to full effects: outline and rim light restored")
    check(restored.draws == full.draws and restored.transparent_draws == full.transparent_draws, "Back to full effects: same draw estimate (%d vs %d)" % [restored.draws, full.draws])
    check(_particle_amount() == full_particles, "Back to full effects: same particle amount")

func _tap(control: Control, finger: int) -> void:
    var bridge := TouchUiBridge.attach(control)
    var at := control.get_global_rect().get_center()
    var down := InputEventScreenTouch.new()
    down.index = finger
    down.position = at
    down.pressed = true
    bridge.handle_input_event(down)
    var up := InputEventScreenTouch.new()
    up.index = finger
    up.position = at
    bridge.handle_input_event(up)

func _test_pause_menu_toggles() -> void:
    var menu = arena.get_node("Interface/PauseMenu")
    var island = arena.get_node("SkyIsland")
    menu.open()
    await _frames(2)
    var reduced_toggle: CheckButton = menu.get_node("%ReducedEffects")
    var shake_toggle: CheckButton = menu.get_node("%ScreenShake")
    check(not reduced_toggle.button_pressed and shake_toggle.button_pressed, "Menu must show the current settings")
    _tap(reduced_toggle, 1)
    _tap(shake_toggle, 2)
    await _frames(1)
    check(arena.settings.reduced_effects and island.reduced_effects, "Tapping « Effets réduits » must apply them live")
    check(not arena.settings.screen_shake, "Tapping « Secousses de l'écran » must turn the shake off")
    _tap(reduced_toggle, 1)
    _tap(shake_toggle, 1)
    await _frames(1)
    check(not arena.settings.reduced_effects and not island.reduced_effects and arena.settings.screen_shake, "Tapping again must restore both settings")
    menu.close()

func _test_scale_range() -> void:
    var controls = arena.get_node("Interface/TouchControls")
    var menu = arena.get_node("Interface/PauseMenu")
    controls.show()
    var config: TouchControlsConfig = controls.config
    var interface := arena.get_node("Interface")
    for format in FORMATS:
        root.size = Vector2i(format[1])
        await _frames(2)
        var view: Vector2 = root.get_visible_rect().size
        var screen := Rect2(Vector2.ZERO, view)
        var hud: Array[Rect2] = [(interface.get_node("PlayerHealth") as Control).get_global_rect(), (interface.get_node("BotHealth") as Control).get_global_rect()]
        controls.simulated_display = {"window_size": format[1], "dpi": format[2], "safe_area": Rect2(Vector2.ZERO, format[1])}
        for left_handed in [false, true]:
            config.left_handed = left_handed
            var scale := 0.75
            while scale <= 1.501:
                config.control_scale = scale
                arena._update_decor_avoidance()
                var label := "%s, %s, scale %.2f" % [format[0], "left" if left_handed else "right", scale]
                var min_units: float = controls.min_touch_size()
                var rects: Array[Rect2] = controls.control_rects()
                for i in rects.size():
                    check(screen.encloses(rects[i]), "%s: control %d off-screen %s" % [label, i, rects[i]])
                    check(rects[i].size.x >= min_units - 0.01, "%s: control %d below 48 dp" % [label, i])
                    # Discs (all but the last, the pause square) never overlap each other.
                    for j in range(i + 1, rects.size() - 1):
                        var gap: float = rects[i].get_center().distance_to(rects[j].get_center())
                        check(gap >= (rects[i].size.x + rects[j].size.x) * 0.5, "%s: controls %d and %d overlap" % [label, i, j])
                    for bar in hud:
                        check(not rects[i].intersects(bar), "%s: control %d overlaps a health bar" % [label, i])
                scale += 0.05
        # Opacity is drawing only: it never moves a control.
        config.left_handed = false
        config.control_scale = 1.0
        arena._update_decor_avoidance()
        var reference: Array[Rect2] = controls.control_rects()
        for opacity in [0.25, 1.0]:
            config.opacity = opacity
            controls.apply_config()
            check(controls.control_rects() == reference, "%s: opacity %.2f must not move the controls" % [format[0], opacity])
        config.opacity = 0.6
        # Pause menu rows: one touch target each, panel on screen.
        menu.open()
        await _frames(2)
        var target: float = minf(controls.min_touch_size(), menu.MAX_ROW)
        for control in menu.interactive_controls():
            check(control.size.y >= target - 0.01, "%s: pause menu control %s below the touch target (%.1f < %.1f)" % [format[0], control.name, control.size.y, target])
        var panel := (menu.get_node("Panel") as Control).get_global_rect()
        check(screen.encloses(panel), "%s: pause menu panel off-screen %s" % [format[0], panel])
        menu.close()
    controls.simulated_display = {}
    config.control_scale = 1.0
    config.left_handed = false
    controls.apply_config()
