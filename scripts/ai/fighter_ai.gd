extends Node
## FighterAI (issue #15) : l'IA d'un combattant, source d'entrée &"ai".
## Audit et règles d'équité : docs/design/AI_AUDIT.md ; niveaux : docs/design/AI_LEVELS.md.
##
## Règles (vérifiées par tools/test_ai.gd) :
## - L'IA n'ÉCRIT que dans `body.input` (FighterInput), sous la source &"ai" : set_axis,
##   press, release, tap. Elle ne touche ni au facing, ni à la vitesse, ni à la vie, ni au
##   combat : pour se retourner, elle pousse le stick comme un joueur.
## - Elle ne LIT jamais l'entrée de l'adversaire. Elle voit son état visible avec un retard
##   de `profile.reaction_ticks` (AiPerception) ; son propre état et le décor sont connus.
## - Même kit que le joueur : elle ne choisit que des intentions (X, Y, B, A, stick).
## - Aléatoire : RandomNumberGenerator à graine fixe (profile.rng_seed) ; à graine égale
##   et entrées égales, décisions identiques.
##
## Appelée une fois par tick par la façade (fighter_3d.gd), avant input.consume()
## (contrat de combat §4). Nœud enfant « AI » du combattant.

const FighterInput = preload("res://scripts/input/fighter_input.gd")
const OneWayPlatform = preload("res://scripts/one_way_platform.gd")
const SpecialData = preload("res://scripts/combat/special_data.gd")
const CombatTypes = preload("res://scripts/combat/combat_types.gd")
const AiProfileScript = preload("res://scripts/ai/ai_profile.gd")
const AiPerception = preload("res://scripts/ai/ai_perception.gd")
const TrainingConfigScript = preload("res://scripts/ai/training_config.gd")
const TrainingRulesScript = preload("res://scripts/ai/training_rules.gd")

const SOURCE := &"ai"
## Tick « jamais » des mémoires de décision.
const NEVER := -1000000
## Emplacements des spéciaux (FighterSpecials.SLOTS), recopiés pour ne pas dépendre du
## composant en écriture.
const NEUTRAL := &"neutral"
const SIDE := &"side"
const UP := &"up"
const DOWN := &"down"

## Profil de difficulté (copie locale) et configuration du mannequin (null : combat).
var profile: Resource = AiProfileScript.new()
var training: Resource
var perception := AiPerception.new()
var rng := RandomNumberGenerator.new()
## Ticks d'IA écoulés (hors hitstop).
var tick := 0
## Compteurs de décisions (tests, tools/sim_ai_matches.gd).
var counters := {&"guards": 0, &"parries": 0, &"counters": 0, &"specials": 0, &"mistakes": 0}

# Navigation (comportement historique de fighter_3d.gd, S1–S3).
var _jump_cooldown := 0
var _takeoff_x := INF
var _step_platform: StaticBody3D
# Décisions.
var _engage := true
var _hesitate_until := -1
var _whiff := false
var _last_attack_tick := NEVER
var _handled_threat := 0
var _guard_until := -1
var _parry_at := -1
var _guard_held := false
var _guard_released_tick := NEVER
var _counter_until := NEVER
var _last_blockstun := 0
## Le dernier coup gardé pouvait s'enchaîner (AttackData.cancel_into) : pas de riposte.
var _blocked_chainable := false
var _rules: Node
## Stick d'un spécial décidé à la dernière décision (x = INF : aucun).
var _special_pending := Vector2(INF, 0.0)

var body: CharacterBody3D:
    get: return get_parent() as CharacterBody3D

## Applique un profil (null : IA historique) et un mannequin (null : combat normal).
func configure(new_profile: Resource, new_training: Resource) -> void:
    profile = (new_profile if new_profile != null else AiProfileScript.new()).duplicate()
    training = new_training.duplicate() if new_training != null else null
    rng.seed = profile.rng_seed
    if training != null and _rules == null:
        _rules = TrainingRulesScript.new()
        _rules.name = "TrainingRules"
        add_child(_rules)
    if _rules != null:
        _rules.config = training

func _ready() -> void:
    var combat: Node = body.combat
    if not combat.hit_resolved.is_connected(_on_own_hit):
        combat.hit_resolved.connect(_on_own_hit)

## Coup encaissé ou gardé par SON combattant : ressenti sans délai (état propre).
func _on_own_hit(_fighter: Node, hit: RefCounted) -> void:
    if hit.result == CombatTypes.Result.BLOCKED:
        _blocked_chainable = hit.attack != null and not hit.attack.cancel_into.is_empty() and not hit.is_special

## Change la graine (simulations : une graine par combat).
func reseed(value: int) -> void:
    rng.seed = value

