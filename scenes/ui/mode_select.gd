extends Control
## Écran de sélection (#14), scène principale : un bouton par mode et le niveau de l'IA.
## - Toucher un mode lance le match aussitôt, avec le niveau d'IA sélectionné (Normal par
##   défaut). Le choix est enregistré dans GameSettings (`user://settings.cfg`, section
##   « match ») et repris au lancement suivant ; il passe à l'arène par ModeCatalog.request().
## - Style du menu pause (panneau bleu nuit, liseré glacier, boutons bleus), sans refonte.
## - Chaque bouton fait au moins une cible tactile (48 dp, voir touch_target_units()) et
##   répond à n'importe quel doigt (TouchUiBridge).

const ModeCatalogScript = preload("res://scripts/modes/mode_catalog.gd")

## Un mode a été choisi (avant le chargement de l'arène).
signal mode_chosen(mode_id: StringName, ai_level: StringName)

## Lit et écrit les réglages sur disque (les tests le coupent ou changent les chemins).
@export var persist := true
@export var settings_path := GameSettings.SAVE_PATH
@export var touch_settings_path := TouchControlsConfig.SAVE_PATH
## Charge l'arène après le choix (les tests le coupent).
@export var auto_launch := true
## Cible tactile minimale (dp) et bornes en unités d'interface.
@export var min_touch_dp := 48.0
const MODE_BUTTON_HEIGHT := 104.0
const LEVEL_BUTTON_HEIGHT := 72.0
const MAX_TARGET := 120.0

## Couleurs du menu pause (scenes/ui/pause_menu.tscn).
const PANEL_BG := Color(0.035, 0.07, 0.13, 0.94)
const PANEL_BORDER := Color(0.635, 0.949, 1, 0.7)
const BUTTON_BG := Color(0.157, 0.49, 0.729, 0.85)
const SELECTED_BG := Color(0.2, 0.62, 0.86, 1.0)
const TITLE_COLOR := Color(0.816, 0.918, 1, 1)
const HEADER_COLOR := Color(0.635, 0.949, 1, 1)

var settings: GameSettings
var selected_level: StringName = ModeCatalogScript.DEFAULT_AI_LEVEL
var mode_buttons := {}
var level_buttons := {}

func _ready() -> void:
    if settings == null:
        settings = GameSettings.new()
        if persist:
            settings.load_from_disk(settings_path, touch_settings_path)
    selected_level = settings.ai_level if ModeCatalogScript.is_ai_level(settings.ai_level) else ModeCatalogScript.DEFAULT_AI_LEVEL
    _build()
    select_ai_level(selected_level)
    var last: StringName = settings.mode_id if ModeCatalogScript.is_mode(settings.mode_id) else ModeCatalogScript.DEFAULT_MODE
    (mode_buttons[last] as Button).grab_focus()
    apply_touch_target(touch_target_units())
    get_viewport().size_changed.connect(func() -> void: apply_touch_target(touch_target_units()))

## Every control a finger can use (tests check their size and their TouchUiBridge).
func interactive_controls() -> Array[Control]:
    var list: Array[Control] = []
    for id in ModeCatalogScript.MODE_IDS:
        list.append(mode_buttons[id])
    for id in ModeCatalogScript.AI_LEVELS:
        list.append(level_buttons[id])
    return list

## 48 dp en unités d'interface (même calcul que TouchControls.min_touch_size()).
func touch_target_units() -> float:
    var dpi := float(DisplayServer.screen_get_dpi()) if DisplayServer.get_name() != "headless" else 160.0
    if dpi <= 0.0:
        dpi = 160.0
    var window := Vector2(get_window().size) if is_inside_tree() else Vector2.ZERO
    var view := get_viewport_rect().size if is_inside_tree() else Vector2.ZERO
    if window.x <= 0.0 or view.x <= 0.0:
        return min_touch_dp
    var pixels_per_unit := minf(window.x / view.x, window.y / view.y)
    return clampf(min_touch_dp * dpi / 160.0 / pixels_per_unit, min_touch_dp * 0.5, min_touch_dp * 2.5)

## Hauteur des boutons : au moins une cible tactile, sans dépasser MAX_TARGET.
func apply_touch_target(units: float) -> void:
    var target := minf(units, MAX_TARGET)
    for id in mode_buttons:
        mode_buttons[id].custom_minimum_size.y = maxf(MODE_BUTTON_HEIGHT, target)
    for id in level_buttons:
        level_buttons[id].custom_minimum_size.y = maxf(LEVEL_BUTTON_HEIGHT, target)

func select_ai_level(level: StringName) -> void:
    if not ModeCatalogScript.is_ai_level(level):
        return
    selected_level = level
    for id in level_buttons:
        _style_button(level_buttons[id], id == level)
        level_buttons[id].text = ("◆ %s" if id == level else "%s") % ModeCatalogScript.AI_LEVEL_NAMES[id]

