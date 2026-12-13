extends SceneTree
## Issue #14 — écran de sélection (scenes/ui/mode_select.tscn) et persistance du choix.
## 1. Scène principale du projet ; un bouton par mode (4) et trois niveaux d'IA, Normal
##    par défaut ; chaque bouton ≥ 48 dp et relié à TouchUiBridge (n'importe quel doigt).
## 2. Choisir un niveau puis un mode : choix enregistré dans GameSettings (section
##    « match ») et transmis à l'arène (ModeCatalog) ; relu au lancement suivant.
## 3. L'arène chargée applique le mode et le niveau ; REJOUER garde le mode ; le menu pause
##    propose MODES (cible tactile).

const TestHelpers = preload("res://tools/lib/test_helpers.gd")
const ModeCatalogScript = preload("res://scripts/modes/mode_catalog.gd")
const SETTINGS_PATH := "user://test_mode_select_settings.cfg"
const TOUCH_PATH := "user://test_mode_select_touch.cfg"

var t: TestHelpers

func _initialize() -> void:
    call_deferred("run_tests")

func _remove(path: String) -> void:
    if FileAccess.file_exists(path):
        DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _screen() -> Control:
    var screen: Control = load(ModeCatalogScript.MODE_SELECT_SCENE).instantiate()
    screen.settings_path = SETTINGS_PATH
    screen.touch_settings_path = TOUCH_PATH
    screen.auto_launch = false
    root.add_child(screen)
    await process_frame
    await process_frame
    return screen

func run_tests() -> void:
    t = TestHelpers.new(self, "Mode select")
    _remove(SETTINGS_PATH)
    _remove(TOUCH_PATH)
    t.check(ProjectSettings.get_setting("application/run/main_scene") == ModeCatalogScript.MODE_SELECT_SCENE, "The selection screen is the main scene")
    var defaults := GameSettings.new()
    t.check(defaults.mode_id == &"survival" and defaults.ai_level == &"normal", "GameSettings defaults: Survival, Normal")
    await _test_screen()
    await _test_arena_takes_choice()
    _remove(SETTINGS_PATH)
    _remove(TOUCH_PATH)
    t.finish()

func _test_screen() -> void:
    var screen := await _screen()
    t.check(screen.mode_buttons.size() == 4 and screen.level_buttons.size() == 3, "4 mode buttons, 3 AI levels")
    for id in ModeCatalogScript.MODE_IDS:
        t.check(ModeCatalogScript.load_rules(id) != null and ModeCatalogScript.load_rules(id).id == id, "Preset data/modes/%s.tres" % id)
    t.check(screen.selected_level == &"normal", "Normal is selected by default")
    var view := screen.get_viewport_rect()
    var target: float = maxf(48.0, minf(screen.touch_target_units(), screen.MAX_TARGET))
    for control in screen.interactive_controls():
        var rect: Rect2 = control.get_global_rect()
        t.check(rect.size.y >= target - 0.01 and rect.size.x >= 48.0, "%s is at least one touch target (%s)" % [control.name, rect.size])
        t.check(view.encloses(rect), "%s is on screen (%s)" % [control.name, rect])
        var bridged := false
        for child in control.get_children(true):
            bridged = bridged or child is TouchUiBridge
        t.check(bridged, "%s answers any finger (TouchUiBridge)" % control.name)
    # A larger 48 dp (dense screen) grows the buttons.
    screen.apply_touch_target(110.0)
    await process_frame
    t.check(screen.mode_buttons[&"smash"].custom_minimum_size.y >= 110.0 and screen.level_buttons[&"hard"].custom_minimum_size.y >= 110.0, "Buttons follow a larger touch target")
    screen.apply_touch_target(screen.touch_target_units())
    # Touch through the bridge: Difficile, then Smash.
    var chosen := []
    screen.mode_chosen.connect(func(mode, level): chosen.append([mode, level]))
    _tap(screen.level_buttons[&"hard"])
    t.check(screen.selected_level == &"hard", "Tapping DIFFICILE selects it")
    _tap(screen.mode_buttons[&"smash"])
    t.check(chosen == [[&"smash", &"hard"]], "Tapping SMASH starts Smash with the selected level (%s)" % [chosen])
    t.check(ModeCatalogScript.pending_mode == &"smash" and ModeCatalogScript.pending_ai_level == &"hard", "The choice is handed to the arena")
    var file := ConfigFile.new()
    t.check(file.load(SETTINGS_PATH) == OK and file.get_value("match", "mode", "") == "smash" and file.get_value("match", "ai_level", "") == "hard", "The choice is saved (settings.cfg, section match)")
    t.check(file.get_value("display", "reduced_effects", null) != null, "Display settings are still saved alongside")
    t.free_node(screen)
    # Next launch: the saved choice is preselected.
    var again := await _screen()
    t.check(again.selected_level == &"hard" and again.settings.mode_id == &"smash", "Saved choice read back at the next launch")
    t.check(again.mode_buttons[&"smash"].has_focus(), "The last mode has the focus")
    t.free_node(again)

## Finger 1 taps the control (press + release inside), as a second finger would.
func _tap(control: Control) -> void:
    var bridge: TouchUiBridge = null
    for child in control.get_children(true):
        if child is TouchUiBridge:
            bridge = child
    var center := control.get_global_rect().get_center()
    for pressed in [true, false]:
        var touch := InputEventScreenTouch.new()
        touch.index = 1
        touch.position = center
        touch.pressed = pressed
        bridge.handle_input_event(touch)

func _test_arena_takes_choice() -> void:
    # pending = smash / hard (set by the tap above).
    var arena: Node3D = load("res://scenes/arena_3d.tscn").instantiate()
    arena.persist_touch_config = false
    arena.pause_on_focus_loss = false
    arena.get_node("Bot").ai_enabled = false
    root.add_child(arena)
    await t.ticks(2)
    t.check(arena.match_rules != null and arena.match_rules.id == &"smash", "The arena plays the chosen mode")
    t.check(arena.get_node("Bot").ai_profile.resource_path == "res://data/ai/hard.tres", "The arena uses the chosen AI level")
    t.check(ModeCatalogScript.pending_mode == &"", "The request is consumed once")
    arena.restart_match()
    t.check(arena.match_rules.id == &"smash", "REJOUER keeps the same mode")
    t.check(arena.get_node("Interface/Title").text.contains("SMASH"), "The title shows the mode")
    var menu = arena.get_node("Interface/PauseMenu")
    t.check(menu.modes_button in menu.interactive_controls() and menu.modes_button.text == "MODES", "Pause menu offers MODES")
    var asked := [0]
    menu.modes_requested.connect(func() -> void: asked[0] += 1)
    menu.modes_requested.disconnect(arena.go_to_mode_select)
    menu.open()
    menu.modes_button.pressed.emit()
    t.check(asked[0] == 1 and not menu.is_open() and not paused, "MODES closes the pause and asks for the selection screen")
    t.free_node(arena)
    # Without request the arena keeps its scene settings (tests, direct launch).
    var plain: Node3D = load("res://scenes/arena_3d.tscn").instantiate()
    plain.persist_touch_config = false
    plain.get_node("Bot").ai_enabled = false
    root.add_child(plain)
    await t.ticks(1)
    t.check(plain.match_rules.id == &"survival" and plain.get_node("Bot").ai_profile.resource_path == "res://data/ai/normal.tres", "No request: Survival, Normal (scene defaults)")
    t.free_node(plain)
