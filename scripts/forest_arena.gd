extends Node3D

## Original procedural mobile forest: no textures or third-party resources.
## Five MultiMeshes share six materials; 88 decorative instances, <7k triangles.
## Issue #11 (PROPOSITION « Forêt d'Elyndor suspendue »): the dressing now sits on top of
## the suspended island, framing its two ends so the centre stays open behind the
## fighters; colours come from the arena theme. Same groups, counts and budgets.
const ArenaTheme = preload("res://scripts/arena/arena_theme.gd")
## Render layer of the décor (bit 2): the fighters' rim light ignores it.
const DECOR_LAYER := 2

@export var arena_theme: ArenaTheme
var instance_budget := 0
var triangle_budget := 0
var material_count := 0

func material(color: Color, glow := false) -> StandardMaterial3D:
    var result := StandardMaterial3D.new()
    result.albedo_color = color
    result.roughness = 0.9
    if glow:
        result.emission_enabled = true
        result.emission = color * 0.55
    material_count += 1
    return result

func group_mesh(title: String, mesh: Mesh, transforms: Array[Transform3D]) -> void:
    var instances := MultiMesh.new()
    instances.transform_format = MultiMesh.TRANSFORM_3D
    instances.mesh = mesh
    instances.instance_count = transforms.size()
    for index in transforms.size():
        instances.set_instance_transform(index, transforms[index])
    var group := MultiMeshInstance3D.new()
    group.name = title
    group.multimesh = instances
    group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    group.layers = 1 << (DECOR_LAYER - 1)
    add_child(group)
    instance_budget += transforms.size()
    triangle_budget += transforms.size() * (mesh.get_faces().size() / 3)

static func placed(location: Vector3, scale: Vector3, tilt := 0.0) -> Transform3D:
    return Transform3D(Basis(Vector3.FORWARD, tilt) * Basis.from_scale(scale), location)

func _ready() -> void:
    if arena_theme == null:
        arena_theme = ArenaTheme.new()
    var bark := material(arena_theme.bark)
    var leaves := material(arena_theme.leaves)
    var stone := material(arena_theme.stone)
    var fern := material(arena_theme.fern)
    var crystal := material(arena_theme.crystal, true)
    var island_top := 0.5
    var transforms: Array[Transform3D] = []
    var trunk := CylinderMesh.new()
    trunk.top_radius = 0.22
    trunk.bottom_radius = 0.38
    trunk.height = 5.0
    trunk.radial_segments = 7
    trunk.rings = 1
    trunk.material = bark
    # Two trees at each end of the island, leaning slightly outwards.
    var tree_specs := [[-8.35, 0.85, 0.12], [-7.15, 0.7, 0.05], [7.2, 0.75, -0.06], [8.4, 0.9, -0.13]]
    for spec in tree_specs:
        var height: float = 5.0 * spec[1]
        transforms.append(placed(Vector3(spec[0] - sin(spec[2]) * height * 0.5, island_top - 0.1 + height * 0.5, -1.75), Vector3(0.9, spec[1], 0.9), spec[2]))
    group_mesh("Trees", trunk, transforms)
    var canopy := SphereMesh.new()
    canopy.radius = 1.5
    canopy.height = 2.7
    canopy.radial_segments = 8
    canopy.rings = 4
    canopy.material = leaves
    transforms.clear()
    for spec in tree_specs:
        var height: float = 5.0 * spec[1]
        var crown := Vector3(spec[0] - sin(spec[2]) * height, island_top + height * 0.97, -1.85)
        transforms.append(placed(crown, Vector3(0.9, 0.75, 0.6)))
        transforms.append(placed(crown + Vector3(-0.75, -0.45, 0.05), Vector3(0.6, 0.5, 0.5)))
        transforms.append(placed(crown + Vector3(0.7, -0.35, -0.05), Vector3(0.55, 0.48, 0.5)))
    group_mesh("Canopies", canopy, transforms)
    var rock := SphereMesh.new()
    rock.radius = 0.6
    rock.height = 0.9
    rock.radial_segments = 6
    rock.rings = 3
    rock.material = stone
    transforms.clear()
    for index in 14:
        var x := -8.6 + index * 1.32
        transforms.append(placed(Vector3(x, island_top + 0.12, -1.72 + (index % 2) * 0.12), Vector3(0.45 + (index % 3) * 0.15, 0.4, 0.55)))
    group_mesh("Rocks", rock, transforms)
    var plant := CylinderMesh.new()
    plant.top_radius = 0.0
    plant.bottom_radius = 0.19
    plant.height = 0.75
    plant.radial_segments = 4
    plant.rings = 1
    plant.material = fern
    transforms.clear()
    for index in 40:
        var x := -8.8 + index * 0.45
        var tall := 0.45 + (index % 4) * 0.12
        transforms.append(placed(Vector3(x, island_top + 0.375 * tall - 0.02, -1.55 - (index % 3) * 0.12), Vector3(1, tall, 1), ((index % 5) - 2) * 0.1))
    group_mesh("Plants", plant, transforms)
    var shard := CylinderMesh.new()
    shard.top_radius = 0.0
    shard.bottom_radius = 0.3
    shard.height = 1.2
    shard.radial_segments = 5
    shard.rings = 1
    shard.material = crystal
    transforms.clear()
    # Ether crystal clusters at both ends of the island (away from the fighting centre).
    for side in [-1.0, 1.0]:
        for index in 9:
            var x: float = side * (6.4 + (index % 5) * 0.55)
            var size := 0.45 + (index % 3) * 0.12
            var lean: float = -side * (0.1 + (index % 4) * 0.12)
            transforms.append(placed(Vector3(x, island_top + 0.5 * size, -1.3 - (index / 5) * 0.4), Vector3(size, size * (1.0 + (index % 2) * 0.4), size), lean))
    group_mesh("Crystals", shard, transforms)
    var motes := CPUParticles3D.new()
    motes.name = "MagicMotes"
    motes.amount = 18
    motes.lifetime = 5.0
    motes.preprocess = 5.0
    motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
    motes.emission_box_extents = Vector3(8.0, 2.3, 1.0)
    motes.position = Vector3(0, 2.8, -1.0)
    motes.direction = Vector3.UP
    motes.gravity = Vector3.ZERO
    motes.initial_velocity_min = 0.1
    motes.initial_velocity_max = 0.25
    var mote := SphereMesh.new()
    mote.radius = 0.06
    mote.height = 0.12
    mote.radial_segments = 4
    mote.rings = 2
    mote.material = material(arena_theme.firefly, true)
    motes.mesh = mote
    motes.layers = 1 << (DECOR_LAYER - 1)
    add_child(motes)
    var magic_light := OmniLight3D.new()
    magic_light.name = "MagicLight"
    magic_light.position = Vector3(0, 4, 1)
    magic_light.light_color = arena_theme.magic_light
    magic_light.light_energy = 0.4
    magic_light.omni_range = 7.0
    magic_light.shadow_enabled = false
    add_child(magic_light)
    for side in [-1, 1]:
        var mushroom := Node3D.new()
        mushroom.set_script(preload("res://scripts/mushroom.gd"))
        mushroom.name = "MushroomLeft" if side < 0 else "MushroomRight"
        mushroom.position = Vector3(side * 9.8, -0.9, 0)
        add_child(mushroom)
