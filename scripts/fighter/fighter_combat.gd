extends Node
## FighterCombat (issue #7 M3, issue #8) : attaques normales et combos, vie, stun, KO,
## pose d'action ; possède les composants Guard (#9) et Specials (#10).
## Contrat : docs/architecture/COMBAT_CONTRACT.md. Spécification : COMBAT_SPEC §4–§7.
##
## #8 — machine d'états d'action en ticks entiers (60 Hz, D5) :
##   Startup → Active → Recovery (→ Landing-Lag pour un X aérien qui atterrit).
## - Coups (FighterStats, groupe « Attacks ») : X1-X2-X3 au sol, Haut+X, Bas+X, X aérien.
## - Détection : HitGeometry dans le plan XY (hauteur comprise) à chaque frame active ;
##   une cible est touchée au plus une fois par activation ; tout passe par deliver_hit.
## - Annulation vers AttackData.cancel_into pendant les cancel_window premières frames
##   de recovery, seulement si le coup a touché ou a été gardé. Tampon X : 6 ticks.
## - Facing verrouillé de la startup à la fin des frames actives.
## - Anti-infini : hitstun decay (−2 f par coup consécutif, plancher 8 f) et protection
##   anti-reprise après un finisher (X3) jusqu'à 10 ticks actionnables.
## Le corps est le parent (façade fighter_3d.gd), qui relaie les signaux sous les mêmes
## noms. Pas de _physics_process : la façade appelle tick_timers() puis apply().

const FighterInput = preload("res://scripts/input/fighter_input.gd")
const CombatTypes = preload("res://scripts/combat/combat_types.gd")
const AttackData = preload("res://scripts/combat/attack_data.gd")
const HitInfo = preload("res://scripts/combat/hit_info.gd")
const HitGeometry = preload("res://scripts/combat/hit_geometry.gd")
const FighterGuardScript = preload("res://scripts/fighter/fighter_guard.gd")
const FighterSpecialsScript = preload("res://scripts/fighter/fighter_specials.gd")

## Phase d'action (attack_phase()).
enum Phase { NONE, STARTUP, ACTIVE, RECOVERY, LANDING_LAG }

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
## Modes (#14) : règles du match (MatchRules), posées par l'arène (MatchController).
## null = comportement d'avant #14 (PV, recul fixe). En Smash (`match_rules.is_smash()`),
## les dégâts font monter `damage_percent` au lieu de baisser `health`, et un coup qui
## touche éjecte selon le pourcentage (voir _smash_launch, docs/design/MODES.md).
var match_rules: Resource
## Smash : pourcentage de dégâts (0 à match_rules.max_percent).
var damage_percent := 0
## Intangibilité (#48, contrat §3) : tant que > 0, le combattant reste jouable mais tout
## coup reçu est IGNORED. Décomptée en ticks propres (pas pendant le hitstop) ; s'arrête
## dès qu'il lance une attaque ou un spécial. Voir set_intangible_ticks().
var intangible_ticks := 0
## Hitstop (S2 contract): while > 0 the façade freezes this fighter for that many ticks.
var hitstop_ticks := 0

## Stun (hitstun, Parry-Stunned…) en ticks.
## - Hitstun d'un coup : la cible reste inactive pendant exactement `hitstun` de ses
##   propres ticks après le coup (le premier tick qui suit ne décrémente pas), quel que
##   soit l'ordre de traitement ; c'est la base de l'avantage de frame de la spec §6.
## - apply_stun() et le proxy stun_time : libre au N-ième tick propre (sémantique S1/#9).
var stun_ticks := 0
var _stun_fresh := false
## Proxy historique en secondes (façade, tests, composants).
var stun_time: float:
    get: return stun_ticks / float(CombatTypes.TICK_RATE)
    set(value):
        stun_ticks = CombatTypes.seconds_to_ticks(value)
        _stun_fresh = false

## Pose d'action (Attack, Block, Parry, Hit, KO), en ticks.
var action_state := ""
var action_ticks := 0
var action_time: float:
    get: return action_ticks / float(CombatTypes.TICK_RATE)
    set(value): action_ticks = _pose_ticks(value) if value > 0.0 else 0

