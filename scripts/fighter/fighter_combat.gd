extends Node
## FighterCombat (issue #7, M3) : attaque (X), spécial provisoire (Y), garde (B),
## windup, cooldown, vie, stun, KO et pose d'action. Extrait tel quel de fighter_3d.gd.
## Refactorisation pure (D5) : timers en secondes flottantes, comme avant ; le passage
## aux ticks entiers est prévu dans #8.
## Le corps est le parent (façade fighter_3d.gd), qui relaie les signaux sous les mêmes
## noms. Pas de _physics_process : la façade appelle tick_timers() puis apply().

const FighterInput = preload("res://scripts/input/fighter_input.gd")
const CombatTypes = preload("res://scripts/combat/combat_types.gd")
const AttackData = preload("res://scripts/combat/attack_data.gd")
const HitInfo = preload("res://scripts/combat/hit_info.gd")
const FighterGuardScript = preload("res://scripts/fighter/fighter_guard.gd")
const FighterSpecialsScript = preload("res://scripts/fighter/fighter_specials.gd")

signal attack_started(fighter)
signal special_started(fighter)
signal defeated(fighter)
## Coup encaissé (avant le KO éventuel) : la façade en déduit le recul du Motor.
signal hit_received(fighter, damage: int, direction: float)
signal health_changed(fighter, health: int)
## S2 contract: emitted by the DEFENDER's combat once a hit is resolved (hit.result set).
signal hit_resolved(fighter, hit)

var health := 100
var defeated_state := false
var stun_time := 0.0
var attack_cooldown := 0.0
var attack_windup := 0.0
var attack_pending := false
var action_state := ""
var action_time := 0.0
## Hitstop (S2 contract): while > 0 the façade freezes this fighter for that many ticks.
var hitstop_ticks := 0

## Garde (#9) et spéciaux (#10) : composants enfants « Guard » et « Specials ».
var guard: FighterGuardScript:
    get:
        if _guard == null:
            _guard = get_node_or_null(^"Guard")
            if _guard == null:
                _guard = FighterGuardScript.new()
                _guard.name = "Guard"
                add_child(_guard)
        return _guard
var _guard: FighterGuardScript
var specials: FighterSpecialsScript:
    get:
        if _specials == null:
            _specials = get_node_or_null(^"Specials")
            if _specials == null:
                _specials = FighterSpecialsScript.new()
                _specials.name = "Specials"
                add_child(_specials)
        return _specials
var _specials: FighterSpecialsScript
var _legacy_attack: AttackData

var body: CharacterBody3D:
    get: return get_parent() as CharacterBody3D

## Timers du début de tick : cooldown, stun, puis résolution différée du coup.
func tick_timers(delta: float) -> void:
    attack_cooldown = maxf(attack_cooldown - delta, 0.0)
    stun_time = maxf(stun_time - delta, 0.0)
    specials.tick(delta)
    if attack_pending:
        attack_windup = maxf(attack_windup - delta, 0.0)
        if attack_windup <= 0.0:
            attack_pending = false
            resolve_attack()

func can_act() -> bool:
    return body.match_active and not defeated_state and stun_time <= 0.0

## COMBAT domain (#6 wiring now, #8 #9 #10 later): attack, special, guard.
## Order (S2 contract): guard.tick -> guard.blocks_actions -> X -> Y.
func apply(intent: FighterInput.Frame) -> void:
    guard.tick(intent)
    if guard.blocks_actions():
        return
    if intent.is_pressed(FighterInput.ATTACK):
        request_attack()
    if intent.is_pressed(FighterInput.SPECIAL):
        specials.try_start(intent)

func request_attack() -> void:
    var fighter := body
    if guard.blocks_actions() or specials.is_busy():
        return
    if not fighter.match_active or defeated_state or stun_time > 0.0 or action_time > 0.0 or attack_cooldown > 0.0:
        return
    request_pose("Attack", 0.4)
    attack_cooldown = fighter.stats.attack_interval
    attack_windup = fighter.stats.attack_windup
    attack_pending = true
    attack_started.emit(fighter)

## Y without direction (legacy API, tests): delegated to FighterSpecials (#10).
func request_special() -> void:
    specials.try_start(FighterInput.Frame.new())

func request_pose(pose: String, duration: float) -> void:
    if pose in ["Attack", "Block", "Parry", "Hit", "KO"]:
        action_state = pose
        action_time = maxf(duration, 0.01)

## Fait expirer la pose d'action (appelé par la façade avant le choix d'animation).
func advance_action(delta: float) -> void:
    action_time = maxf(action_time - delta, 0.0)
    if action_time <= 0.0:
        action_state = ""

## Legacy API (bot, tests): a plain hit with the fighter's S1 hitstun and recoil.
func receive_hit(damage: int, direction: float) -> void:
    receive_hit_info(_make_legacy_hit(damage, direction, null))

