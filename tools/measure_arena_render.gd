extends SceneTree
## MESURE du coût de rendu de `scenes/arena_3d.tscn` (issue #11). HORS SUITE : ce n'est
## pas un `test_*.gd`, il n'a pas de seuil PASS/FAIL.
##
## Compte, après une seconde de jeu (décor procédural construit, combattants créés) :
## - les nœuds de la scène, les MeshInstance3D et MultiMeshInstance3D visibles ;
## - les instances MultiMesh, les triangles et les matériaux distincts ;
## - une ESTIMATION des appels de dessin : une surface visible = un appel, plus un appel
##   par material_overlay et par next_pass, plus les particules. Les ombres (passe de la
##   lumière directionnelle) ne sont pas comptées.
## Ce qu'il NE mesure PAS : le GPU, le remplissage (surfaces transparentes plein écran),
## ni les performances sur téléphone. Le mode headless n'a pas de rendu réel.
##
## Usage : timeout 120 $GODOT_BIN --headless --fixed-fps 60 --path . -s tools/measure_arena_render.gd
## Options : `-- --no-outline` mesure sans le liseré des combattants (SkyIsland.fighter_outline) ;
## `-- --reduced-effects` mesure en mode « effets réduits » (GameSettings.reduced_effects, S3).
## `estimate(arena)` est statique : tools/test_settings.gd la réutilise.

func _initialize() -> void:
    call_deferred("run")

func run() -> void:
    var arena: Node3D = load("res://scenes/arena_3d.tscn").instantiate()
    arena.persist_touch_config = false
    if "--no-outline" in OS.get_cmdline_user_args() and arena.has_node("SkyIsland"):
        arena.get_node("SkyIsland").fighter_outline = false
    if "--reduced-effects" in OS.get_cmdline_user_args():
        arena.settings.reduced_effects = true
    root.add_child(arena)
    for frame in 60:
        await process_frame
    var cost := estimate(arena)
    print("Arena render cost (headless estimate)%s" % (" — reduced effects" if arena.settings.reduced_effects else ""))
    print("  nodes: %d" % cost.nodes)
    print("  visible MeshInstance3D: %d, MultiMeshInstance3D: %d (%d instances), particles: %d (%d)" % [cost.meshes, cost.multimeshes, cost.instances, cost.particles, cost.particle_amount])
    print("  triangles: %d" % cost.triangles)
    print("  distinct materials: %d" % cost.materials)
    print("  estimated draw calls (without shadow pass): %d, of which transparent: %d" % [cost.draws, cost.transparent_draws])
    print("  lights: %d (visible: %d)" % [cost.lights, cost.visible_lights])
    arena.free()
    quit(0)

## Headless estimate of the render cost of a running arena (see the header).
static func estimate(arena: Node) -> Dictionary:
    var nodes := arena.find_children("*", "", true, false).size() + 1
    var meshes := 0
    var multimeshes := 0
    var instances := 0
    var triangles := 0
    var draws := 0
    var transparent_draws := 0
    var particles := 0
    var particle_amount := 0
    var materials := {}
    for node in arena.find_children("*", "GeometryInstance3D", true, false):
        var geometry := node as GeometryInstance3D
        if not geometry.is_visible_in_tree():
            continue
        var mesh: Mesh = null
        var count := 1
        if geometry is MeshInstance3D:
            mesh = (geometry as MeshInstance3D).mesh
            meshes += 1
        elif geometry is MultiMeshInstance3D:
            var multi := (geometry as MultiMeshInstance3D).multimesh
            mesh = multi.mesh
            count = multi.instance_count
            multimeshes += 1
            instances += count
        elif geometry is CPUParticles3D:
            mesh = (geometry as CPUParticles3D).mesh
            count = (geometry as CPUParticles3D).amount
            particles += 1
            particle_amount += count
        if mesh == null:
            continue
        for surface in mesh.get_surface_count():
            var arrays := mesh.surface_get_arrays(surface)
            var indices = arrays[Mesh.ARRAY_INDEX]
            var vertices = arrays[Mesh.ARRAY_VERTEX]
            var tris: int = (indices.size() if indices != null and indices.size() > 0 else vertices.size()) / 3
            triangles += tris * count
            var used: Material = geometry.material_override
            if used == null and geometry is MeshInstance3D:
                used = (geometry as MeshInstance3D).get_surface_override_material(surface)
            if used == null:
                used = mesh.surface_get_material(surface)
            var passes := 1
            if used != null:
                materials[used.get_instance_id()] = true
                var next := used.next_pass
                while next != null:
                    materials[next.get_instance_id()] = true
                    passes += 1
                    next = next.next_pass
                if _is_transparent(used):
                    transparent_draws += 1
            if geometry.material_overlay != null:
                materials[geometry.material_overlay.get_instance_id()] = true
                passes += 1
            draws += passes
    var lights := arena.find_children("*", "Light3D", true, false)
    var visible_lights := 0
    for light in lights:
        if (light as Light3D).is_visible_in_tree():
            visible_lights += 1
    return {
        "nodes": nodes, "meshes": meshes, "multimeshes": multimeshes, "instances": instances,
        "particles": particles, "particle_amount": particle_amount, "triangles": triangles,
        "materials": materials.size(), "draws": draws, "transparent_draws": transparent_draws,
        "lights": lights.size(), "visible_lights": visible_lights,
    }

static func _is_transparent(material: Material) -> bool:
    if material is BaseMaterial3D:
        return (material as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
    if material is ShaderMaterial and (material as ShaderMaterial).shader != null:
        var code := (material as ShaderMaterial).shader.code
        return code.contains("blend_") or code.contains("ALPHA")
    return false