## Attaque en cours (null au repos) et compteur de ticks depuis son début (0 = tick
## de la pression). Phases : [0, startup) startup, [startup, startup+active) active,
## puis recovery jusqu'à total_ticks().
var current_attack: AttackData
var attack_tick := 0
## Rang du coup dans la chaîne (1 = premier coup), recopié dans hit.combo_index.
var combo_index := 0
## Ticks de landing lag restants (X aérien qui atterrit).
var landing_lag_ticks := 0
## Anti-reprise : posé par un finisher (X3) sur la cible touchée ; les normaux au sol
## l'ignorent tant qu'elle n'a pas eu combo_reset_actionable_ticks ticks actionnables.
var chain_protected := false
## Coups consécutifs encaissés sans retour au neutre (hitstun decay).
var combo_hits_taken := 0
## Ticks actionnables consécutifs juste avant le dernier coup encaissé (mesure BAL-05).
var actionable_before_last_hit := 0
var _actionable_streak := 0
var _attack_facing := 1.0
var _attack_aerial := false
var _attack_connected := false
var _hit_registry: Array = []
var _buffer_age := -1
var _buffer_move := Vector2.ZERO

## Proxys historiques (façade, arène, tests S1), dérivés de l'état en ticks.
## true tant que le coup peut encore toucher (startup ou active, aucune cible touchée) ;
## écrire false annule l'attaque.
var attack_pending: bool:
    get: return is_facing_locked() and _hit_registry.is_empty()
    set(value):
        if not value:
            _cancel_attack()
## Startup restante (s). Lecture seule.
var attack_windup: float:
    get:
        if current_attack == null:
            return 0.0
        return maxi(current_attack.startup - attack_tick, 0) / float(CombatTypes.TICK_RATE)
    set(_value): pass
## Temps (s) avant de redevenir libre (fin de recovery ou de landing lag). Lecture seule.
var attack_cooldown: float:
    get:
        var left := landing_lag_ticks
        if current_attack != null:
            left += maxi(current_attack.total_ticks() - attack_tick, 0)
        return left / float(CombatTypes.TICK_RATE)
    set(_value): pass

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

## Début de tick (façade) : stun, spéciaux, tampon X, progression de l'attaque et
## détection des frames actives, puis compteur de ticks actionnables.
func tick_timers(delta: float) -> void:
    if _stun_fresh:
        _stun_fresh = false
    elif stun_ticks > 0:
        stun_ticks -= 1
    if intangible_ticks > 0:
        intangible_ticks -= 1
    specials.tick(delta)
    if _buffer_age >= 0:
        _buffer_age += 1
        if _buffer_age > body.stats.attack_buffer_ticks:
            _buffer_age = -1
    _advance_attack()
    if can_act():
        _actionable_streak += 1
        if _actionable_streak >= body.stats.combo_reset_actionable_ticks:
            combo_hits_taken = 0
            chain_protected = false
    else:
        _actionable_streak = 0

func can_act() -> bool:
    return body.match_active and not defeated_state and stun_ticks <= 0

## COMBAT domain. Order (S2 contract): guard.tick -> guard.blocks_actions -> X -> Y.
func apply(intent: FighterInput.Frame) -> void:
    guard.tick(intent)
    if guard.blocks_actions():
        return
    # The AI (or anything else) may have turned the fighter: the lock wins.
    if is_facing_locked():
        body.facing = _attack_facing
    if intent.is_pressed(FighterInput.ATTACK):
        _press_attack(intent.move)
    else:
        _try_buffered()
    if intent.is_pressed(FighterInput.SPECIAL) and not is_attacking():
        specials.try_start(intent)
    # Agir met fin à l'intangibilité (spec §4 : « 90 f ou action ») : pas d'attaque gratuite.
    if intangible_ticks > 0 and (is_attacking() or specials.is_busy()):
        intangible_ticks = 0

## API héritée (bot, tests, façade) : X neutre, immédiat si possible, sinon mis en tampon.
func request_attack() -> void:
    _press_attack(Vector2.ZERO)

## Y without direction (legacy API, tests): delegated to FighterSpecials (#10).
func request_special() -> void:
    specials.try_start(FighterInput.Frame.new())

## true pendant une attaque normale (startup, active, recovery) ou son landing lag.
func is_attacking() -> bool:
    return current_attack != null or landing_lag_ticks > 0

## true de la startup à la fin des frames actives : le facing ne change pas.
func is_facing_locked() -> bool:
    return current_attack != null and attack_tick < current_attack.startup + current_attack.active

func attack_phase() -> int:
    if landing_lag_ticks > 0:
        return Phase.LANDING_LAG
    if current_attack == null:
        return Phase.NONE
    if attack_tick < current_attack.startup:
        return Phase.STARTUP
    if attack_tick < current_attack.startup + current_attack.active:
        return Phase.ACTIVE
    return Phase.RECOVERY

