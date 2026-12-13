extends Node
## TrainingRules (issue #15) : règles du mode entraînement (PV infinis, retour en place).
## Créé par FighterAI quand le combattant a une TrainingConfig ; nœud « AI/TrainingRules ».
##
## Ce n'est PAS l'IA : c'est une règle de mode, au même titre que la fin de manche de
## l'arène. Elle écrit la vie et la position des combattants, ce que l'IA ne fait jamais.
##
## PV infinis : sur `health_changed`, une vie tombée à 0 est remise à 1 avant le test de KO
## de FighterCombat._take_damage (le signal est émis juste avant ; tools/test_ai.gd vérifie
## qu'aucun KO ne survient). Les PV remontent au maximum après `refill_delay_ticks` sans
## coup reçu, pour que le joueur voie les dégâts de son combo.

var config: Resource
var _quiet := {}      # combattant -> ticks depuis le dernier coup encaissé
var _connected := {}  # combattant -> true

var dummy: CharacterBody3D:
    get: return get_parent().get_parent() as CharacterBody3D

func _targets() -> Array:
    var list: Array = []
    var fighter := dummy
    if fighter == null:
        return list
    list.append(fighter)
    var other = fighter.get(&"opponent")
    if config != null and config.infinite_health_player and is_instance_valid(other):
        list.append(other)
    return list

func _physics_process(_delta: float) -> void:
    if config == null:
        return
    for fighter in _targets():
        if not _connected.has(fighter):
            _connected[fighter] = true
            _quiet[fighter] = 0
            fighter.combat.health_changed.connect(_on_health_changed)
        _quiet[fighter] = int(_quiet.get(fighter, 0)) + 1
        var max_health: int = fighter.stats.max_health
        if config.infinite_health and _quiet[fighter] >= config.refill_delay_ticks and fighter.health < max_health:
            fighter.combat.health = max_health
            fighter.combat.health_changed.emit(fighter, max_health)
    var fighter := dummy
    if config.reset_delay_ticks > 0 and _quiet.get(fighter, 0) >= config.reset_delay_ticks \
            and fighter.global_position.distance_to(fighter.spawn_position) > config.reset_distance \
            and fighter.is_on_floor():
        reset_positions()

## Remet le mannequin (et le joueur si `reset_player_too`) à sa position de départ.
func reset_positions() -> void:
    var fighters: Array = [dummy]
    var other = dummy.get(&"opponent")
    if config != null and config.reset_player_too and is_instance_valid(other):
        fighters.append(other)
    for fighter in fighters:
        fighter.global_position = fighter.spawn_position
        fighter.velocity = Vector3.ZERO
        _quiet[fighter] = 0

func _on_health_changed(fighter: Node, health: int) -> void:
    if config == null or not config.infinite_health:
        return
    if not _targets().has(fighter):
        return
    if health < fighter.stats.max_health:
        _quiet[fighter] = 0
    if health <= 0:
        fighter.combat.health = 1
