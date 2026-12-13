extends SceneTree

## Issue #13 : visibilité des combats aux bords de l'île et au sommet des sauts.
## Caméra fixe (aucun suivi) : on vérifie, sur les formats de téléphone de
## tools/test_arena_visuals.gd et en droitier comme en gaucher (taille de commandes par
## défaut), que la boîte d'un combattant (largeur 1 m, hauteur 2,4 m) reste dans l'écran :
## - debout sur chaque champignon et au bord de la plateforme principale ;
## - au sommet du rebond d'un champignon, puis d'un double saut enchaîné après ce rebond ;
## - au sommet d'un saut + double saut depuis le bord de la plateforme principale ;
## - au déclenchement du sauvetage de Luna (seuil de chute) : la tête reste au-dessus des
##   commandes tactiles et Luna (halo au-dessus du combattant) est dans l'écran ;
## - au point de lâcher de Luna.
## Le sommet d'un double saut depuis la plateforme haute est déjà vérifié par
## tools/test_arena_visuals.gd. Rectangles projetés, pas des pixels : pas une validation
## sur téléphone.

const FORMATS := [
    ["20:9 2400x1080", Vector2(2400, 1080), 440],
    ["19.5:9 2340x1080", Vector2(2340, 1080), 440],
    ["18:9 1440x720", Vector2(1440, 720), 320],
    ["16:9 1920x1080", Vector2(1920, 1080), 420],
]
const FIGHTER_HEIGHT := 2.4
const FIGHTER_HALF_WIDTH := 0.5
## Luna's halo centre above the carried fighter's feet, and its radius (luna_rescue.gd).
const LUNA_ABOVE := 2.9
const LUNA_RADIUS := 1.3

var failures := 0
var arena: Node3D
var controls: Control

func check(condition: bool, description: String) -> void:
    if not condition:
        failures += 1
        push_error(description)

func _initialize() -> void:
    call_deferred("run_tests")

func run_tests() -> void:
    arena = load("res://scenes/arena_3d.tscn").instantiate()
    arena.persist_touch_config = false
    arena.pause_on_focus_loss = false
    arena.get_node("Bot").ai_enabled = false
    root.add_child(arena)
    await process_frame
    await process_frame
    controls = arena.get_node("Interface/TouchControls")
    controls.show()
    for format in FORMATS:
        await _test_format(format[0], format[1], format[2])
    arena.free()
    print("World visibility tests: ", "PASS" if failures == 0 else "FAIL", " (", failures, " failures)")
    quit(0 if failures == 0 else 1)

func _fighter_rect(camera: Camera3D, feet: Vector3) -> Rect2:
    var a := camera.unproject_position(feet + Vector3(-FIGHTER_HALF_WIDTH, 0.0, 0.0))
    var b := camera.unproject_position(feet + Vector3(FIGHTER_HALF_WIDTH, FIGHTER_HEIGHT, 0.0))
    return Rect2(a, Vector2.ZERO).expand(b)

func _test_format(name: String, window: Vector2, dpi: int) -> void:
    root.size = Vector2i(window)
    await process_frame
    await process_frame
    var view: Vector2 = root.get_visible_rect().size
    var screen := Rect2(Vector2.ZERO, view)
    var camera := root.get_camera_3d()
    var frost = arena.get_node("Frost")
    var stats = frost.stats
    var double_height: float = stats.double_jump_speed * stats.double_jump_speed / (2.0 * stats.gravity)
    var jump_height: float = stats.jump_speed * stats.jump_speed / (2.0 * stats.gravity)
    var luna = arena.get_node("LunaRescue")
    var main_top := 0.5
    var main_half := 9.0
    var cases := {}
    for side in [-1.0, 1.0]:
        var label := "left" if side < 0.0 else "right"
        var mushroom = arena.get_node("Forest/Mushroom" + ("Left" if side < 0.0 else "Right"))
        var apex: float = mushroom.predicted_apex(stats.gravity)
        cases["on %s mushroom" % label] = Vector3(mushroom.global_position.x, mushroom.cap_top(), 0.0)
        cases["%s mushroom bounce apex" % label] = Vector3(mushroom.global_position.x, apex, 0.0)
        cases["%s bounce + double jump" % label] = Vector3(mushroom.global_position.x, apex + double_height, 0.0)
        cases["%s main edge" % label] = Vector3(side * main_half, main_top, 0.0)
        cases["%s edge jump + double jump" % label] = Vector3(side * main_half, main_top + jump_height + double_height, 0.0)
        cases["%s Luna release" % label] = Vector3(side * (main_half - luna.release_inset), main_top + luna.release_height, 0.0)
    for case_name in cases:
        var rect := _fighter_rect(camera, cases[case_name])
        check(screen.encloses(rect), "%s: fighter %s off-screen %s (view %s)" % [name, case_name, rect, view])
    # Luna's trigger: feet at the threshold, in the lift column (outside the main edge).
    var controls_top := INF
    for left_handed in [false, true]:
        controls.config.left_handed = left_handed
        controls.config.control_scale = 1.0
        controls.simulated_display = {"window_size": window, "dpi": dpi, "safe_area": Rect2(Vector2.ZERO, window)}
        arena._update_decor_avoidance()
        var rects: Array[Rect2] = controls.control_rects()
        for index in rects.size() - 1:
            controls_top = minf(controls_top, rects[index].position.y)
    controls.config.left_handed = false
    for side in [-1.0, 1.0]:
        var feet := Vector3(side * (main_half + luna.column_margin), luna.fall_threshold_y, 0.0)
        var rect := _fighter_rect(camera, feet)
        var halo := camera.unproject_position(feet + Vector3(0.0, LUNA_ABOVE + LUNA_RADIUS, 0.0))
        var halo_low := camera.unproject_position(feet + Vector3(0.0, LUNA_ABOVE - LUNA_RADIUS, 0.0))
        print("%s: rescue trigger head %.0f, controls top %.0f, halo %.0f..%.0f" % [name, rect.position.y, controls_top, halo.y, halo_low.y])
        check(screen.encloses(rect), "%s: fighter at Luna's trigger off-screen %s" % [name, rect])
        check(rect.position.y < controls_top - 4.0, "%s: head at Luna's trigger (%.0f) must stay above the touch controls (%.0f)" % [name, rect.position.y, controls_top])
        check(screen.has_point(halo) and halo_low.y < controls_top, "%s: Luna's halo must be on screen, above the controls" % name)
