extends RefCounted
## S2 combat contract: hit detection in the 2.5D plane (XY), deterministic and
## evaluated in the same tick (no Area3D overlap lag). COMBAT_SPEC §5: a hitbox only
## hits when it really overlaps the hurtbox in X AND Y.

const CombatTypes = preload("res://scripts/combat/combat_types.gd")

static func hurtbox(fighter: Node3D) -> Rect2:
    var p := fighter.global_position
    var size := CombatTypes.HURTBOX_SIZE
    return Rect2(Vector2(p.x - size.x * 0.5, p.y + CombatTypes.HURTBOX_CENTER_Y - size.y * 0.5), size)

## Hitbox of `attack` placed at `origin` (feet of the attacker or projectile centre).
static func hitbox(origin: Vector3, facing: float, center: Vector2, size: Vector2) -> Rect2:
    var c := Vector2(origin.x + center.x * signf(facing if facing != 0.0 else 1.0), origin.y + center.y)
    return Rect2(c - size * 0.5, size)

static func attack_hitbox(attacker: Node3D, attack: Resource, facing: float) -> Rect2:
    return hitbox(attacker.global_position, facing, attack.hitbox_center, attack.hitbox_size)

static func overlaps(box: Rect2, target: Node3D) -> bool:
    return box.intersects(hurtbox(target))