## Début de manche : mémoire et perceptions effacées (les entrées le sont par la façade).
func reset() -> void:
    perception.clear()
    _jump_cooldown = 0
    _takeoff_x = INF
    _step_platform = null
    _engage = true
    _hesitate_until = -1
    _whiff = false
    _last_attack_tick = NEVER
    _guard_until = -1
    _parry_at = -1
    _guard_held = false
    _guard_released_tick = NEVER
    _counter_until = NEVER
    _last_blockstun = 0
    _blocked_chainable = false
    _special_pending = Vector2(INF, 0.0)

## Un tick d'IA : observe, puis écrit ses intentions dans body.input (source &"ai").
func think(can_act: bool) -> void:
    tick += 1
    _jump_cooldown = maxi(_jump_cooldown - 1, 0)
    var fighter := body
    var opponent: Node = fighter.opponent
    perception.observe(opponent, tick)
    var input: FighterInput = fighter.input
    var seen: AiPerception.Snapshot = perception.seen(profile.reaction_ticks)
    if not fighter.ai_enabled or not can_act:
        # Étourdie : les attaques vues pendant ce temps l'ont déjà touchée, on les oublie.
        if seen != null:
            _handled_threat = seen.threat_serial
        _stop(input)
        return
    if training != null:
        _act_dummy(input, seen)
        return
    if seen == null or seen.defeated or not is_instance_valid(opponent):
        _stop(input)
        return
    _fight(input, seen)

# --- Combat ------------------------------------------------------------------------

func _fight(input: FighterInput, seen: AiPerception.Snapshot) -> void:
    var fighter := body
    var gap: Vector3 = seen.position - fighter.global_position
    # Perfect Punish : sa propre parade a réussi (état propre, connu sans délai).
    if _punish_open():
        _set_guard(input, false)
        _guard_until = -1
        _press_attack(input, gap.x)
        return
    # Riposte : fin du blockstun d'un coup gardé qui ne pouvait plus s'enchaîner (fin de
    # chaîne, spécial) → lâcher B et frapper : l'attaquant est en retard.
    var blockstun: int = fighter.combat.guard.blockstun_ticks
    if _last_blockstun > 0 and blockstun == 0 and not _blocked_chainable and profile.counter_chance > 0.0 \
            and rng.randf() < profile.counter_chance:
        counters[&"counters"] += 1
        _counter_until = tick + profile.counter_ticks
        _guard_until = -1
        _parry_at = -1
    _last_blockstun = blockstun
    _update_defense(seen, gap)
    var waiting_parry := _parry_at >= 0
    _set_guard(input, tick < _guard_until)
    if _guard_held or waiting_parry:
        input.set_axis(SOURCE, Vector2.ZERO)
        return
    if tick % profile.decision_interval_ticks == 0:
        _decide(seen, gap)
    if tick < _hesitate_until:
        input.set_axis(SOURCE, Vector2.ZERO)
        return
    if _special_pending.x != INF:
        var stick := _special_pending
        _special_pending = Vector2(INF, 0.0)
        input.set_axis(SOURCE, stick)
        input.tap(SOURCE, FighterInput.SPECIAL)
        return
    input.set_axis(SOURCE, Vector2(_navigate(input, seen), 0.0))

## Décisions aléatoires, tous les `decision_interval_ticks` ticks.
func _decide(seen: AiPerception.Snapshot, gap: Vector3) -> void:
    _engage = profile.aggression >= 1.0 or rng.randf() < profile.aggression
    if profile.mistake_chance > 0.0 and rng.randf() < profile.mistake_chance:
        counters[&"mistakes"] += 1
        if rng.randf() < 0.5:
            _hesitate_until = tick + profile.hesitation_ticks
        else:
            _whiff = true
        return
    if profile.special_chance > 0.0 and rng.randf() < profile.special_chance:
        var stick := _choose_special(seen, gap)
        if stick.x != INF:
            counters[&"specials"] += 1
            _special_pending = stick

## Stick du spécial adapté à la situation vue, ou x = INF si aucun ne convient.
func _choose_special(_seen: AiPerception.Snapshot, gap: Vector3) -> Vector2:
    var combat: Node = body.combat
    if not combat.can_start_action():
        return Vector2(INF, 0.0)
    var specials: Node = combat.specials
    var dx := absf(gap.x)
    var side: float = signf(gap.x) if gap.x != 0.0 else body.facing
    if dx < 1.6 and gap.y > 1.2 and _ready_slot(specials, UP):
        return Vector2(0.0, 1.0)
    if dx >= 1.6 and dx < 3.5 and absf(gap.y) < 0.9 and _ready_slot(specials, SIDE):
        return Vector2(side, 0.0)
    # Spécial neutre : part dans le sens du regard ; il faut déjà faire face.
    if dx >= 3.5 and absf(gap.y) < 1.5 and side == body.facing and _ready_slot(specials, NEUTRAL):
        return Vector2.ZERO
    if dx < 1.4 and absf(gap.y) < 0.9 and _ready_slot(specials, DOWN):
        return Vector2(0.0, -1.0)
    return Vector2(INF, 0.0)