## Lance le mode `mode_id` avec le niveau sélectionné ; enregistre le choix.
func choose_mode(mode_id: StringName) -> void:
    if not ModeCatalogScript.is_mode(mode_id):
        return
    settings.mode_id = mode_id
    settings.ai_level = selected_level
    if persist:
        settings.save_to_disk(settings_path, touch_settings_path)
    ModeCatalogScript.request(mode_id, selected_level)
    mode_chosen.emit(mode_id, selected_level)
    if auto_launch:
        get_tree().change_scene_to_file(ModeCatalogScript.ARENA_SCENE)

# --- Construction --------------------------------------------------------------------

func _build() -> void:
    var background := ColorRect.new()
    background.name = "Background"
    background.color = Color(0.02, 0.035, 0.07, 1.0)
    background.set_anchors_preset(Control.PRESET_FULL_RECT)
    background.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(background)
    var center := CenterContainer.new()
    center.name = "Center"
    center.set_anchors_preset(Control.PRESET_FULL_RECT)
    add_child(center)
    var panel := PanelContainer.new()
    panel.name = "Panel"
    var panel_style := StyleBoxFlat.new()
    panel_style.bg_color = PANEL_BG
    panel_style.border_color = PANEL_BORDER
    panel_style.set_border_width_all(2)
    panel_style.set_corner_radius_all(10)
    panel_style.content_margin_left = 32.0
    panel_style.content_margin_right = 32.0
    panel_style.content_margin_top = 20.0
    panel_style.content_margin_bottom = 20.0
    panel.add_theme_stylebox_override(&"panel", panel_style)
    center.add_child(panel)
    var rows := VBoxContainer.new()
    rows.name = "Rows"
    rows.add_theme_constant_override(&"separation", 12)
    panel.add_child(rows)
    rows.add_child(_label("Title", "BATTLE LEGENDS", 34, TITLE_COLOR, true))
    rows.add_child(_label("Header", "CHOISIS TON MODE", 18, HEADER_COLOR, true))
    var grid := GridContainer.new()
    grid.name = "Modes"
    grid.columns = 2
    grid.add_theme_constant_override(&"h_separation", 14)
    grid.add_theme_constant_override(&"v_separation", 14)
    rows.add_child(grid)
    for id in ModeCatalogScript.MODE_IDS:
        var rules: Resource = ModeCatalogScript.load_rules(id)
        var button := Button.new()
        button.name = "Mode_%s" % id
        button.text = "%s\n%s" % [rules.display_name, rules.description]
        button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        button.custom_minimum_size = Vector2(460, MODE_BUTTON_HEIGHT)
        button.add_theme_font_size_override(&"font_size", 21)
        _style_button(button, false)
        button.pressed.connect(choose_mode.bind(id))
        grid.add_child(button)
        mode_buttons[id] = button
    rows.add_child(_label("LevelHeader", "NIVEAU DE L'IA", 18, HEADER_COLOR, false))
    var levels := HBoxContainer.new()
    levels.name = "Levels"
    levels.add_theme_constant_override(&"separation", 14)
    rows.add_child(levels)
    for id in ModeCatalogScript.AI_LEVELS:
        var button := Button.new()
        button.name = "Level_%s" % id
        button.custom_minimum_size = Vector2(0, LEVEL_BUTTON_HEIGHT)
        button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        button.add_theme_font_size_override(&"font_size", 22)
        button.pressed.connect(select_ai_level.bind(id))
        levels.add_child(button)
        level_buttons[id] = button
    # Any finger can use the screen, even with another one already down.
    for control in interactive_controls():
        TouchUiBridge.attach(control)

func _label(title: String, text: String, size: int, colour: Color, centered: bool) -> Label:
    var label := Label.new()
    label.name = title
    label.text = text
    label.add_theme_font_size_override(&"font_size", size)
    label.add_theme_color_override(&"font_color", colour)
    if centered:
        label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    return label

func _style_button(button: Button, selected: bool) -> void:
    var style := StyleBoxFlat.new()
    style.bg_color = SELECTED_BG if selected else BUTTON_BG
    style.set_corner_radius_all(8)
    style.content_margin_left = 16.0
    style.content_margin_right = 16.0
    if selected:
        style.border_color = Color(0.957, 0.984, 1.0, 1.0)
        style.set_border_width_all(3)
    var hover := style.duplicate() as StyleBoxFlat
    hover.bg_color = style.bg_color.lightened(0.12)
    var focus := StyleBoxFlat.new()
    focus.draw_center = false
    focus.border_color = PANEL_BORDER
    focus.set_border_width_all(2)
    focus.set_corner_radius_all(8)
    button.add_theme_stylebox_override(&"normal", style)
    button.add_theme_stylebox_override(&"hover", hover)
    button.add_theme_stylebox_override(&"pressed", hover)
    button.add_theme_stylebox_override(&"focus", focus)
