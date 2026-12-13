extends Node3D

## « Forêt d'Elyndor suspendue » (issue #11, PROTOTYPE, direction = PROPOSITION).
## Visual only: no collision, no gameplay node is moved or resized. Builds, procedurally
## and without any texture or imported asset:
## - the island underside (faceted rock lobes, roots, Ether crystals, glowing moss, light
##   falls into the void) and the platform look (clean light top, dark sides);
## - the painted background, aligned on the camera: sky gradient, far silhouettes
##   (floating islands, giant trees), mist, readability veil, light rays, near framing;
## - fighter readability: a back light seen only by the fighters (cull mask) and an
##   optional dark outline (material_overlay; the character models are not modified).
## Mobile first (GL Compatibility): unshaded vertex colours, one mesh per layer,
## MultiMesh for repetitions, no shadow casting from the décor, no extra shadowed light.
## Palette and strengths: an ArenaTheme resource (one per kingdom).

const ArenaTheme = preload("res://scripts/arena/arena_theme.gd")
const SKY_SHADER = preload("res://materials/arenas/sky_gradient.gdshader")
const MIST_SHADER = preload("res://materials/arenas/mist.gdshader")
const SHAFT_SHADER = preload("res://materials/arenas/light_shaft.gdshader")
const PLATFORM_SHADER = preload("res://materials/arenas/island_platform.gdshader")
const OUTLINE_SHADER = preload("res://materials/arenas/fighter_outline.gdshader")

## Render layer of the décor (bit 2). Fighters stay on layer 1, the only one lit by the rim light.
const DECOR_LAYER := 2
const FIGHTER_LAYER := 1

@export var arena_theme: ArenaTheme
@export var camera_path: NodePath = ^"../Camera3D"
@export var key_light_path: NodePath = ^"../DirectionalLight3D"
@export var environment_path: NodePath = ^"../WorldEnvironment"
## Gameplay platforms, styled through material_override only (their mesh and shape are untouched).
@export var platform_paths: Array[NodePath] = [^"../MainPlatform", ^"../UpperPlatform", ^"../LeftPlatform", ^"../RightPlatform"]
@export var fighter_paths: Array[NodePath] = [^"../Frost", ^"../Bot"]
## PROPOSITION: dark outline around the fighters (about +1 draw call per fighter part).
@export var fighter_outline := true
## PROPOSITION: back light restricted to the fighters (no shadow: single pass in Compatibility).
@export var rim_light := true
## Seed of the procedural shapes: the same island on every launch.
@export var shape_seed := 1107

## Budget counters (read by tools/test_arena_visuals.gd and tools/measure_arena_render.gd).
var mesh_count := 0
var multimesh_instances := 0
var material_count := 0
var triangle_count := 0
var view_layers: Node3D

var _camera: Camera3D
var _rng := RandomNumberGenerator.new()
var _unlit_vc: StandardMaterial3D
var _lit_vc: StandardMaterial3D
var _view_height := 14.5
var _moss := Color.TRANSPARENT
## « Effets réduits » (réglage joueur, GameSettings.reduced_effects) : see apply_reduced_effects().
var reduced_effects := false
var _outline_material: ShaderMaterial
var _rim: DirectionalLight3D
## Décor nodes hidden in reduced mode (transparent full-height layers: fill rate).
var _optional_layers: Array[Node3D] = []
var _motes: CPUParticles3D
var _motes_amount := 0
var _built := false

## Number of particles kept per décor system in reduced mode (fraction of the full amount).
const REDUCED_PARTICLE_RATIO := 0.35

func _ready() -> void:
    if arena_theme == null:
        arena_theme = ArenaTheme.new()
    _rng.seed = shape_seed
    _camera = get_node_or_null(camera_path) as Camera3D
    if _camera != null:
        _view_height = _camera.size
    _unlit_vc = _vertex_colour_material(true)
    _lit_vc = _vertex_colour_material(false)
    _apply_lighting()
    _style_platforms()
    _build_underside()
    _build_view_layers()
    if rim_light:
        _build_rim_light()
    _register_optional_layers()
    # Fighter visuals are created in the fighters' own _ready, after this node's.
    _apply_fighter_outline.call_deferred()

