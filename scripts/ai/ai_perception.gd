extends RefCounted
## Perception de l'IA (issue #15) : ce que l'IA « voit » de son adversaire, avec retard.
##
## À chaque tick, `observe()` photographie l'état VISIBLE de l'adversaire : position,
## attaque ou spécial en cours (ce que montre l'animation), projectile en vol, KO.
## L'IA décide ensuite avec `seen(reaction_ticks)`, c'est-à-dire la photo prise il y a
## `reaction_ticks` ticks : elle réagit à ce qu'elle a vu, jamais à ce qui se passe à
## l'instant, et jamais à l'entrée du joueur (FighterInput n'est pas lu ici).
##
## Connaissance assumée (docs/design/AI_AUDIT.md §3) : les données de frame publiques des
## coups (startup restante d'une attaque vue, vitesse d'un projectile), qu'un joueur
## apprend en jouant. Aucune lecture des intentions, du tampon X ni du RNG adverse.

const SpecialData = preload("res://scripts/combat/special_data.gd")
const CombatTypes = preload("res://scripts/combat/combat_types.gd")

## Au-delà de 60 ticks (1 s), la réaction n'a plus de sens : on garde 64 photos.
const CAPACITY := 64

class Snapshot:
    var tick := 0
    var position := Vector3.ZERO
    var defeated := false
    ## Étourdi (hitstun, Parry-Stunned, garde brisée) : visible par la pose Hit.
    var stunned := false
    ## Attaque normale en cours (startup, active, recovery ou landing lag).
    var attacking := false
    ## Ticks restants avant les frames actives de l'attaque vue (-1 : pas en startup).
    var attack_startup_left := -1
    var special_busy := false
    var special_kind := -1
    ## Ticks restants avant l'activation du spécial vu (-1 : aucun).
    var special_startup_left := -1
    ## Vitesse horizontale du projectile que ce spécial lancera (0 : pas un projectile).
    var special_projectile_speed := 0.0
    ## Avance du projectile à son apparition + demi-largeurs (hitbox et hurtbox) : il
    ## touche quand il a parcouru la distance moins cette avance.
    var special_projectile_reach := 0.0
    ## Projectile adverse en vol le plus proche (plan XY).
    var has_projectile := false
    var projectile_position := Vector2.ZERO
    var projectile_velocity := Vector2.ZERO
    ## Compteur d'actions offensives vues (attaque ou spécial qui commence) : une
    ## nouvelle valeur = une nouvelle attaque à laquelle réagir.
    var threat_serial := 0

var _buffer: Array = []
var _serial := 0
var _last_attack: Resource
var _last_attack_tick := -1
var _last_special: Resource
var _last_elapsed := -1

## Oublie tout (début de manche) : l'IA ne voit plus rien pendant `reaction_ticks`.
func clear() -> void:
    _buffer.clear()
    _last_attack = null
    _last_attack_tick = -1
    _last_special = null
    _last_elapsed = -1

## Photographie l'adversaire. Lecture seule : aucune écriture sur l'adversaire.
func observe(opponent: Node, tick: int) -> void:
    if not is_instance_valid(opponent):
        _buffer.clear()
        return
    var snapshot := Snapshot.new()
    snapshot.tick = tick
    snapshot.position = opponent.global_position
    var combat: Node = opponent.get(&"combat")
    if combat != null:
        snapshot.defeated = combat.defeated_state
        snapshot.stunned = combat.stun_ticks > 0
        snapshot.attacking = combat.is_attacking()
        var attack: Resource = combat.current_attack
        if attack != null:
            if attack != _last_attack or combat.attack_tick < _last_attack_tick:
                _serial += 1
            if combat.attack_tick < attack.startup:
                snapshot.attack_startup_left = attack.startup - combat.attack_tick
        _last_attack = attack
        _last_attack_tick = combat.attack_tick
        var specials: Node = combat.specials
        var special: Resource = specials.active
        if special != null:
            if special != _last_special or specials.elapsed < _last_elapsed:
                _serial += 1
            snapshot.special_busy = true
            snapshot.special_kind = special.kind
            snapshot.special_startup_left = maxi(special.startup - specials.elapsed, 0)
            if special.kind == SpecialData.Kind.PROJECTILE:
                snapshot.special_projectile_speed = absf(special.projectile_velocity.x)
                snapshot.special_projectile_reach = special.spawn_offset.x + special.hitbox_size.x * 0.5 \
                        + CombatTypes.HURTBOX_SIZE.x * 0.5
        _last_special = special
        _last_elapsed = specials.elapsed
        var best := INF
        for projectile in specials.live_projectiles():
            if projectile.is_barrier:
                continue
            var where := Vector2(projectile.global_position.x, projectile.global_position.y)
            var distance := absf(where.x - snapshot.position.x)
            if distance < best:
                best = distance
                snapshot.has_projectile = true
                snapshot.projectile_position = where
                snapshot.projectile_velocity = projectile.velocity
    snapshot.threat_serial = _serial
    _buffer.append(snapshot)
    if _buffer.size() > CAPACITY:
        _buffer.pop_front()

## Photo prise il y a `delay` ticks, ou null si l'IA n'a encore rien vu d'aussi ancien.
func seen(delay: int) -> Snapshot:
    var index := _buffer.size() - 1 - clampi(delay, 0, CAPACITY - 1)
    return _buffer[index] if index >= 0 else null
