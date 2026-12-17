extends Node3D
## Projectile ou mur d'un spécial (#10, COMBAT_SPEC §9). Instancié par FighterSpecials
## depuis scenes/combat/projectile.tscn, enfant de la scène du tireur.
##
## - Avance en ticks fixes (1/60 s), dans le plan XY, avec une gravité propre éventuelle.
## - Détection déterministe par HitGeometry.hitbox (pas d'Area3D), dans le tick même.
## - Les coups passent par le pipeline unique : shooter.combat.deliver_hit(cible, hit),
##   avec hit.is_projectile = true et hit.source = ce projectile (pas de hitstop tireur).
## - Une seule touche ; durée de vie bornée ; disparaît à la fin de manche
##   (shooter.match_active faux) et au reset du tireur (FighterSpecials.reset()).
##   Exception (#48) : pendant un sauvetage de Luna, le tireur est inactif mais ses
##   projectiles déjà tirés continuent leur course (LunaRescue.is_carrying).
## - Mode mur (`is_barrier`) : immobile, ne frappe pas, détruit les projectiles adverses
##   qui le chevauchent pendant `barrier_ticks`.

const CombatTypes = preload("res://scripts/combat/combat_types.gd")
const HitInfo = preload("res://scripts/combat/hit_info.gd")
const HitGeometry = preload("res://scripts/combat/hit_geometry.gd")
const LunaRescue = preload("res://scripts/world/luna_rescue.gd")

const GROUP := &"bl_projectiles"
const BARRIER_GROUP := &"bl_projectile_barriers"
const WORLD_MASK := 1

signal expired(projectile)

var shooter: Node
var data: Resource
var direction := 1.0
var is_barrier := false
var velocity := Vector2.ZERO
var ticks_left := 0
var has_hit := false
var dead := false
## Résultat de la touche (CombatTypes.Result), -1 tant que rien n'a touché.
var hit_result := -1

## À appeler avant add_child : tireur, données (SpecialData), sens (+1/−1), mode mur.
func setup(shooter_node: Node, special: Resource, dir: float, barrier := false) -> void:
    shooter = shooter_node
    data = special
    direction = signf(dir) if dir != 0.0 else 1.0
    is_barrier = barrier
    if is_barrier:
        ticks_left = special.barrier_ticks
        velocity = Vector2.ZERO
    else:
        ticks_left = special.projectile_lifetime
        velocity = Vector2(special.projectile_velocity.x * direction, special.projectile_velocity.y)
    add_to_group(BARRIER_GROUP if is_barrier else GROUP)
    _build_mesh()

## Boîte dans le plan XY (centrée sur le nœud).
func box() -> Rect2:
    var size: Vector2 = data.barrier_size if is_barrier else data.hitbox_size
    return HitGeometry.hitbox(global_position, direction, Vector2.ZERO, size)

func _physics_process(_delta: float) -> void:
    step()

## Un tick de simulation (appelé par _physics_process ; public pour les tests).
func step() -> void:
    if dead:
        return
    if not is_instance_valid(shooter) or not _shooter_in_play():
        expire()
        return
    ticks_left -= 1
    if is_barrier:
        if ticks_left <= 0:
            expire()
        return
    var dt := 1.0 / CombatTypes.TICK_RATE
    var from := global_position
    velocity.y -= data.projectile_gravity * dt
    global_position = from + Vector3(velocity.x, velocity.y, 0.0) * dt
    if data.projectile_hits_world and velocity.y < 0.0 and _hits_world(from, global_position):
        expire()
        return
    if _blocked_by_barrier():
        expire()
        return
    _try_hit()
    if not dead and ticks_left <= 0:
        expire()

## Le tireur est en jeu, ou porté par Luna (#48).
func _shooter_in_play() -> bool:
    return shooter.match_active or LunaRescue.is_carrying(get_tree(), shooter)

func expire() -> void:
    if dead:
        return
    dead = true
    visible = false
    remove_from_group(GROUP)
    remove_from_group(BARRIER_GROUP)
    expired.emit(self)
    queue_free()

func _try_hit() -> void:
    var target: Node = shooter.get(&"opponent")
    if has_hit or not is_instance_valid(target) or not HitGeometry.overlaps(box(), target):
        return
    var hit: RefCounted = HitInfo.from_attack(data, shooter, direction, self)
    hit.is_projectile = true
    hit.source = self
    var result: int = shooter.combat.deliver_hit(target, hit)
    if result == CombatTypes.Result.IGNORED:
        return  # KO, invulnérable : le projectile continue sa course
    has_hit = true
    hit_result = result
    if result == CombatTypes.Result.HIT and data.slow_ratio > 0.0 and data.slow_ticks > 0:
        target.combat.specials.apply_slow(data.slow_ratio, data.slow_ticks)
    expire()

## Un mur ADVERSE qui chevauche le projectile le détruit (le mur reste).
func _blocked_by_barrier() -> bool:
    var mine := box()
    for barrier in get_tree().get_nodes_in_group(BARRIER_GROUP):
        if barrier != self and not barrier.dead and barrier.shooter != shooter and mine.intersects(barrier.box()):
            return true
    return false

func _hits_world(from: Vector3, to: Vector3) -> bool:
    var query := PhysicsRayQueryParameters3D.create(from, to, WORLD_MASK)
    return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()

## Maillage simple aux couleurs du personnage (pas de VFX : #12).
func _build_mesh() -> void:
    var mesh_instance := get_node_or_null(^"Mesh") as MeshInstance3D
    if mesh_instance == null:
        mesh_instance = MeshInstance3D.new()
        mesh_instance.name = "Mesh"
        add_child(mesh_instance)
    var material := StandardMaterial3D.new()
    material.albedo_color = data.projectile_color
    material.emission_enabled = true
    material.emission = data.projectile_color
    material.emission_energy_multiplier = 0.6
    if is_barrier:
        var wall := BoxMesh.new()
        wall.size = Vector3(data.barrier_size.x, data.barrier_size.y, 0.8)
        material.albedo_color.a = 0.7
        material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        material.metallic = 0.3
        material.roughness = 0.15
        wall.material = material
        mesh_instance.mesh = wall
    elif data.projectile_style == &"ember":
        var ember := SphereMesh.new()
        ember.radius = data.hitbox_size.x * 0.5
        ember.height = data.hitbox_size.y
        ember.radial_segments = 10
        ember.rings = 5
        material.roughness = 0.9
        material.emission_energy_multiplier = 1.4
        ember.material = material
        mesh_instance.mesh = ember
    else:
        # Cristal : prisme allongé pointé dans le sens du tir.
        var crystal := PrismMesh.new()
        crystal.size = Vector3(data.hitbox_size.y, maxf(data.hitbox_size.x, 0.2), 0.18)
        material.metallic = 0.4
        material.roughness = 0.1
        crystal.material = material
        mesh_instance.mesh = crystal
        mesh_instance.rotation.z = -PI * 0.5 * direction
