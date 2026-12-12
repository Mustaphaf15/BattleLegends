extends StaticBody3D

## One-way (pass-through) platform. Godot 3D has no built-in one-way shape, so the
## collision is filtered per body with collision exceptions.
## S1 (#5): the decision is no longer taken here in _physics_process (it ran before
## the fighters with last tick's velocity, and only knew the fighters present at
## _ready). Each fighter now decides for itself, right before its own
## move_and_slide(), from its current velocity (see fighter_3d.gd `_movement_*`).
## Geometry comes from the native BoxShape3D size: no non-uniform node scale.

const GROUP := &"one_way_platforms"

var _passing := {}

func _ready() -> void:
    add_to_group(GROUP)

## Top surface (world y) of the first BoxShape3D of `body`, or its origin if none.
static func box_top(body: Node3D) -> float:
    var shape_node := box_shape_node(body)
    if shape_node == null:
        return body.global_position.y
    var box := shape_node.shape as BoxShape3D
    return (shape_node.global_transform * Vector3(0.0, box.size.y * 0.5, 0.0)).y

## Half width along x (world units) of the first BoxShape3D of `body`.
static func box_half_width(body: Node3D) -> float:
    var shape_node := box_shape_node(body)
    if shape_node == null:
        return 0.0
    var box := shape_node.shape as BoxShape3D
    var left := shape_node.global_transform * Vector3(-box.size.x * 0.5, 0.0, 0.0)
    var right := shape_node.global_transform * Vector3(box.size.x * 0.5, 0.0, 0.0)
    return absf(right.x - left.x) * 0.5

## Horizontal centre (world x) of the first BoxShape3D of `body`.
static func box_center_x(body: Node3D) -> float:
    var shape_node := box_shape_node(body)
    return body.global_position.x if shape_node == null else shape_node.global_position.x

static func box_shape_node(body: Node) -> CollisionShape3D:
    for child in body.get_children():
        if child is CollisionShape3D and child.shape is BoxShape3D:
            return child
    return null

func surface_top() -> float:
    return box_top(self)

func surface_half_width() -> float:
    return box_half_width(self)

## Lets `body` pass through (true) or collide with (false) this platform.
## Server calls are only made when the state changes.
func set_pass_through(body: PhysicsBody3D, enabled: bool) -> void:
    var id := body.get_instance_id()
    if bool(_passing.get(id, false)) == enabled:
        return
    if enabled:
        add_collision_exception_with(body)
    else:
        remove_collision_exception_with(body)
    _passing[id] = enabled

func is_passing(body: PhysicsBody3D) -> bool:
    return bool(_passing.get(body.get_instance_id(), false))