## S2 contract, ATTACKER side: the single entry point for every hit (attacks,
## specials, projectiles). Returns the CombatTypes.Result decided by the defender.
func deliver_hit(target: Node, hit: HitInfo) -> int:
    if not is_instance_valid(target):
        return CombatTypes.Result.IGNORED
    hit.defender = target
    guard.modify_outgoing(hit)
    var result: int = target.combat.receive_hit_info(hit)
    match result:
        CombatTypes.Result.HIT, CombatTypes.Result.BLOCKED, CombatTypes.Result.ARMORED:
            guard.on_hit_landed(hit)
        CombatTypes.Result.PARRIED:
            guard.on_parried(hit)
    # Hitstop: each fighter loses exactly `hitstop` of its own ticks. A projectile
    # does not freeze its shooter.
    if result != CombatTypes.Result.IGNORED and hit.hitstop > 0:
        var stop := mini(hit.hitstop, CombatTypes.MAX_HITSTOP)
        if not hit.is_projectile:
            hitstop_ticks = maxi(hitstop_ticks, stop)
        target.combat.hitstop_ticks = maxi(target.combat.hitstop_ticks, stop)
    return result

## S2 contract, DEFENDER side: guard decides, then the body applies the outcome.
func receive_hit_info(hit: HitInfo) -> int:
    var fighter := body
    var result: int = CombatTypes.Result.IGNORED
    if fighter.match_active and not defeated_state:
        result = guard.resolve_incoming(hit)
    match result:
        CombatTypes.Result.HIT:
            _take_damage(hit, hit.damage, true)
        CombatTypes.Result.ARMORED:
            _take_damage(hit, hit.damage, false)
        CombatTypes.Result.BLOCKED:
            var chip := int(round(hit.damage * hit.chip_ratio))
            if chip > 0:
                _take_damage(hit, chip, false)
    hit.result = result
    hit_resolved.emit(fighter, hit)
    return result

## S2 contract: stun this fighter for `ticks` (Parry-Stunned, Guard-Broken…) with a pose.
## Interrupts a pending attack. Never shortens a longer running stun.
func apply_stun(ticks: int, pose := "Hit") -> void:
    if defeated_state or ticks <= 0:
        return
    stun_time = maxf(stun_time, ticks / float(CombatTypes.TICK_RATE))
    attack_pending = false
    request_pose(pose, stun_time)

func _take_damage(hit: HitInfo, damage: int, stagger: bool) -> void:
    var fighter := body
    health = maxi(health - maxi(damage, 0), 0)
    if stagger:
        attack_pending = false
        guard.on_damaged(hit)
        specials.on_interrupted(hit)
    hit_received.emit(fighter, damage, hit.direction)
    health_changed.emit(fighter, health)
    if health == 0:
        defeated_state = true
        attack_pending = false
        request_pose("KO", 10.0)
        defeated.emit(fighter)
    elif stagger:
        stun_time = hit.hitstun / float(CombatTypes.TICK_RATE)
        request_pose("Hit", stun_time)

## S1 attack as a HitInfo: damage, stats.hitstun, recoil along `direction`, no hitstop.
func _make_legacy_hit(damage: int, direction: float, attacker: Node) -> HitInfo:
    var fighter := body
    if _legacy_attack == null:
        _legacy_attack = AttackData.new()
        _legacy_attack.id = &"legacy"
        _legacy_attack.hitstop = 0
        _legacy_attack.blockstun = 0
    var hit: HitInfo = HitInfo.from_attack(_legacy_attack, attacker, direction)
    hit.damage = damage
    hit.direction = direction  # raw, as in S1 (0 means no recoil)
    hit.hitstun = CombatTypes.seconds_to_ticks(fighter.stats.hitstun)
    hit.hitstop = 0
    hit.knockback = Vector2(direction * fighter.stats.recoil_speed, 0.0)
    return hit

## Baseline distance check; formal hitbox/hurtbox rules arrive in #8 (plan §2.6).
func resolve_attack() -> void:
    var fighter := body
    var opponent: CharacterBody3D = fighter.opponent
    if not is_instance_valid(opponent) or opponent.defeated_state:
        return
    var gap: Vector3 = opponent.global_position - fighter.global_position
    if absf(gap.x) <= 1.7 and absf(gap.y) <= 0.9 and gap.x * fighter.facing >= -0.15:
        var hit := _make_legacy_hit(fighter.stats.attack_damage, fighter.facing, fighter)
        # The recoil uses the defender's stats, as in S1.
        hit.knockback = Vector2(fighter.facing * opponent.stats.recoil_speed, 0.0)
        hit.hitstun = CombatTypes.seconds_to_ticks(opponent.stats.hitstun)
        deliver_hit(opponent, hit)

func reset() -> void:
    health = body.stats.max_health
    defeated_state = false
    stun_time = 0.0
    attack_cooldown = 0.0
    attack_windup = 0.0
    attack_pending = false
    action_state = ""
    action_time = 0.0
    hitstop_ticks = 0
    guard.reset()
    specials.reset()
    health_changed.emit(body, health)