func _process(_delta: float) -> void:
    # The painted layers follow the camera (static today; ready for a moving camera).
    if _camera != null and view_layers != null and view_layers.global_transform != _camera.global_transform:
        view_layers.global_transform = _camera.global_transform

# --- Materials -----------------------------------------------------------------------

func _vertex_colour_material(unlit: bool) -> StandardMaterial3D:
    var result := StandardMaterial3D.new()
    result.vertex_color_use_as_albedo = true
    result.roughness = 1.0
    result.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
    if unlit:
        result.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        result.cull_mode = BaseMaterial3D.CULL_DISABLED
    material_count += 1
    return result

func _shader_material(shader: Shader, parameters: Dictionary) -> ShaderMaterial:
    var result := ShaderMaterial.new()
    result.shader = shader
    for key in parameters:
        result.set_shader_parameter(key, parameters[key])
    material_count += 1
    return result

# --- Lighting ------------------------------------------------------------------------

func _apply_lighting() -> void:
    var key := get_node_or_null(key_light_path) as DirectionalLight3D
    if key != null:
        key.light_color = arena_theme.key_light
        key.light_energy = arena_theme.key_energy
    var world := get_node_or_null(environment_path) as WorldEnvironment
    if world != null and world.environment != null:
        world.environment.background_color = arena_theme.sky_void
        world.environment.ambient_light_color = arena_theme.ambient
        world.environment.ambient_light_energy = arena_theme.ambient_energy

func _build_rim_light() -> void:
    var rim := DirectionalLight3D.new()
    rim.name = "RimLight"
    rim.light_color = arena_theme.rim_color
    rim.light_energy = arena_theme.rim_energy
    rim.shadow_enabled = false
    rim.light_cull_mask = 1 << (FIGHTER_LAYER - 1)
    # From behind, above and slightly left: lights top edges and the far sides.
    rim.basis = Basis.looking_at(Vector3(0.45, -0.6, 0.66).normalized(), Vector3.UP)
    rim.visible = not reduced_effects
    add_child(rim)
    _rim = rim

func _apply_fighter_outline() -> void:
    if not fighter_outline or reduced_effects:
        return
    if _outline_material == null:
        _outline_material = _shader_material(OUTLINE_SHADER, {"color": arena_theme.outline_color, "width": arena_theme.outline_width})
    for path in fighter_paths:
        var fighter := get_node_or_null(path)
        if fighter == null:
            continue
        for part in fighter.find_children("*", "MeshInstance3D", true, false):
            # The placeholder capsule ("Body") is hidden once the procedural visual exists.
            if part.name == "Body" or not part.visible:
                continue
            # Never overwrite an overlay set by someone else (VFX of #12, etc.).
            if (part as MeshInstance3D).material_overlay == null:
                (part as MeshInstance3D).material_overlay = _outline_material

## Removes our outline only (another overlay on the same part is left untouched).
func _remove_fighter_outline() -> void:
    if _outline_material == null:
        return
    for path in fighter_paths:
        var fighter := get_node_or_null(path)
        if fighter == null:
            continue
        for part in fighter.find_children("*", "MeshInstance3D", true, false):
            if (part as MeshInstance3D).material_overlay == _outline_material:
                (part as MeshInstance3D).material_overlay = null

## « Effets réduits » (S3, #11), applied live, for modest phones. When `reduced` is true:
## - no dark outline on the fighters (one draw call less per fighter part);
## - no rim light (one light less on the fighters' pass);
## - the transparent layers that cover large screen areas are hidden (light rays, the two
##   side light falls, the clouds of the void): less fill rate. The sky, the horizon mist,
##   the readability veil and the main light fall stay, so the arena keeps its identity;
## - the Ether motes keep about a third of their particles.
## `fighter_outline` / `rim_light` = false still win: reduced mode never adds an effect.
func apply_reduced_effects(reduced: bool) -> void:
    reduced_effects = reduced
    if not _built:
        return  # _ready() applies `reduced_effects` once the décor exists.
    if _rim != null:
        _rim.visible = rim_light and not reduced
    for node in _optional_layers:
        node.visible = not reduced
    if _motes != null:
        _motes.amount = reduced_particle_amount(_motes_amount) if reduced else _motes_amount
    if reduced:
        _remove_fighter_outline()
    else:
        _apply_fighter_outline()

