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
## Option : `-- --no-outline` mesure sans le liseré des combattants (SkyIsland.fighter_outline).

func _initialize() -> void:
    call_deferred("run")

func run() -> void:
    var arena: Node3D = load("res://scenes/arena_3d.tscn").instantiate()
    arena.persist_touch_config = false
    if "--no-outline" in OS.get_cmdline_user_args() and arena.has_node("SkyIsland"):
        arena.get_node("SkyIsland").fighter_outline = false
    root.add_child(arena)
    for frame in 60:
        await process_frame
    var nodes := arena.find_children("*", "", true, false).size() + 1
    var meshes := 0
    var multimeshes := 0
    var instances := 0
    var triangles := 0
    var draws := 0
    var transparent_draws := 0
    var particles := 0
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
    var lights := arena.find_children("*", "Light3D", true, false).size()
    print("Arena render cost (headless estimate)")
    print("  nodes: %d" % nodes)
    print("  visible MeshInstance3D: %d, MultiMeshInstance3D: %d (%d instances), particles: %d" % [meshes, multimeshes, instances, particles])
    print("  triangles: %d" % triangles)
    print("  distinct materials: %d" % materials.size())
    print("  estimated draw calls (without shadow pass): %d, of which transparent: %d" % [draws, transparent_draws])
    print("  lights: %d" % lights)
    arena.free()
    quit(0)

func _is_transparent(material: Material) -> bool:
    if material is BaseMaterial3D:
        return (material as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
    if material is ShaderMaterial and (material as ShaderMaterial).shader != null:
        var code := (material as ShaderMaterial).shader.code
        return code.contains("blend_") or code.contains("ALPHA")
    return false
