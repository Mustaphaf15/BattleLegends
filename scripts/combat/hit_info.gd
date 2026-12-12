extends RefCounted
## S2 combat contract: one hit in flight, built by the attacker, resolved by the defender.
## Every component reads and may adjust it before resolution (see COMBAT_CONTRACT.md §3).

const AttackData = preload("res://scripts/combat/attack_data.gd")

var attacker: Node          ## attacking fighter (façade), may be null for stage hazards
var attack: AttackData      ## source data (never modified)
var source: Node            ## hitbox owner: the attacker or a projectile
var defender: Node          ## set by deliver_hit() before modify_outgoing()
var combo_index := 0        ## position in the attacker's chain (1 = first hit), set by #8
var is_finisher := false    ## last hit of a chain that ejects (Perfect Punish 4th hit, #9)
var damage := 0
var hitstun := 0            ## ticks
var blockstun := 0          ## ticks
var hitstop := 0            ## ticks, applied to both fighters
var knockback := Vector2.ZERO  ## world-space velocity (x already oriented)
var direction := 1.0        ## +1 / -1: side the hit pushes towards
var chip_ratio := 0.0
var is_special := false
var is_projectile := false
var tick := 0               ## Engine.get_physics_frames() when the hit was delivered
var result := -1            ## CombatTypes.Result once resolved

static func from_attack(attack_data: AttackData, attacker_node: Node, facing: float, source_node: Node = null) -> RefCounted:
    var hit = load("res://scripts/combat/hit_info.gd").new()
    hit.attacker = attacker_node
    hit.attack = attack_data
    hit.source = source_node if source_node != null else attacker_node
    hit.damage = attack_data.damage
    hit.hitstun = attack_data.hitstun
    hit.blockstun = attack_data.blockstun
    hit.hitstop = attack_data.hitstop
    hit.direction = signf(facing) if facing != 0.0 else 1.0
    hit.knockback = Vector2(attack_data.knockback.x * hit.direction, attack_data.knockback.y)
    hit.chip_ratio = attack_data.chip_ratio
    hit.is_special = attack_data.is_special
    hit.is_projectile = attack_data.is_projectile
    hit.tick = Engine.get_physics_frames()
    return hit
