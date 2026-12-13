extends Node
## MatchController (issue #14) : applique un `MatchRules` à l'arène.
## Créé par l'arène (`scripts/arena_3d.gd`, nœud « MatchController », après les
## combattants dans l'arbre : il voit leur position du tick).
##
## - Combattants : `combat.match_rules` (pourcentage et éjection en Smash) et
##   `motor.fall_handler` (règle de chute sous y = −8, à la place de la réapparition gratuite).
## - Luna (#13, #48) : `rescues_per_fighter` et intangibilité au retour.
## - Smash : zones d'éjection (hors de l'écran), vies, réapparition sur la plateforme haute
##   avec intangibilité, KO à la dernière vie.
## - Survival : chute = réapparition au départ, −`fall_damage` PV, intangibilité (PROPOSITION).
## - Entraînement : mannequin (`bot.training`), chute sans pénalité.
## Aucun aléa : tout est fonction de l'état du match.

const MatchRulesScript = preload("res://scripts/modes/match_rules.gd")
const OneWayPlatform = preload("res://scripts/one_way_platform.gd")

## Un combattant vient de sortir d'une zone d'éjection, ou de tomber (après Luna).
## `stocks_left` : vies restantes en Smash (−1 hors Smash).
signal fighter_out(fighter, stocks_left: int)

var rules: Resource
var fighters: Array = []
var luna: Node
## Plateforme de réapparition en Smash (spec §10.2 : plateforme haute).
var respawn_platform: Node3D
var _stocks := {}
var _match_over := false

## `list` = [joueur, bot]. `luna_node` peut être null.
func setup(match_rules: Resource, list: Array, luna_node: Node = null, platform: Node3D = null) -> void:
    rules = match_rules if match_rules != null else MatchRulesScript.new()
    fighters = list.duplicate()
    luna = luna_node
    respawn_platform = platform
    for fighter in fighters:
        fighter.combat.match_rules = rules
        fighter.motor.fall_handler = on_fall
    if luna != null:
        luna.rescues_per_fighter = rules.rescues_per_fighter
        luna.release_intangible_ticks = rules.rescue_intangible_ticks
    reset_match()

## Début de match et REJOUER : vies pleines, combattants visibles.
func reset_match() -> void:
    _match_over = false
    for fighter in fighters:
        _stocks[fighter] = rules.stocks if rules.is_smash() else -1
        fighter.visible = true

## Fin de match (KO) : plus aucune règle de chute ni d'éjection ne s'applique.
func end_match() -> void:
    _match_over = true

## Vies restantes (Smash) ; −1 hors Smash.
func stocks_left(fighter) -> int:
    return int(_stocks.get(fighter, -1))

func _physics_process(_delta: float) -> void:
    if rules == null or not rules.is_smash() or _match_over:
        return
    for fighter in fighters:
        if _in_play(fighter) and rules.is_out_of_blast_zone(fighter.global_position):
            _eject(fighter)

func _in_play(fighter) -> bool:
    if not is_instance_valid(fighter) or fighter.defeated_state:
        return false
    return luna == null or not luna.is_rescuing(fighter)

## Motor.fall_handler : le combattant est passé sous y = −8.
func on_fall(fighter) -> void:
    if _match_over or fighter.defeated_state:
        _park(fighter)
        return
    match rules.fall_rule:
        MatchRulesScript.FallRule.LOSE_STOCK:
            _eject(fighter)
        MatchRulesScript.FallRule.PENALTY:
            respawn(fighter, fighter.spawn_position)
            fighter_out.emit(fighter, -1)
            fighter.combat.apply_environment_damage(rules.fall_damage)
        _:
            respawn(fighter, fighter.spawn_position, 0)
            fighter_out.emit(fighter, -1)

## Smash : une vie en moins ; réapparition sur la plateforme haute, ou KO à la dernière.
func _eject(fighter) -> void:
    var left := maxi(stocks_left(fighter) - 1, 0)
    _stocks[fighter] = left
    fighter_out.emit(fighter, left)
    if left <= 0:
        fighter.combat.knock_out()
        _park(fighter)
        fighter.visible = false
        return
    fighter.combat.damage_percent = 0
    respawn(fighter, smash_respawn_point(fighter))

## Point de réapparition en Smash : au-dessus de la plateforme haute, côté de départ du
## combattant (deux réapparitions simultanées ne se superposent pas).
func smash_respawn_point(fighter) -> Vector3:
    if respawn_platform == null:
        return fighter.spawn_position
    var center := OneWayPlatform.box_center_x(respawn_platform)
    var half := OneWayPlatform.box_half_width(respawn_platform)
    var side := -1.0 if fighter.spawn_position.x < center else 1.0
    return Vector3(center + side * minf(half * 0.5, 1.0), OneWayPlatform.box_top(respawn_platform) + 0.1, 0.0)

## Replace le combattant, sans élan ni action en cours, intangible `intangible` ticks
## (−1 = `rules.respawn_intangible_ticks`). Il garde la main.
func respawn(fighter, at: Vector3, intangible := -1) -> void:
    fighter.global_position = at
    fighter.velocity = Vector3.ZERO
    fighter.motor.reset()
    fighter.motor.launch(Vector2.ZERO, 0)
    fighter.motor.recoil = 0.0
    var combat = fighter.combat
    combat.stun_ticks = 0
    combat.attack_pending = false
    combat.clear_pose()
    combat.set_intangible_ticks(rules.respawn_intangible_ticks if intangible < 0 else intangible)

## Hors jeu (KO) : immobile au point de départ, sans plus tomber.
func _park(fighter) -> void:
    fighter.global_position = fighter.spawn_position
    fighter.velocity = Vector3.ZERO
    fighter.motor.launch(Vector2.ZERO, 0)