func request_pose(pose: String, duration: float) -> void:
    if pose in ["Attack", "Block", "Parry", "Hit", "KO"]:
        _set_pose(pose, _pose_ticks(duration))

## Fait expirer la pose d'action : `delta` converti en ticks (1 tick par tick de jeu,
## 0 pendant le hitstop ; advance_action(action_time) l'efface d'un coup).
func advance_action(delta: float) -> void:
    if delta > 0.0 and action_ticks > 0:
        action_ticks = maxi(action_ticks - maxi(ceili(delta * CombatTypes.TICK_RATE - 0.001), 1), 0)
    if action_ticks <= 0:
        action_state = ""

## Efface la pose d'action (#9 : fin de la pose Block).
func clear_pose() -> void:
    action_state = ""
    action_ticks = 0

## true pendant la startup, l'active ou la recovery d'une attaque normale.
func is_busy() -> bool:
    return current_attack != null

## Une nouvelle action (X, Y, garde) peut démarrer : match actif, pas KO, pas étourdi,
## aucune attaque, landing lag, spécial ni pose d'action en cours.
func can_start_action() -> bool:
    return can_act() and not is_attacking() and not specials.is_busy() \
            and (action_ticks <= 0 or action_state == "")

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
    if fighter.match_active and not defeated_state and intangible_ticks <= 0:
        # Hitstun decay (hors API héritée sans attaquant) : −2 f par coup consécutif,
        # appliqué AVANT la garde, qui garde le dernier mot (Parry-Stunned de #9).
        if hit.attacker != null:
            var floor_ticks := mini(hit.hitstun, fighter.stats.hitstun_decay_min_ticks)
            hit.hitstun = maxi(hit.hitstun - fighter.stats.hitstun_decay_ticks * combo_hits_taken, floor_ticks)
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
    var launch := Vector2.ZERO
    var lock := 0
    if result == CombatTypes.Result.HIT and _is_smash() and not defeated_state:
        launch = _smash_launch(hit)
        if launch != Vector2.ZERO:
            lock = match_rules.launch_lock_ticks(launch.length())
            hit.knockback = launch
    hit.result = result
    hit_resolved.emit(fighter, hit)
    # Smash : la façade a appliqué hit.knockback (recul + launch sans verrou) ; l'éjection
    # tient sa vitesse horizontale `lock` ticks (Motor.launch, contrat §5).
    if lock > 0:
        fighter.motor.launch(launch, lock)
    return result

## Contrat (#48) : rend le combattant intouchable `ticks` ticks (deliver_hit -> IGNORED),
## sans lui retirer la main. Ne raccourcit jamais une intangibilité plus longue. Utilisé
## au lâcher de Luna et à la réapparition (modes). S'arrête quand il attaque.
func set_intangible_ticks(ticks: int) -> void:
    intangible_ticks = maxi(intangible_ticks, maxi(ticks, 0))

func is_intangible() -> bool:
    return intangible_ticks > 0

## Règle de mode (#14) : dégâts hors coup (pénalité de chute en Survival). Ni garde, ni
## hitstun, ni recul ; KO si les PV tombent à 0.
func apply_environment_damage(amount: int) -> void:
    if defeated_state or amount <= 0:
        return
    health = maxi(health - amount, 0)
    health_changed.emit(body, health)
    if health == 0:
        knock_out()

## Règle de mode (#14) : KO immédiat (dernière vie perdue en Smash, PV à 0).
func knock_out() -> void:
    if defeated_state:
        return
    defeated_state = true
    intangible_ticks = 0
    _cancel_attack()
    request_pose("KO", 10.0)
    defeated.emit(body)

func _is_smash() -> bool:
    return match_rules != null and match_rules.is_smash()

## Smash : vitesse d'éjection (MatchRules.launch_speed) orientée par le coup ; un coup
## horizontal part à `launch_angle_deg`. Vector2.ZERO sous `launch_min_speed`.
func _smash_launch(hit: HitInfo) -> Vector2:
    var rules: Resource = match_rules
    var base := hit.knockback.length()
    var speed: float = rules.launch_speed(base, float(hit.damage), float(damage_percent), rules.weight_of(body.stats.id))
    if speed < rules.launch_min_speed:
        return Vector2.ZERO
    var angle := deg_to_rad(rules.launch_angle_deg)
    if hit.knockback.y > 0.0:
        angle = atan2(hit.knockback.y, absf(hit.knockback.x))
    var side := signf(hit.direction) if hit.direction != 0.0 else 1.0
    return Vector2(cos(angle) * speed * side, sin(angle) * speed)