## Number of décor particles kept from `full` in reduced mode (shared with other décor systems).
static func reduced_particle_amount(full: int) -> int:
    return maxi(1, roundi(full * REDUCED_PARTICLE_RATIO))

func _register_optional_layers() -> void:
    _motes = get_node_or_null("VoidMotes") as CPUParticles3D
    if _motes != null:
        _motes_amount = _motes.amount
    _built = true
    if reduced_effects:
        apply_reduced_effects(true)

# --- Gameplay platforms: look only -----------------------------------------------------

func _style_platforms() -> void:
    var look := _shader_material(PLATFORM_SHADER, {
        "top_color": arena_theme.platform_top,
        "lip_color": arena_theme.platform_lip,
        "side_color": arena_theme.platform_side,
        "bottom_color": arena_theme.platform_bottom,
    })
    for path in platform_paths:
        var platform := get_node_or_null(path)
        if platform == null:
            continue
        for mesh in platform.find_children("*", "MeshInstance3D", true, false):
            mesh.material_override = look
            mesh.layers = 1 << (DECOR_LAYER - 1)

# --- Island underside (world space, lit, flat shaded) ----------------------------------

func _build_underside() -> void:
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var top := arena_theme.rock_top
    var tip := arena_theme.rock_tip
    _moss = arena_theme.rock_moss
    # Main lobe: starts exactly under the main platform (18 x 4, bottom at y = -0.5).
    _add_lobe(st, Vector3(0, -0.48, 0), Vector2(9.15, 2.15), 2.6, Vector3(-0.7, 0, 0.2), top, tip)
    _add_lobe(st, Vector3(-5.6, -0.9, 0.1), Vector2(3.3, 1.7), 1.9, Vector3(-0.4, 0, 0), top, tip)
    _add_lobe(st, Vector3(5.2, -0.9, 0.1), Vector2(2.9, 1.6), 1.6, Vector3(0.5, 0, 0), top, tip)
    # Small wedges under the secondary platforms, kept behind the fighters' plane (z < -0.4).
    for wedge in [Vector3(-5.5, 1.62, -0.72), Vector3(5.5, 1.62, -0.72)]:
        _add_lobe(st, wedge, Vector2(1.5, 0.3), 0.6, Vector3.ZERO, top, tip)
    _add_lobe(st, Vector3(0, 2.77, -0.72), Vector2(2.0, 0.3), 0.65, Vector3.ZERO, top, tip)
    # Rock perches under the spring mushrooms (x = +-9.8, base y = -0.9), off the main edge.
    for side in [-1.0, 1.0]:
        _add_lobe(st, Vector3(side * 9.8, -0.86, 0.0), Vector2(0.75, 0.65), 1.3, Vector3(side * 0.15, 0, 0), top, tip)
    var rock := MeshInstance3D.new()
    rock.name = "IslandUnderside"
    rock.mesh = st.commit()
    rock.material_override = _lit_vc
    _decor(rock)
    add_child(rock)
    # Hanging roots (dark) and Ether crystal clusters (glowing), batched.
    var roots: Array[Transform3D] = []
    var root_colours: Array[Color] = []
    for index in 11:
        var x := -7.8 + index * 1.55 + _rng.randf_range(-0.4, 0.4)
        var hang := _underside_depth(x)
        var length := _rng.randf_range(0.6, 1.4)
        var tilt := Basis(Vector3.FORWARD, _rng.randf_range(-0.45, 0.45))
        roots.append(Transform3D(tilt * Basis.from_scale(Vector3(1.3, length, 1.3)), Vector3(x, -0.5 - hang * 0.75 - length * 0.4, _rng.randf_range(0.3, 1.2))))
        root_colours.append(arena_theme.root_color)
    _multimesh("HangingRoots", _cone(0.09, 0.0, 1.0, 4), roots, root_colours, _lit_vc)
    var shards: Array[Transform3D] = []
    var shard_colours: Array[Color] = []
    for cluster in [-6.8, -3.1, 0.9, 4.2, 7.4]:
        var hang := _underside_depth(cluster)
        var cluster_colour := arena_theme.glow_rare if is_equal_approx(cluster, 4.2) else arena_theme.glow_main
        for index in 3:
            var size := _rng.randf_range(0.3, 0.75) * (1.2 if index == 0 else 0.8)
            var lean := (index - 1) * 0.55 + _rng.randf_range(-0.15, 0.15)
            var shard_basis := Basis(Vector3.FORWARD, PI + lean) * Basis.from_scale(Vector3(size, size * 1.7, size))
            shards.append(Transform3D(shard_basis, Vector3(cluster + (index - 1) * 0.3, -0.5 - hang * 0.55 - size * 0.4, 1.0 + _rng.randf_range(0.0, 0.5))))
            shard_colours.append(cluster_colour.lerp(Color.WHITE, 0.15 * index))
    _multimesh("EtherCrystals", _cone(0.22, 0.0, 1.0, 5), shards, shard_colours, _unlit_vc)
    # Glowing moss strands on the main cliff face, below the walking surface (y < 0.42):
    # irregular clumps, not a regular comb.
    var moss: Array[Transform3D] = []
    var moss_colours: Array[Color] = []
    for clump in [-8.4, -6.9, -4.6, -2.2, -0.9, 1.6, 3.3, 5.8, 7.9]:
        for index in _rng.randi_range(1, 3):
            var x: float = clump + _rng.randf_range(-0.35, 0.35)
            var length := _rng.randf_range(0.25, 1.0) * (1.6 if index == 0 else 1.0)
            var width := _rng.randf_range(0.06, 0.14)
            moss.append(Transform3D(Basis.from_scale(Vector3(width, length, 0.04)), Vector3(x, 0.38 - length * 0.5, 2.04)))
            moss_colours.append(arena_theme.glow_moss.lerp(arena_theme.glow_main, _rng.randf() * 0.6))
    _multimesh("GlowMoss", _box(), moss, moss_colours, _unlit_vc)
    # Falls of light pouring from the underside into the void (behind the rock).
    var fall := _shader_material(SHAFT_SHADER, {"color": arena_theme.light_fall_color, "fade_top": 0.05, "fade_bottom": 0.35, "stripes": 7.0, "flow_speed": 0.45})
    var falls := [[Vector3(1.4, -9.0, -1.4), 1.1], [Vector3(-6.2, -8.0, -1.2), 0.6], [Vector3(5.6, -7.5, -1.2), 0.45]]
    for spec in falls:
        var quad := QuadMesh.new()
        quad.size = Vector2(spec[1], 14.0)
        var shaft := MeshInstance3D.new()
        shaft.name = "LightFall"
        shaft.mesh = quad
        shaft.material_override = fall
        shaft.position = spec[0]
        _decor(shaft)
        add_child(shaft)
        # Reduced effects keep only the first (widest, centre) fall: the arena's identity.
        if spec != falls[0]:
            _optional_layers.append(shaft)
    # Ether motes rising from the void.
    var motes := CPUParticles3D.new()
    motes.name = "VoidMotes"
    motes.amount = 14
    motes.lifetime = 7.0
    motes.preprocess = 7.0
    motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
    motes.emission_box_extents = Vector3(11.0, 1.0, 1.0)
    motes.position = Vector3(0, -5.0, -0.5)
    motes.direction = Vector3.UP
    motes.spread = 12.0
    motes.gravity = Vector3.ZERO
    motes.initial_velocity_min = 0.35
    motes.initial_velocity_max = 0.7
    var mote := SphereMesh.new()
    mote.radius = 0.05
    mote.height = 0.1
    mote.radial_segments = 4
    mote.rings = 2
    var mote_material := StandardMaterial3D.new()
    mote_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mote_material.albedo_color = arena_theme.glow_main
    material_count += 1
    mote.material = mote_material
    motes.mesh = mote
    _decor(motes)
    add_child(motes)

