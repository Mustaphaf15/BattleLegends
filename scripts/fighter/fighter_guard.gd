extends Node
## FighterGuard — owned by #9 (guard, parry, Perfect Punish). S2 combat contract
## (docs/architecture/COMBAT_CONTRACT.md). This is the contract STUB: it keeps the S1
## behaviour (B held = Block pose only, every hit lands). #9 replaces the bodies,
## never the signatures.
## Called by FighterCombat only, in this order each tick: tick(intent), then
## blocks_actions(). Defender side: resolve_incoming(hit). Attacker side:
## modify_outgoing(hit) before delivery, then on_hit_landed(hit) or on_parried(hit).

const FighterInput = preload("res://scripts/input/fighter_input.gd")
const CombatTypes = preload("res://scripts/combat/combat_types.gd")

var combat: Node:
    get: return get_parent()

## Per-tick update with this tick's intent (empty frame when the fighter cannot act).
func tick(intent: FighterInput.Frame) -> void:
    # S1 placeholder: refresh a short Block pose while B stays down.
    if intent.is_held(FighterInput.GUARD) and (combat.action_state == "" or combat.action_state == "Block"):
        combat.request_pose("Block", 0.1)

## True while guarding/parrying/guard-broken: X and Y are ignored this tick.
func blocks_actions() -> bool:
    return false

func is_guarding() -> bool:
    return false

## Defender side: decide the outcome of an incoming hit. May adjust hit (e.g. parry
## hitstop 8). Must return a CombatTypes.Result; never applies damage itself.
func resolve_incoming(_hit: RefCounted) -> int:
    return CombatTypes.Result.HIT

## Attacker side, before delivery: e.g. Perfect Punish multiplier on the 4th hit.
func modify_outgoing(_hit: RefCounted) -> void:
    pass

## Attacker side, after the defender resolved HIT / BLOCKED / ARMORED.
func on_hit_landed(_hit: RefCounted) -> void:
    pass

## Attacker side: this fighter's hit was parried (enter Parry-Stunned).
func on_parried(_hit: RefCounted) -> void:
    pass

## Defender side: this fighter took a staggering HIT (cancel guard/parry state).
func on_damaged(_hit: RefCounted) -> void:
    pass

func reset() -> void:
    pass
