extends SceneTree

## Issue #11 (PROPOSITION « Forêt d'Elyndor suspendue ») : rendu et cadrage de l'arène.
## 1. La géométrie de jeu est inchangée (plateformes, formes de collision, champignons,
##    points d'apparition) : seul le visuel change.
## 2. Budget mobile du décor procédural (instances, maillages, matériaux, triangles),
##    aucune ombre projetée par le décor, lumière de contour sans ombre et limitée aux
##    combattants (cull mask), décor hors de la couche des combattants.
## 3. Cadrage sur téléphones 20:9, 19,5:9 (et 18:9, 16:9) en simulant l'affichage comme
##    tools/test_touch_layout.gd :
##    - toute la surface de marche de la plateforme principale est AU-DESSUS des commandes
##      tactiles (joystick, A/X/Y/B), en droitier et en gaucher ;
##    - du vide reste visible sous la plateforme principale ;
##    - un double saut complet depuis la plateforme haute reste dans l'écran ;
##    - l'île (plateforme haute -> pointe du dessous rocheux) est centrée verticalement.
## Rectangles comparés, pas des pixels : ne remplace pas un essai sur téléphone.

const BASE := Vector2(1280, 720)
const FORMATS := [
    ["20:9 2400x1080", Vector2(2400, 1080), 440],
    ["19.5:9 2340x1080", Vector2(2340, 1080), 440],
    ["18:9 1440x720", Vector2(1440, 720), 320],
    ["16:9 1920x1080", Vector2(1920, 1080), 420],
]
## Gameplay geometry snapshot (main before #11): node -> [position, BoxShape3D size].
const PLATFORMS := {
    "MainPlatform": [Vector3(0, 0, 0), Vector3(18, 1, 4)],
    "UpperPlatform": [Vector3(0, 3, 0), Vector3(4, 0.5, 2)],
    "LeftPlatform": [Vector3(-5.5, 1.8, 0), Vector3(3, 0.4, 2)],
    "RightPlatform": [Vector3(5.5, 1.8, 0), Vector3(3, 0.4, 2)],
}
## Visual height of a fighter above its feet (crown crystals included).
const FIGHTER_HEIGHT := 2.4
## Lowest point of the island underside (main lobe tip), for the centring check.
const ISLAND_TIP_Y := -3.1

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
    arena.get_node("Bot").ai_enabled = false
    root.add_child(arena)
    await process_frame
    await process_frame
    _test_gameplay_geometry()
    _test_budget()
    controls = arena.get_node("Interface/TouchControls")
    controls.show()
    for format in FORMATS:
        await _test_framing(format[0], format[1], format[2])
    arena.free()
    print("Arena visuals tests: ", "PASS" if failures == 0 else "FAIL", " (", failures, " failures)")
    quit(0 if failures == 0 else 1)

func _test_gameplay_geometry() -> void:
    for platform_name in PLATFORMS:
        var platform: StaticBody3D = arena.get_node(platform_name)
        var shape := platform.get_node("CollisionShape3D") as CollisionShape3D
        check(platform.position.is_equal_approx(PLATFORMS[platform_name][0]), "%s moved: %s" % [platform_name, platform.position])
        check(shape.position.is_zero_approx() and (shape.shape as BoxShape3D).size.is_equal_approx(PLATFORMS[platform_name][1]), "%s collision changed" % platform_name)
        check(platform.scale.is_equal_approx(Vector3.ONE), "%s must not be scaled" % platform_name)
        var meshes := platform.find_children("*", "MeshInstance3D", true, false)
        check(meshes.size() == 1 and ((meshes[0] as MeshInstance3D).mesh as BoxMesh).size.is_equal_approx(PLATFORMS[platform_name][1]), "%s visual mesh must keep the collision size (touch avoidance reads it)" % platform_name)
    for side in [-1, 1]:
        var mushroom: Node3D = arena.get_node("Forest/Mushroom" + ("Left" if side < 0 else "Right"))
        check(mushroom.position.is_equal_approx(Vector3(side * 9.8, -0.9, 0)), "Mushroom moved: %s" % mushroom.position)
    check(arena.get_node("Frost").spawn_position.is_equal_approx(Vector3(-3.5, 0.6, 0)), "Frost spawn changed")
    check(arena.get_node("Bot").spawn_position.is_equal_approx(Vector3(3.5, 0.6, 0)), "Bot spawn changed")