## Faceted inverted lobe: ring 0 is a rounded rectangle (matches a box bottom), lower
## rings shrink and wander, the last one is the tip. Flat normals: low-poly facets.
func _add_lobe(st: SurfaceTool, top: Vector3, half: Vector2, depth: float, tip_offset: Vector3, colour_top: Color, colour_tip: Color) -> void:
    var sides := 12
    var ring_count := 4
    var rings: Array[PackedVector3Array] = []
    for ring in ring_count:
        var t := float(ring) / ring_count
        var points := PackedVector3Array()
        var squareness := lerpf(0.35, 1.0, t)
        var shrink := pow(1.0 - t, 1.15)
        for side in sides:
            var angle := TAU * (side + (0.0 if ring == 0 else _rng.randf_range(-0.2, 0.2))) / sides
            var c := cos(angle)
            var s := sin(angle)
            var jitter := 1.0 if ring == 0 else _rng.randf_range(0.82, 1.1)
            var x := signf(c) * pow(absf(c), squareness) * half.x * shrink * jitter
            var z := signf(s) * pow(absf(s), squareness) * half.y * shrink * jitter
            var y := -depth * t + (0.0 if ring == 0 else _rng.randf_range(-0.12, 0.12) * depth)
            points.append(top + tip_offset * t + Vector3(x, y, z))
        rings.append(points)
    var tip := top + tip_offset + Vector3(0, -depth, 0)
    # Ring colours: a moss band right under the edge, then rock darkening to the tip.
    var colours: Array[Color] = []
    for ring in ring_count + 1:
        var t := float(ring) / ring_count
        colours.append(_moss if ring == 0 and _moss.a > 0.0 else colour_top.lerp(colour_tip, t))
    for ring in ring_count:
        var upper := rings[ring]
        var t0 := float(ring) / ring_count
        var t1 := float(ring + 1) / ring_count
        # Lobe axis between the two rings: faces must point away from it.
        var axis := top + tip_offset * (t0 + t1) * 0.5 + Vector3(0, -depth * (t0 + t1) * 0.5, 0)
        for side in sides:
            var next := (side + 1) % sides
            if ring == ring_count - 1:
                _triangle(st, axis, upper[side], upper[next], tip, colours[ring], colours[ring + 1])
            else:
                var lower := rings[ring + 1]
                var up_colour := colours[ring]
                var down_colour := colours[ring + 1]
                _triangle(st, axis, upper[side], upper[next], lower[next], up_colour, down_colour)
                _triangle(st, axis, upper[side], lower[next], lower[side], up_colour, down_colour)

