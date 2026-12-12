extends Node
## FighterCombat (issue #7, M3) : attaque (X), spécial provisoire (Y), garde (B),
## windup, cooldown, vie, stun, KO et pose d'action. Extrait tel quel de fighter_3d.gd.
## Refactorisation pure (D5) : timers en secondes flottantes, comme avant ; le passage
## aux ticks entiers est prévu dans #8.
## Le corps est le parent (façade fighter_3d.gd), qui relaie les signaux sous les mêmes
## noms. Pas de _physics_process : la façade appelle tick_timers() puis apply().

const FighterInput = preload("res://scripts/input/fighter_input.gd")

signal attack_started(fighter)
signal special_started(fighter)
signal defeated(fighter)
## Coup encaissé (avant le KO éventuel) : la façade en déduit le recul du Motor.
signal hit_received(fighter, damage: int, direction: float)
signal health_changed(fighter, health: int)

var health := 100
var defeated_state := false
var stun_time := 0.0
var attack_cooldown := 0.0
var attack_windup := 0.0
var attack_pending := false
var action_state := ""
var action_time := 0.0

var body: CharacterBody3D:
    get: return get_parent() as CharacterBody3D

## Timers du début de tick : cooldown, stun, puis résolution différée du coup.
func tick_timers(delta: float) -> void:
    attack_cooldown = maxf(attack_cooldown - delta, 0.0)
    stun_time = maxf(stun_time - delta, 0.0)
    if attack_pending:
        attack_windup = maxf(attack_windup - delta, 0.0)
        if attack_windup <= 0.0:
            attack_pending = false
            resolve_attack()

func can_act() -> bool:
    return body.match_active and not defeated_state and stun_time <= 0.0

## COMBAT domain (#6 wiring now, #8 #9 #10 later): attack, special, guard.
func apply(intent: FighterInput.Frame) -> void:
    if intent.is_pressed(FighterInput.ATTACK):
        request_attack()
    if intent.is_pressed(FighterInput.SPECIAL):
        request_special()
    # Guard is held: refresh a short Block pose while B stays down (real guard in #9).
    if intent.is_held(FighterInput.GUARD) and (action_state == "" or action_state == "Block"):
        request_pose("Block", 0.1)

func request_attack() -> void:
    var fighter := body
    if not fighter.match_active or defeated_state or stun_time > 0.0 or action_time > 0.0 or attack_cooldown > 0.0:
        return
    request_pose("Attack", 0.4)
    attack_cooldown = fighter.stats.attack_interval
    attack_windup = fighter.stats.attack_windup
    attack_pending = true
    attack_started.emit(fighter)

## Temporary S1 special (Y): visual placeholder only. Real specials arrive in #10.
func request_special() -> void:
    var fighter := body
    if not fighter.match_active or defeated_state or stun_time > 0.0 or action_time > 0.0:
        return
    request_pose("Parry", 0.4)
    special_started.emit(fighter)

func request_pose(pose: String, duration: float) -> void:
    if pose in ["Attack", "Block", "Parry", "Hit", "KO"]:
        action_state = pose
        action_time = maxf(duration, 0.01)

## Fait expirer la pose d'action (appelé par la façade avant le choix d'animation).
func advance_action(delta: float) -> void:
    action_time = maxf(action_time - delta, 0.0)
    if action_time <= 0.0:
        action_state = ""

func receive_hit(damage: int, direction: float) -> void:
    var fighter := body
    if not fighter.match_active or defeated_state:
        return
    health = maxi(health - maxi(damage, 0), 0)
    attack_pending = false
    hit_received.emit(fighter, damage, direction)
    health_changed.emit(fighter, health)
    if health == 0:
        defeated_state = true
        request_pose("KO", 10.0)
        defeated.emit(fighter)
    else:
        stun_time = fighter.stats.hitstun
        request_pose("Hit", stun_time)

## Baseline distance check; formal hitbox/hurtbox rules arrive in #8 (plan §2.6).
func resolve_attack() -> void:
    var fighter := body
    var opponent: CharacterBody3D = fighter.opponent
    if not is_instance_valid(opponent) or opponent.defeated_state:
        return
    var gap: Vector3 = opponent.global_position - fighter.global_position
    if absf(gap.x) <= 1.7 and absf(gap.y) <= 0.9 and gap.x * fighter.facing >= -0.15:
        opponent.receive_hit(fighter.stats.attack_damage, fighter.facing)

func reset() -> void:
    health = body.stats.max_health
    defeated_state = false
    stun_time = 0.0
    attack_cooldown = 0.0
    attack_windup = 0.0
    attack_pending = false
    action_state = ""
    action_time = 0.0
    health_changed.emit(body, health)
