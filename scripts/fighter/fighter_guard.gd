extends Node
## FighterGuard — #9 : garde (B maintenu), parade (B au timing) et Perfect Punish.
## Contrat de combat S2 (docs/architecture/COMBAT_CONTRACT.md), spec COMBAT_SPEC §4 et §8.
## Signatures figées par le contrat ; seuls les corps sont propres à #9.
## Appelé par FighterCombat uniquement, chaque tick : tick(intent) puis blocks_actions().
## Défenseur : resolve_incoming(hit). Attaquant : modify_outgoing(hit) avant la livraison,
## puis on_hit_landed(hit) ou on_parried(hit).
##
## Tous les timers sont des compteurs entiers de ticks (60 Hz), décrémentés dans tick() :
## un combattant gelé par le hitstop ne les fait donc pas avancer (contrat §3.4).
## Réglages : groupe « Guard » de FighterStats (valeurs PROPOSITION, data/fighters/*.tres).
##
## États :
##   NEUTRAL  pas de garde ;
##   GUARD    B maintenu au sol. `age` = ticks depuis l'entrée (0 au tick de la pression).
##            age < guard_startup_ticks : garde pas encore active (un coup passe), sauf
##            pendant la Parry-Window : age < parry_window_ticks et pression « fraîche » ;
##   RELEASE  B relâché : guard_release_ticks ticks bloqués, vulnérables, puis NEUTRAL.
## Guard-Broken et Parry-Stunned passent par combat.apply_stun (frame vide : B n'est plus vu).

const FighterInput = preload("res://scripts/input/fighter_input.gd")
const CombatTypes = preload("res://scripts/combat/combat_types.gd")

enum State { NEUTRAL, GUARD, RELEASE }

## Métadonnées posées sur un HitInfo (le contrat n'a pas de champ dédié, voir rapport #9).
const META_PUNISH_INDEX := &"perfect_punish_index"
const META_PUNISH_FINISHER := &"perfect_punish_finisher"
## Poses de garde : durée d'un tick et demi, rafraîchie à chaque tick de garde.
const POSE_HOLD := 1.5 / CombatTypes.TICK_RATE
const OWN_POSES := ["Block", "Parry"]

var combat: Node:
    get: return get_parent()

var state := State.NEUTRAL
## Ticks écoulés depuis l'entrée en garde (0 au tick de la pression).
var age := 0
## La garde en cours a été ouverte par une pression éligible à la parade.
var parry_armed := false
## Ticks consécutifs sans B maintenu (anti-spam de la parade). Grand au départ : éligible.
var released_ticks := 1 << 20
var release_ticks_left := 0
var blockstun_ticks := 0
var guard_meter := 100.0
var ticks_since_block := 1 << 20
var broken_ticks := 0
var parry_pose_ticks := 0
## Victime : Parry-Stunned restant, et immunité après un Perfect Punish.
var parry_stunned_ticks := 0
var parry_immunity_ticks := 0
## Parade réussie : adversaire punissable (tant qu'il est Parry-Stunned).
var punish_target: Node
var punish_hits := 0
var punish_damage := 0
## Après une sortie de garde par Perfect Punish, B maintenu ne remet pas en garde :
## il faut une nouvelle pression (sinon la chaîne de X serait bloquée).
var suppress_held := false

func _ready() -> void:
    guard_meter = _stats().guard_meter_max

func _stats() -> Resource:
    return combat.body.stats

## Mise à jour d'un tick avec l'intention de ce tick (frame vide si le combattant
## ne peut pas agir). Neutralise aussi le déplacement et le saut pendant la garde.
func tick(intent: FighterInput.Frame) -> void:
    var stats := _stats()
    _tick_timers(stats)
    var held := intent.is_held(FighterInput.GUARD)
    var pressed := intent.is_pressed(FighterInput.GUARD)
    var fresh := false
    if pressed:
        fresh = released_ticks >= stats.parry_rearm_ticks
        released_ticks = 0
    if not held:
        released_ticks += 1
        suppress_held = false
    var on_floor: bool = combat.body.is_on_floor()

    # Perfect Punish (spec §8.3) : X pendant la garde, adversaire Parry-Stunned.
    if state != State.NEUTRAL and intent.is_pressed(FighterInput.ATTACK) and _punish_open():
        _leave_guard()
        suppress_held = held
        return

    match state:
        State.GUARD:
            if not on_floor:
                _leave_guard()
            elif not held and blockstun_ticks <= 0:
                state = State.RELEASE
                release_ticks_left = stats.guard_release_ticks
            else:
                age += 1
        State.RELEASE:
            if pressed and held and on_floor:
                _enter_guard(fresh)
            else:
                release_ticks_left -= 1
                if release_ticks_left <= 0 or not on_floor:
                    _leave_guard()
    if state == State.NEUTRAL and held and on_floor and _is_free() and (pressed or not suppress_held):
        _enter_guard(pressed and fresh)

    if state != State.NEUTRAL:
        # Aucun déplacement en garde (spec §8.1) : l'intention de ce tick est aussi
        # celle que la façade passe ensuite au Motor (contrat §4).
        intent.move = Vector2.ZERO
        intent.pressed.erase(FighterInput.JUMP)
        combat.request_pose("Parry" if parry_pose_ticks > 0 else "Block", POSE_HOLD)