## Adds one flat-shaded triangle facing away from `axis`. Godot front faces are
## clockwise seen from outside, so the right-hand normal of the emitted order points in.
func _triangle(st: SurfaceTool, axis: Vector3, a: Vector3, b: Vector3, c: Vector3, colour_up: Color, colour_down: Color) -> void:
    var centre := (a + b + c) / 3.0
    var outward := centre - axis
    var normal := (b - a).cross(c - a).normalized()
    if normal.dot(outward) < 0.0:
        normal = -normal
    else:
        var swap := b
        b = c
        c = swap
    var top_y := maxf(a.y, maxf(b.y, c.y))
    for vertex in [a, b, c]:
        st.set_normal(normal)
        st.set_color(colour_up if is_equal_approx(vertex.y, top_y) else colour_down)
        st.add_vertex(vertex)
    triangle_count += 1

## Approximate depth of the main underside below the platform bottom at world x.
func _underside_depth(x: float) -> float:
    return 0.5 + 2.0 * sin(clampf((x + 9.0) / 18.0, 0.0, 1.0) * PI)

func _cone(bottom_radius: float, top_radius: float, height: float, segments: int) -> CylinderMesh:
    var mesh := CylinderMesh.new()
    mesh.top_radius = top_radius
    mesh.bottom_radius = bottom_radius
    mesh.height = height
    mesh.radial_segments = segments
    mesh.rings = 1
    return mesh