## S2 contract: stun this fighter for `ticks` (Parry-Stunned, Guard-Broken…) with a pose.
## Interrupts the current attack. Never shortens a longer running stun.
func apply_stun(ticks: int, pose := "Hit") -> void:
    if defeated_state or ticks <= 0:
        return
    # Sémantique S1/#9 : le combattant redevient libre à son `ticks`-ième tick propre
    # (pas de tick « frais », contrairement au hitstun d'un coup).
    if ticks > stun_ticks:
        stun_ticks = ticks
        _stun_fresh = false
    _cancel_attack()
    _set_pose(pose, stun_ticks)

## Anti-infini (posé par l'attaquant après un finisher qui a touché).
func protect_from_chain() -> void:
    chain_protected = true
    _actionable_streak = 0

## API héritée (alias façade `_resolve_attack`, test_bot) : évalue tout de suite la
## hitbox du coup en cours, ou celle de X1 si aucun coup n'est en cours. Remplace le
## test de distance S1 par la géométrie (HitGeometry, hauteur comprise).
func resolve_attack() -> void:
    if current_attack != null:
        _detect_hits()
        return
    var attack: AttackData = body.stats.attack_x1
    var target := _target()
    if target == null or not HitGeometry.overlaps(HitGeometry.attack_hitbox(body, attack, body.facing), target):
        return
    var hit: HitInfo = HitInfo.from_attack(attack, body, body.facing)
    hit.combo_index = 1
    deliver_hit(target, hit)

func reset() -> void:
    health = body.stats.max_health
    defeated_state = false
    damage_percent = 0
    intangible_ticks = 0
    stun_ticks = 0
    _stun_fresh = false
    action_state = ""
    action_ticks = 0
    hitstop_ticks = 0
    _cancel_attack()
    combo_index = 0
    chain_protected = false
    combo_hits_taken = 0
    _actionable_streak = 0
    guard.reset()
    specials.reset()
    health_changed.emit(body, health)

# --- Machine d'états d'attaque -------------------------------------------------------

func _advance_attack() -> void:
    if landing_lag_ticks > 0:
        landing_lag_ticks -= 1
        return
    var attack := current_attack
    if attack == null:
        return
    attack_tick += 1
    # Aerial attack touching the ground: the rest is replaced by its landing lag.
    if _attack_aerial and body.is_on_floor():
        _cancel_attack(false)
        if attack.landing_lag > 0:
            landing_lag_ticks = attack.landing_lag
            _set_pose("Attack", attack.landing_lag)
        return
    if attack_tick >= attack.total_ticks():
        _cancel_attack(false)
        return
    if is_facing_locked():
        body.facing = _attack_facing
    if attack_phase() == Phase.ACTIVE:
        _detect_hits()

## X pressé (entrée ou API héritée) : mémorisé dans le tampon, exécuté dès que possible.
func _press_attack(move: Vector2) -> void:
    if not _may_act():
        return
    _buffer_age = 0
    _buffer_move = move
    _try_buffered()

func _try_buffered() -> bool:
    if _buffer_age < 0 or not _may_act():
        return false
    var next := _next_attack(_buffer_move)
    if next.is_empty():
        return false
    _buffer_age = -1
    _start_attack(next[0], next[1], _buffer_move)
    return true

func _may_act() -> bool:
    return can_act() and not guard.blocks_actions() and not specials.is_busy()

## [AttackData, enchaîné] pour une pression X avec `move`, ou [] si refusée maintenant.
func _next_attack(move: Vector2) -> Array:
    if landing_lag_ticks > 0:
        return []
    # Another action pose (Block, Parry, Hit, KO) still owns the fighter.
    if action_ticks > 0 and action_state != "Attack":
        return []
    var stats: Resource = body.stats
    var airborne := not body.is_on_floor()
    if current_attack == null:
        return [_attack_for(move, airborne), false]
    # Cancel: first cancel_window recovery ticks, only after a hit or a block.
    var recovery_tick := attack_tick - (current_attack.startup + current_attack.active)
    if recovery_tick < 0 or recovery_tick >= current_attack.cancel_window or not _attack_connected:
        return []
    if current_attack.cancel_into.is_empty() or airborne or _attack_aerial:
        return []
    var candidate: AttackData = _attack_for(move, false)
    if candidate == stats.attack_x1:
        candidate = _attack_by_id(current_attack.cancel_into[0])
    if candidate == null or not current_attack.cancel_into.has(candidate.id):
        return []
    return [candidate, true]