func _ready_slot(specials: Node, slot: StringName) -> bool:
    return specials.special_for(slot) != null and specials.cooldown_left(slot) <= 0

## Garde et parade face à une attaque VUE (photo retardée). Chaque attaque vue n'est
## jugée qu'une fois (threat_serial).
func _update_defense(seen: AiPerception.Snapshot, gap: Vector3) -> void:
    # Elle voit l'adversaire touché : sa menace est tombée, inutile de rester en garde.
    if seen.stunned and _parry_at < 0:
        _guard_until = -1
    if _parry_at >= 0 and tick >= _parry_at:
        _parry_at = -1
        _guard_until = maxi(_guard_until, tick + maxi(profile.guard_hold_ticks, 12))
    if seen.threat_serial == _handled_threat:
        return
    _handled_threat = seen.threat_serial
    # Engagée dans sa propre attaque, elle ne peut plus garder : elle assume l'échange.
    if tick < _counter_until or body.combat.is_attacking() or not _is_threat(seen, gap):
        return
    if profile.parry_chance > 0.0 and not _guard_held and _parry_at < 0:
        var impact := _estimate_impact(seen)
        var rearmed: bool = tick - _guard_released_tick >= body.stats.parry_rearm_ticks
        if impact >= 2 and rearmed and rng.randf() < profile.parry_chance:
            counters[&"parries"] += 1
            # Pression 2 ticks avant l'impact estimé : dans la Parry-Window (6 ticks).
            _parry_at = tick + maxi(impact - 2, 0)
            return
    if profile.guard_chance > 0.0 and rng.randf() < profile.guard_chance:
        counters[&"guards"] += 1
        _guard_until = maxi(_guard_until, tick + profile.guard_hold_ticks)

func _is_threat(seen: AiPerception.Snapshot, gap: Vector3) -> bool:
    if seen.stunned:
        return false
    if seen.special_busy and seen.special_kind == SpecialData.Kind.PROJECTILE:
        return absf(gap.x) <= 9.0 and absf(gap.y) <= 2.0
    if seen.attacking or seen.special_busy:
        return absf(gap.x) <= profile.threat_range and absf(gap.y) <= 1.6
    return false

## Ticks avant l'impact possible de l'attaque vue, d'après les données publiques du coup,
## moins le temps écoulé depuis la photo. -1 si inconnu ou déjà passé.
func _estimate_impact(seen: AiPerception.Snapshot) -> int:
    var elapsed := tick - seen.tick
    var impact := -1
    if seen.attack_startup_left >= 0:
        impact = seen.attack_startup_left
    elif seen.special_startup_left >= 0:
        impact = seen.special_startup_left
        if seen.special_projectile_speed > 0.1:
            var distance := maxf(absf(seen.position.x - body.global_position.x) - seen.special_projectile_reach, 0.0)
            impact += int(distance / seen.special_projectile_speed * CombatTypes.TICK_RATE)
    if impact < 0:
        return -1
    impact -= elapsed
    return impact if impact > 0 else -1

## Sa parade a réussi et l'adversaire est encore Parry-Stunned (visible : pose Hit).
func _punish_open() -> bool:
    var target: Node = body.combat.guard.punish_target
    if not is_instance_valid(target) or target.get(&"combat") == null:
        return false
    return target.combat.guard.parry_stunned_ticks > 0

## Garde maintenue (B) ou relâchée, sans doublon d'appui.
func _set_guard(input: FighterInput, want: bool) -> void:
    if want and not _guard_held:
        input.press(SOURCE, FighterInput.GUARD)
        _guard_held = true
    elif not want and _guard_held:
        input.release(SOURCE, FighterInput.GUARD)
        _guard_held = false
        _guard_released_tick = tick

## X ; pour se retourner, l'IA pousse le stick vers la cible pendant ce tick (comme un
## joueur : le combat oriente un coup dans le sens du stick).
func _press_attack(input: FighterInput, dx: float) -> void:
    _last_attack_tick = tick
    var turn := 0.0
    if absf(dx) > 0.05 and signf(dx) != body.facing:
        turn = signf(dx)
    input.set_axis(SOURCE, Vector2(turn, 0.0))
    input.tap(SOURCE, FighterInput.ATTACK)