func _box() -> BoxMesh:
    var mesh := BoxMesh.new()
    mesh.size = Vector3.ONE
    return mesh

func _multimesh(title: String, mesh: Mesh, transforms: Array[Transform3D], colours: Array[Color], material: Material) -> MultiMeshInstance3D:
    var instances := MultiMesh.new()
    instances.transform_format = MultiMesh.TRANSFORM_3D
    instances.use_colors = true
    instances.mesh = mesh
    instances.instance_count = transforms.size()
    for index in transforms.size():
        instances.set_instance_transform(index, transforms[index])
        instances.set_instance_color(index, colours[index])
    var group := MultiMeshInstance3D.new()
    group.name = title
    group.multimesh = instances
    group.material_override = material
    _decor(group)
    add_child(group)
    multimesh_instances += transforms.size()
    triangle_count += transforms.size() * (mesh.get_faces().size() / 3)
    return group

func _decor(node: GeometryInstance3D) -> void:
    node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    node.layers = 1 << (DECOR_LAYER - 1)
    if node is MeshInstance3D:
        mesh_count += 1

# --- Painted background, aligned on the camera ------------------------------------------

## View-space point: x in world units from the screen centre, fy = screen fraction (0 = top).
func _v(x: float, fy: float) -> Vector2:
    return Vector2(x, (0.5 - fy) * _view_height)