## Vrai en garde, en blockstun et pendant le relâchement : X et Y sont ignorés.
func blocks_actions() -> bool:
    return state != State.NEUTRAL or blockstun_ticks > 0

## Garde maintenue (y compris son démarrage) ; faux pendant le relâchement.
func is_guarding() -> bool:
    return state == State.GUARD

## Vrai si la Parry-Window est ouverte à cet instant.
func is_parry_window_open() -> bool:
    return state == State.GUARD and parry_armed and age < _stats().parry_window_ticks

## Défenseur : décide l'issue d'un coup entrant. Ajuste `hit` (hitstop de parade,
## hitstun maintenu en Parry-Stunned). N'applique jamais de dégâts.
func resolve_incoming(hit: RefCounted) -> int:
    # Super-armure d'un spécial (#10, Charge du marteau) : absorbe le coup avant la
    # garde et la parade ; Specials décompte le coup absorbé sur hit_resolved.
    if combat.specials.has_armor():
        return CombatTypes.Result.ARMORED
    if parry_stunned_ticks > 0:
        if hit.has_meta(META_PUNISH_FINISHER):
            # Le 4e coup éjecte et met fin au Parry-Stunned ; immunité ensuite.
            parry_stunned_ticks = 0
            parry_immunity_ticks = _stats().perfect_punish_immunity_ticks
        else:
            # Un coup de la chaîne ne raccourcit pas le Parry-Stunned (le corps
            # remplace stun_time par le hitstun du coup).
            hit.hitstun = maxi(hit.hitstun, parry_stunned_ticks)
        return CombatTypes.Result.HIT
    if state != State.GUARD:
        return CombatTypes.Result.HIT
    var stats := _stats()
    if is_parry_window_open():
        return _parry(hit, stats)
    if age < stats.guard_startup_ticks:
        return CombatTypes.Result.HIT
    return _block(hit, stats)

## Attaquant, avant la livraison : chaîne du Perfect Punish (×1,5 au 4e coup, plafond).
func modify_outgoing(hit: RefCounted) -> void:
    if hit.is_special or hit.is_projectile or hit.defender == null or hit.defender != punish_target or not _punish_open():
        return
    var stats := _stats()
    # combo_index vient de #8 ; à défaut (0, coup hérité), on compte nous-mêmes.
    var index: int = hit.combo_index if hit.combo_index > 0 else punish_hits + 1
    if index == 1:
        punish_hits = 0
    elif index != punish_hits + 1:
        punish_hits = 0  # chaîne rompue : ce coup ne compte pas
        return
    var room := maxi(stats.perfect_punish_damage_cap - punish_damage, 0)
    if index >= stats.perfect_punish_hits:
        hit.damage = int(round(hit.damage * stats.perfect_punish_multiplier))
        var eject: Vector2 = stats.perfect_punish_eject
        hit.knockback = Vector2(eject.x * hit.direction, eject.y)
        hit.set_meta(META_PUNISH_FINISHER, true)
    hit.damage = mini(hit.damage, room)
    hit.set_meta(META_PUNISH_INDEX, index)

## Attaquant, après HIT / BLOCKED / ARMORED.
func on_hit_landed(hit: RefCounted) -> void:
    if not hit.has_meta(META_PUNISH_INDEX):
        return
    if hit.result != CombatTypes.Result.HIT:
        punish_hits = 0
        return
    punish_hits = hit.get_meta(META_PUNISH_INDEX)
    punish_damage += hit.damage
    if hit.has_meta(META_PUNISH_FINISHER):
        _clear_punish()

## Attaquant : son coup a été paré → Parry-Stunned (sauf immunité post-Perfect Punish
## ou projectile, selon parry_stuns_projectile_shooter).
func on_parried(hit: RefCounted) -> void:
    var stats := _stats()
    if hit.is_projectile and not stats.parry_stuns_projectile_shooter:
        return
    if parry_immunity_ticks > 0 or combat.defeated_state:
        return
    _leave_guard()
    blockstun_ticks = 0
    _clear_punish()
    parry_stunned_ticks = stats.parry_stun_ticks
    combat.apply_stun(stats.parry_stun_ticks, "Hit")