func _attack_for(move: Vector2, airborne: bool) -> AttackData:
    var stats: Resource = body.stats
    if airborne:
        return stats.attack_air
    var threshold: float = stats.attack_direction_threshold
    if move.y >= threshold and move.y > absf(move.x):
        return stats.attack_up
    if move.y <= -threshold and -move.y > absf(move.x):
        return stats.attack_down
    return stats.attack_x1

func _attack_by_id(id: StringName) -> AttackData:
    var stats: Resource = body.stats
    for attack in [stats.attack_x1, stats.attack_x2, stats.attack_x3, stats.attack_up, stats.attack_down, stats.attack_air]:
        if attack != null and attack.id == id:
            return attack
    return null

func _start_attack(attack: AttackData, chained: bool, move: Vector2) -> void:
    var fighter := body
    combo_index = combo_index + 1 if chained else 1
    # Agir met fin à la protection anti-reprise : un combattant protégé qui attaque
    # redevient touchable (sinon il contre-attaque sans aucun risque, retour téléphone).
    chain_protected = false
    current_attack = attack
    attack_tick = 0
    _attack_aerial = not fighter.is_on_floor()
    _attack_connected = false
    _hit_registry.clear()
    # Turning is allowed when the attack starts, then the facing is locked.
    if absf(move.x) >= fighter.stats.attack_direction_threshold:
        fighter.facing = signf(move.x)
    _attack_facing = fighter.facing if fighter.facing != 0.0 else 1.0
    _set_pose("Attack", attack.total_ticks())
    attack_started.emit(fighter)
    if attack_phase() == Phase.ACTIVE:
        _detect_hits()

## Une passe de détection pour le coup en cours (frames actives).
func _detect_hits() -> void:
    var attack := current_attack
    var target := _target()
    if attack == null or target == null or _hit_registry.has(target):
        return
    # Anti-infini : pas de reprise en chaîne au sol d'une cible protégée.
    if not _attack_aerial and target.combat.chain_protected:
        return
    if not HitGeometry.overlaps(HitGeometry.attack_hitbox(body, attack, _attack_facing), target):
        return
    _hit_registry.append(target)
    var rank := combo_index
    var finisher := rank >= 2 and attack.cancel_into.is_empty() and not _attack_aerial
    var hit: HitInfo = HitInfo.from_attack(attack, body, _attack_facing)
    hit.combo_index = rank
    var result := deliver_hit(target, hit)
    match result:
        CombatTypes.Result.HIT, CombatTypes.Result.BLOCKED, CombatTypes.Result.ARMORED:
            if current_attack == attack:
                _attack_connected = true
    if result == CombatTypes.Result.HIT and finisher:
        target.combat.protect_from_chain()

func _target() -> Node3D:
    var opponent: Node3D = body.opponent
    if not is_instance_valid(opponent) or opponent.defeated_state:
        return null
    return opponent

## Fin ou interruption du coup en cours. Une fin normale garde le tampon X ; une
## interruption (coup reçu, stun, KO, reset) le vide.
func _cancel_attack(clear_buffer := true) -> void:
    current_attack = null
    attack_tick = 0
    landing_lag_ticks = 0
    _attack_aerial = false
    _attack_connected = false
    _hit_registry.clear()
    if clear_buffer:
        _buffer_age = -1

func _set_pose(pose: String, ticks: int) -> void:
    action_state = pose
    action_ticks = maxi(ticks, 1)

static func _pose_ticks(seconds: float) -> int:
    return maxi(ceili(seconds * CombatTypes.TICK_RATE - 0.001), 1)

# --- Coups encaissés -----------------------------------------------------------------

func _take_damage(hit: HitInfo, damage: int, stagger: bool) -> void:
    var fighter := body
    if _is_smash():
        # Smash : le pourcentage monte, les PV ne bougent pas (KO = éjection, arène).
        damage_percent = mini(damage_percent + maxi(damage, 0), match_rules.max_percent)
    else:
        health = maxi(health - maxi(damage, 0), 0)
    if stagger:
        _cancel_attack()
        guard.on_damaged(hit)
        specials.on_interrupted(hit)
        combo_hits_taken += 1
        actionable_before_last_hit = _actionable_streak
        _actionable_streak = 0
    hit_received.emit(fighter, damage, hit.direction)
    health_changed.emit(fighter, health)
    if health == 0:
        defeated_state = true
        _cancel_attack()
        request_pose("KO", 10.0)
        defeated.emit(fighter)
    elif stagger:
        stun_ticks = hit.hitstun
        _stun_fresh = stun_ticks > 0
        _set_pose("Hit", stun_ticks)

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