## Poursuite et attaque : algorithme historique (S1–S3), vers la position VUE.
## Renvoie l'axe horizontal ; X et A sont tapés ici.
func _navigate(input: FighterInput, seen: AiPerception.Snapshot) -> float:
    var fighter := body
    var position: Vector3 = fighter.global_position
    var goal: Vector3 = seen.position
    var reach: float = fighter.jump_speed * fighter.jump_speed / (2.0 * fighter.gravity) - 0.1
    # Use a reachable side platform when the target is above one-jump height.
    if is_instance_valid(_step_platform):
        var step_top: float = OneWayPlatform.box_top(_step_platform)
        if (fighter.is_on_floor() and position.y >= step_top - 0.1) or goal.y <= position.y + 0.5:
            _step_platform = null
        else:
            goal = Vector3(_step_platform.global_position.x, step_top, 0.0)
    if not is_instance_valid(_step_platform) and goal.y - position.y > reach:
        var best_distance := INF
        for candidate in fighter.get_parent().get_children():
            if candidate is StaticBody3D:
                var top: float = OneWayPlatform.box_top(candidate)
                var rise: float = top - position.y
                if rise > 0.4 and rise < reach:
                    var distance: float = absf(candidate.global_position.x - position.x)
                    if distance < best_distance:
                        best_distance = distance
                        _step_platform = candidate
                        goal = Vector3(candidate.global_position.x, top, 0.0)
    var gap: Vector3 = goal - position
    if fighter.is_on_floor() and gap.y > 0.6:
        if is_inf(_takeoff_x) and _jump_cooldown <= 0:
            # If a platform blocks a direct jump, run past its nearest edge first.
            var ray := PhysicsRayQueryParameters3D.create(position + Vector3(0, 2.05, 0), position + Vector3(0, 3.1, 0), 1)
            var ceiling := fighter.get_world_3d().direct_space_state.intersect_ray(ray)
            if not ceiling.is_empty():
                var platform = ceiling["collider"]
                if platform is StaticBody3D:
                    var half_width: float = OneWayPlatform.box_half_width(platform)
                    var side := -1.0 if position.x < platform.global_position.x else 1.0
                    _takeoff_x = platform.global_position.x + side * (half_width + 0.75)
        if not is_inf(_takeoff_x):
            if absf(position.x - _takeoff_x) > 0.12:
                return signf(_takeoff_x - position.x)
            _takeoff_x = INF
        if _jump_cooldown <= 0:
            input.tap(SOURCE, FighterInput.JUMP)
            _jump_cooldown = profile.jump_cooldown_ticks
    var attack_gap: Vector3 = seen.position - position
    var attack_range: Vector2 = profile.attack_range
    var in_range := absf(attack_gap.x) <= attack_range.x and absf(attack_gap.y) <= attack_range.y
    # Erreur volontaire : X dans le vide, un peu hors de portée.
    if _whiff and not in_range and absf(attack_gap.x) <= attack_range.x + 1.2 and absf(attack_gap.y) <= attack_range.y:
        _whiff = false
        _press_attack(input, attack_gap.x)
        return _turn_axis(attack_gap.x)
    if in_range:
        if tick - _last_attack_tick >= profile.attack_interval_ticks:
            _press_attack(input, attack_gap.x)
            return _turn_axis(attack_gap.x)
        return 0.0
    var stop := 0.4 if _engage else maxf(profile.preferred_distance, 0.4)
    if not _engage and absf(gap.x) < stop - 0.5:
        return -signf(gap.x)  # garde ses distances
    return signf(gap.x) if absf(gap.x) > stop else 0.0

func _turn_axis(dx: float) -> float:
    return signf(dx) if absf(dx) > 0.05 and signf(dx) != body.facing else 0.0

# --- Mannequin (mode entraînement) ----------------------------------------------------

func _act_dummy(input: FighterInput, seen: AiPerception.Snapshot) -> void:
    var interval: int = maxi(training.action_interval_ticks, 1)
    match training.behavior:
        TrainingConfigScript.Behavior.GUARD:
            input.set_axis(SOURCE, Vector2.ZERO)
            _set_guard(input, true)
        TrainingConfigScript.Behavior.JUMP:
            _set_guard(input, false)
            input.set_axis(SOURCE, Vector2.ZERO)
            if body.is_on_floor() and tick % interval == 0:
                input.tap(SOURCE, FighterInput.JUMP)
        TrainingConfigScript.Behavior.ATTACK_LOOP:
            _set_guard(input, false)
            input.set_axis(SOURCE, Vector2.ZERO)
            if tick % interval == 0:
                var dx := seen.position.x - body.global_position.x if seen != null else 0.0
                _press_attack(input, dx)
        _:
            _stop(input)

func _stop(input: FighterInput) -> void:
    input.set_axis(SOURCE, Vector2.ZERO)
    _set_guard(input, false)