## Défenseur : coup encaissé (HIT) → la garde, le blockstun et la punition s'arrêtent.
func on_damaged(_hit: RefCounted) -> void:
    _leave_guard()
    blockstun_ticks = 0
    _clear_punish()

func reset() -> void:
    state = State.NEUTRAL
    age = 0
    parry_armed = false
    released_ticks = 1 << 20
    release_ticks_left = 0
    blockstun_ticks = 0
    guard_meter = _stats().guard_meter_max
    ticks_since_block = 1 << 20
    broken_ticks = 0
    parry_pose_ticks = 0
    parry_stunned_ticks = 0
    parry_immunity_ticks = 0
    suppress_held = false
    _clear_punish()

# --- interne -------------------------------------------------------------------

func _tick_timers(stats: Resource) -> void:
    blockstun_ticks = maxi(blockstun_ticks - 1, 0)
    parry_pose_ticks = maxi(parry_pose_ticks - 1, 0)
    parry_stunned_ticks = maxi(parry_stunned_ticks - 1, 0)
    parry_immunity_ticks = maxi(parry_immunity_ticks - 1, 0)
    if broken_ticks > 0:
        broken_ticks -= 1
        if broken_ticks == 0:
            guard_meter = stats.guard_meter_after_break
    ticks_since_block += 1
    if ticks_since_block > stats.guard_regen_delay_ticks:
        guard_meter = minf(guard_meter + stats.guard_regen_per_second / CombatTypes.TICK_RATE, stats.guard_meter_max)
    if punish_target != null and not _punish_open():
        _clear_punish()

func _enter_guard(parry_eligible: bool) -> void:
    state = State.GUARD
    age = 0
    parry_armed = parry_eligible
    release_ticks_left = 0

func _leave_guard() -> void:
    var was_guarding := state != State.NEUTRAL
    state = State.NEUTRAL
    age = 0
    parry_armed = false
    release_ticks_left = 0
    parry_pose_ticks = 0
    # Fin de la pose de garde au tick même (sinon action_time > 0 refuse X un tick).
    # Contournement : le contrat n'offre pas de clear_pose(), voir rapport #9.
    if was_guarding and combat.action_state in OWN_POSES:
        combat.advance_action(combat.action_time)

## Libre de passer en garde : pas d'attaque, de spécial, d'étourdissement en cours.
func _is_free() -> bool:
    return combat.can_act() and not combat.attack_pending and not combat.specials.is_busy() \
            and combat.action_state in ["", "Block"]

func _parry(hit: RefCounted, stats: Resource) -> int:
    hit.hitstop = stats.parry_hitstop_ticks
    parry_pose_ticks = stats.parry_pose_ticks
    combat.request_pose("Parry", POSE_HOLD)
    if is_instance_valid(hit.attacker) and hit.attacker != combat.body \
            and (not hit.is_projectile or stats.parry_stuns_projectile_shooter):
        punish_target = hit.attacker
        punish_hits = 0
        punish_damage = 0
    return CombatTypes.Result.PARRIED

func _block(hit: RefCounted, stats: Resource) -> int:
    ticks_since_block = 0
    guard_meter = maxf(guard_meter - hit.damage * stats.guard_cost_per_damage, 0.0)
    blockstun_ticks = maxi(blockstun_ticks, hit.blockstun)
    var motor: Node = combat.body.motor
    motor.apply_recoil(hit.knockback.x * stats.guard_pushback_ratio)
    if guard_meter <= 0.0:
        # Guard-Broken (spec §8.1) : le coup est encore gardé, puis étourdissement.
        guard_meter = 0.0
        _leave_guard()
        blockstun_ticks = 0
        broken_ticks = stats.guard_break_ticks
        combat.apply_stun(stats.guard_break_ticks, "Hit")
    return CombatTypes.Result.BLOCKED

## Fenêtre du Perfect Punish : la cible parée est encore Parry-Stunned.
func _punish_open() -> bool:
    if not is_instance_valid(punish_target):
        return false
    var target_combat: Node = punish_target.get("combat")
    if target_combat == null:
        return false
    var target_guard: Node = target_combat.guard
    return target_guard != null and target_guard.get("parry_stunned_ticks") != null \
            and target_guard.parry_stunned_ticks > 0

func _clear_punish() -> void:
    punish_target = null
    punish_hits = 0
    punish_damage = 0