func _test_budget() -> void:
    var island = arena.get_node("SkyIsland")
    print("Sky island: %d meshes, %d MultiMesh instances, %d materials, %d triangles" % [island.mesh_count, island.multimesh_instances, island.material_count, island.triangle_count])
    check(island.mesh_count <= 20, "Too many décor meshes (%d)" % island.mesh_count)
    check(island.multimesh_instances <= 90, "Too many décor instances (%d)" % island.multimesh_instances)
    check(island.material_count <= 12, "Too many décor materials (%d)" % island.material_count)
    check(island.triangle_count <= 4000, "Too many décor triangles (%d)" % island.triangle_count)
    for layer_name in ["Sky", "FarSilhouettes", "HorizonMist", "MidSilhouettes", "VoidMist", "ReadabilityVeil", "LightRay", "CanopyFrame", "NearFraming"]:
        check(island.view_layers.has_node(layer_name), "Painted layer missing: " + layer_name)
    var decor_layer: int = 1 << (island.DECOR_LAYER - 1)
    for node in island.find_children("*", "GeometryInstance3D", true, false):
        check(node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Décor must not cast shadows: " + node.name)
        check(node.layers == decor_layer, "Décor must stay off the fighters' render layer: " + node.name)
    for node in arena.get_node("Forest").find_children("*", "MultiMeshInstance3D", false, false):
        check(node.layers == decor_layer, "Forest dressing must stay off the fighters' render layer: " + node.name)
    if island.rim_light:
        var rim := island.get_node("RimLight") as DirectionalLight3D
        check(rim != null and not rim.shadow_enabled and rim.light_cull_mask == 1, "Rim light: no shadow, fighters' layer only")
    var lights := arena.find_children("*", "Light3D", true, false)
    var shadowed := 0
    for light in lights:
        if light.shadow_enabled:
            shadowed += 1
    check(shadowed <= 1, "At most one shadowed light (Compatibility multi-pass)")
    check(lights.size() <= 3, "Lights must stay bounded (%d)" % lights.size())
    if island.fighter_outline:
        var outlined := 0
        for part in arena.get_node("Frost").find_children("*", "MeshInstance3D", true, false):
            if part.material_overlay != null:
                outlined += 1
        check(outlined > 10, "Frost parts must receive the outline overlay (%d)" % outlined)

func _test_framing(name: String, window: Vector2, dpi: int) -> void:
    root.size = Vector2i(window)
    await process_frame
    await process_frame
    var view: Vector2 = root.get_visible_rect().size
    var camera := root.get_camera_3d()
    var frost = arena.get_node("Frost")
    var stats = frost.stats
    var jump_height: float = stats.jump_speed * stats.jump_speed / (2.0 * stats.gravity)
    var double_height: float = stats.double_jump_speed * stats.double_jump_speed / (2.0 * stats.gravity)
    # Main platform walking surface: its four top corners.
    var surface_bottom := -INF
    for corner in [Vector3(-9, 0.5, -2), Vector3(9, 0.5, -2), Vector3(-9, 0.5, 2), Vector3(9, 0.5, 2)]:
        surface_bottom = maxf(surface_bottom, camera.unproject_position(corner).y)
    var platform_bottom := camera.unproject_position(Vector3(0, -0.5, 2)).y
    var apex := 3.25 + jump_height + double_height + FIGHTER_HEIGHT
    var apex_y := camera.unproject_position(Vector3(0, apex, 0)).y
    var island_top := camera.unproject_position(Vector3(0, 3.25, 0)).y
    var island_tip := camera.unproject_position(Vector3(0, ISLAND_TIP_Y, 0)).y
    var island_centre := (island_top + island_tip) * 0.5 / view.y
    var safe := Rect2(Vector2.ZERO, window)
    var controls_top := INF
    for left_handed in [false, true]:
        controls.config.left_handed = left_handed
        controls.config.control_scale = 1.0
        controls.simulated_display = {"window_size": window, "dpi": dpi, "safe_area": safe}
        arena._update_decor_avoidance()
        var rects: Array[Rect2] = controls.control_rects()
        # Last rect is the pause button (top centre): only the thumb controls matter here.
        for index in rects.size() - 1:
            controls_top = minf(controls_top, rects[index].position.y)
    controls.config.left_handed = false
    print("%s: view %s, surface bottom %.0f, controls top %.0f, platform bottom %.0f (void below %.0f %%), double-jump apex %.0f, island centre %.2f" % [name, view, surface_bottom, controls_top, platform_bottom, (view.y - platform_bottom) / view.y * 100.0, apex_y, island_centre])
    check(surface_bottom < controls_top - 4.0, "%s: main platform surface (%.0f) must stay above the touch controls (%.0f)" % [name, surface_bottom, controls_top])
    check(view.y - platform_bottom >= view.y * 0.22, "%s: void must stay visible below the main platform (%.0f / %.0f)" % [name, platform_bottom, view.y])
    check(apex_y >= 0.0, "%s: a full double jump from the upper platform must stay on screen (%.0f)" % [name, apex_y])
    check(island_centre > 0.45 and island_centre < 0.66, "%s: island must be vertically centred (%.2f)" % [name, island_centre])
