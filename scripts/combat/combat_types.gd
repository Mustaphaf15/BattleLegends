extends RefCounted
## S2 combat contract (docs/architecture/COMBAT_CONTRACT.md): shared constants.
## Loaded by preload; frozen during S2 (changes go through the orchestrator).

## Outcome of one hit, decided by the defender (guard first, then the body).
enum Result {
    HIT,       ## damage + hitstun applied
    BLOCKED,   ## guarded: chip damage (special only) + blockstun
    PARRIED,   ## parried: no damage, attacker is Parry-Stunned
    ARMORED,   ## absorbed by super armor: damage, no hitstun
    IGNORED,   ## no effect (KO, round over, invulnerable, already hit by this activation)
}

const TICK_RATE := 60
## Hurtbox in the fighter's XY plane, relative to the feet (COMBAT_SPEC §5).
const HURTBOX_SIZE := Vector2(0.9, 1.9)
const HURTBOX_CENTER_Y := 0.95
## Upper bound of one hitstop (ticks), whatever the hit asks for.
const MAX_HITSTOP := 30

static func seconds_to_ticks(seconds: float) -> int:
    return maxi(int(round(seconds * TICK_RATE)), 0)

static func result_name(result: int) -> String:
    return Result.keys()[result] if result >= 0 and result < Result.size() else "?"