func _build_view_layers() -> void:
    view_layers = Node3D.new()
    view_layers.name = "PaintedLayers"
    add_child(view_layers)
    if _camera != null:
        view_layers.global_transform = _camera.global_transform
    # Layer 1: sky. Depth values are distances in front of the camera (far = 120).
    var sky := _shader_material(SKY_SHADER, {
        "top_color": arena_theme.sky_top, "mid_color": arena_theme.sky_mid,
        "horizon_color": arena_theme.sky_horizon, "void_color": arena_theme.sky_void,
        "sun_color": arena_theme.sun_color, "sun_position": arena_theme.sun_position,
        "sun_radius": arena_theme.sun_radius, "view_height": _view_height, "horizon": arena_theme.horizon,
    })
    _view_quad("Sky", Vector2(90.0, _view_height * 1.6), Vector2.ZERO, 110.0, sky)
    # Layer 2a: far silhouettes (pale, close to the horizon colour).
    var far := _ShapeBatch.new(self)
    for spec in [[-19.0, 0.42, 3.2, 2.6], [-10.5, 0.3, 1.6, 1.3], [-3.5, 0.2, 1.0, 0.9], [7.0, 0.34, 2.2, 1.9], [15.5, 0.47, 3.0, 2.4], [22.0, 0.38, 2.0, 1.6]]:
        far.island(_v(spec[0], spec[1]), spec[2], spec[3], arena_theme.far_top, arena_theme.far_bottom, 2)
    for spec in [[-14.5, 1.3], [12.0, 1.6], [24.0, 1.2]]:
        far.giant_tree(_v(spec[0], 1.15), _v(spec[0] + 0.6, 0.06), spec[1], 3.2, arena_theme.far_top, arena_theme.far_bottom)
    _view_mesh("FarSilhouettes", far.commit(), 70.0)
    # Layer 3a: horizon mist between the far and mid layers.
    var mist := _shader_material(MIST_SHADER, {"color": arena_theme.mist_color, "mode": 0, "peak_y": 0.45, "waves": 2.5})
    _view_quad("HorizonMist", Vector2(70.0, _view_height * 0.42), _v(0.0, arena_theme.horizon + 0.02), 62.0, mist)
    # Layer 2b: mid silhouettes, framing the sides only (the centre stays open behind the fighters).
    var mid := _ShapeBatch.new(self)
    mid.island(_v(-17.5, 0.5), 5.0, 4.2, arena_theme.mid_top, arena_theme.mid_bottom, 3)
    mid.island(_v(18.0, 0.6), 4.6, 3.6, arena_theme.mid_top, arena_theme.mid_bottom, 3)
    mid.giant_tree(_v(-21.0, 1.2), _v(-20.0, 0.0), 2.2, 4.2, arena_theme.mid_top, arena_theme.mid_bottom)
    _view_mesh("MidSilhouettes", mid.commit(), 55.0)
    # Layer 3b: clouds deep in the void, below the island.
    var void_mist := _shader_material(MIST_SHADER, {"color": arena_theme.void_mist_color, "mode": 0, "peak_y": 0.6, "waves": 1.7, "speed": -0.01})
    _optional_layers.append(_view_quad("VoidMist", Vector2(70.0, _view_height * 0.45), _v(0.0, 0.98), 48.0, void_mist))
    # Readability veil: pale, desaturated haze right behind the fighting zone.
    var veil := _shader_material(MIST_SHADER, {"color": arena_theme.veil_color, "mode": 1})
    _view_quad("ReadabilityVeil", Vector2(30.0, _view_height * 0.75), _v(0.0, 0.4), 40.0, veil)
    # Layer 4: light rays from the dawn glow, behind the island and the fighters.
    var rays := _shader_material(SHAFT_SHADER, {"color": arena_theme.ray_color, "fade_top": 0.2, "fade_bottom": 0.45})
    for spec in [[6.5, 2.6, 0.38], [10.0, 1.6, 0.42], [2.5, 1.2, 0.36], [13.5, 3.2, 0.45]]:
        var ray := _view_quad("LightRay", Vector2(spec[1], _view_height * 1.5), _v(spec[0], 0.45), 34.0 + spec[0] * 0.1, rays)
        ray.rotation.z = spec[2]
        _optional_layers.append(ray)
    # Dark hanging canopy along the top edge (behind the island and the fighters): deeper
    # in the corners, under the title and the health bars, shallow in the centre.
    var canopy := _ShapeBatch.new(self)
    var edge := PackedVector2Array([_v(32.0, -0.1), _v(-32.0, -0.1)])
    for step in 33:
        var x := -32.0 + step * 2.0
        var depth := lerpf(0.07, 0.2, smoothstep(4.0, 11.0, absf(x))) + _rng.randf_range(-0.015, 0.015)
        edge.append(_v(x, depth))
    canopy.polygon(edge, arena_theme.canopy_frame_top, arena_theme.canopy_frame_bottom)
    for step in 22:
        var x := -31.0 + step * 2.95 + _rng.randf_range(-0.5, 0.5)
        var depth := lerpf(0.07, 0.2, smoothstep(4.0, 11.0, absf(x)))
        canopy.blob(_v(x, depth), _rng.randf_range(0.7, 1.3), arena_theme.canopy_frame_bottom, arena_theme.canopy_frame_bottom.darkened(0.15))
    _view_mesh("CanopyFrame", canopy.commit(), 33.0)
    # Near layer: dark floating rocks in the lower corners, in front of the island but
    # outside the play area (under the thumbs: décor only).
    var near := _ShapeBatch.new(self)
    near.island(_v(-15.0, 0.93), 3.4, 1.8, arena_theme.near_color, arena_theme.near_color.darkened(0.3), 2)
    near.island(_v(15.5, 0.9), 2.8, 1.6, arena_theme.near_color, arena_theme.near_color.darkened(0.3), 2)
    _view_mesh("NearFraming", near.commit(), 10.0)

func _view_quad(title: String, size: Vector2, centre: Vector2, depth: float, material: Material) -> MeshInstance3D:
    var quad := QuadMesh.new()
    quad.size = size
    var node := MeshInstance3D.new()
    node.name = title
    node.mesh = quad
    node.material_override = material
    node.position = Vector3(centre.x, centre.y, -depth)
    _decor(node)
    view_layers.add_child(node)
    triangle_count += 2
    return node

func _view_mesh(title: String, mesh: Mesh, depth: float) -> void:
    var node := MeshInstance3D.new()
    node.name = title
    node.mesh = mesh
    node.material_override = _unlit_vc
    node.position.z = -depth
    _decor(node)
    view_layers.add_child(node)

