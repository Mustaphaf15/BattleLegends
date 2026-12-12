extends Resource
class_name AttackData
## S2 combat contract: data of one attack or special hit (COMBAT_SPEC §5–§9).
## Frame counts are integer ticks at 60 Hz. Shared .tres instances are read-only.
## Code loads this script by preload; class_name only serves the inspector.

@export var id: StringName = &"attack"
@export_group("Frames")
@export var startup := 6
@export var active := 3
@export var recovery := 12
## Extra lag when an aerial attack lands before its recovery ends.
@export var landing_lag := 0
@export_group("Hit")
@export var damage := 5
@export var hitstun := 16
@export var blockstun := 10
@export var hitstop := 4
## Knockback velocity on hit, x along the attacker's facing (m/s).
@export var knockback := Vector2(2.0, 0.0)
## Fraction of damage taken through a guard (0 for normals, 0.15 for specials).
@export_range(0.0, 1.0) var chip_ratio := 0.0
@export var is_special := false
@export var is_projectile := false
@export_group("Hitbox")
## Centre and size in the XY plane, relative to the feet, x along the facing.
@export var hitbox_center := Vector2(0.85, 1.2)
@export var hitbox_size := Vector2(0.9, 0.6)
@export_group("Combo")
## Attacks this one can be cancelled into, during the first cancel_window recovery ticks,
## only after it hit or was blocked.
@export var cancel_into: Array[StringName] = []
@export var cancel_window := 10

func total_ticks() -> int:
    return startup + active + recovery
