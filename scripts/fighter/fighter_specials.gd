extends Node
## FighterSpecials — owned by #10 (Y specials, cooldowns, projectiles). S2 combat
## contract (docs/architecture/COMBAT_CONTRACT.md). This is the contract STUB: it keeps
## the S1 placeholder (Y = Parry pose + special_started). #10 replaces the bodies,
## never the signatures.
## Hits go through combat.deliver_hit(target, hit) like any attack; movement goes
## through body.motor.launch(velocity, lock_ticks).

const FighterInput = preload("res://scripts/input/fighter_input.gd")

var combat: Node:
    get: return get_parent()

## Y pressed this tick (intent.move gives the direction). Returns true if a special starts.
func try_start(_intent: FighterInput.Frame) -> bool:
    var fighter: Node = combat.body
    if not fighter.match_active or combat.defeated_state or combat.stun_time > 0.0 or combat.action_time > 0.0:
        return false
    combat.request_pose("Parry", 0.4)
    combat.special_started.emit(fighter)
    return true

## Per-tick timers (cooldowns, active special), called before the intent is applied.
func tick(_delta: float) -> void:
    pass

## True while a special owns the fighter (X and other specials are refused).
func is_busy() -> bool:
    return false

## This fighter took a staggering HIT: cancel the active special (dash, spawn…).
## Projectiles already in flight stay alive (they belong to the stage).
func on_interrupted(_hit: RefCounted) -> void:
    pass

func reset() -> void:
    pass