## Flat painted shapes (2D polygons in view space) batched into one mesh per layer.
class _ShapeBatch:
    var owner: Node
    var st := SurfaceTool.new()
    var layer_offset := 0.0

    func _init(builder: Node) -> void:
        owner = builder
        st.begin(Mesh.PRIMITIVE_TRIANGLES)

    func commit() -> ArrayMesh:
        return st.commit()

    func polygon(points: PackedVector2Array, colour_top: Color, colour_bottom: Color) -> void:
        var indices := Geometry2D.triangulate_polygon(points)
        if indices.is_empty():
            return
        var high := -INF
        var low := INF
        for point in points:
            high = maxf(high, point.y)
            low = minf(low, point.y)
        # Each shape sits slightly in front of the previous one: no z-fighting.
        layer_offset += 0.02
        for index in indices:
            var point := points[index]
            var t := 0.0 if high - low < 0.001 else (high - point.y) / (high - low)
            st.set_color(colour_top.lerp(colour_bottom, t))
            st.set_normal(Vector3.BACK)
            st.add_vertex(Vector3(point.x, point.y, layer_offset))
        owner.triangle_count += indices.size() / 3

    ## Floating island: gently bumpy top, jagged inverted cone below, tiny canopies on top.
    func island(top_centre: Vector2, half_width: float, depth: float, colour_top: Color, colour_bottom: Color, trees: int) -> void:
        var rng: RandomNumberGenerator = owner._rng
        var points := PackedVector2Array()
        var steps := 6
        for step in steps + 1:
            var x := top_centre.x - half_width + 2.0 * half_width * step / steps
            var bump := 0.0 if step == 0 or step == steps else rng.randf_range(0.03, 0.12) * half_width
            points.append(Vector2(x, top_centre.y + bump))
        var bottom_steps := 7
        for step in range(1, bottom_steps):
            var t := float(step) / bottom_steps
            var x := top_centre.x + half_width - 2.0 * half_width * t + rng.randf_range(-0.08, 0.08) * half_width
            var sag := pow(sin(t * PI), 1.3) * depth * rng.randf_range(0.7, 1.0)
            points.append(Vector2(x, top_centre.y - 0.12 * half_width - sag))
        polygon(points, colour_top, colour_bottom)
        for tree in trees:
            var x := top_centre.x + rng.randf_range(-0.6, 0.6) * half_width
            var radius := rng.randf_range(0.18, 0.3) * half_width
            blob(Vector2(x, top_centre.y + radius * 0.9), radius, colour_top, colour_top.lerp(colour_bottom, 0.4))

    ## Giant tree rising from the void: tapered trunk and a crown of overlapping blobs.
    func giant_tree(base: Vector2, crown: Vector2, trunk_width: float, crown_radius: float, colour_top: Color, colour_bottom: Color) -> void:
        var trunk := PackedVector2Array([
            Vector2(base.x - trunk_width, base.y), Vector2(base.x + trunk_width, base.y),
            Vector2(crown.x + trunk_width * 0.45, crown.y), Vector2(crown.x - trunk_width * 0.45, crown.y),
        ])
        polygon(trunk, colour_top.lerp(colour_bottom, 0.5), colour_bottom)
        var rng: RandomNumberGenerator = owner._rng
        for index in 4:
            var offset := Vector2(rng.randf_range(-1.0, 1.0) * crown_radius, rng.randf_range(-0.3, 0.6) * crown_radius)
            blob(crown + offset, crown_radius * rng.randf_range(0.6, 0.95), colour_top, colour_top.lerp(colour_bottom, 0.5))

    ## Irregular rounded blob (canopy, foliage).
    func blob(centre: Vector2, radius: float, colour_top: Color, colour_bottom: Color) -> void:
        var rng: RandomNumberGenerator = owner._rng
        var points := PackedVector2Array()
        var sides := 9
        for side in sides:
            var angle := TAU * side / sides
            points.append(centre + Vector2(cos(angle), sin(angle) * 0.85) * radius * rng.randf_range(0.85, 1.1))
        polygon(points, colour_top, colour_bottom)
