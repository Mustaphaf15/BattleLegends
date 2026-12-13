extends Resource
class_name TrainingConfig
## Mode entraînement (issue #15) : comportement du mannequin et règles simples.
## Activation : renseigner la propriété `training` du combattant mannequin (nœud Bot de
## scenes/arena_3d.tscn) avec un des fichiers data/ai/training_*.tres. Le menu de sélection
## de mode viendra avec #14 ; voir docs/design/AI_TRAINING.md. Valeurs PROPOSITION.
##
## Le mannequin passe par le même FighterInput que l'IA (source &"ai") ; les règles (PV
## infinis, retour en place) sont appliquées par TrainingRules, un composant de mode distinct.

enum Behavior {
    IDLE,         ## immobile, aucune action
    JUMP,         ## saute en boucle sur place
    GUARD,        ## garde maintenue en permanence (B)
    ATTACK_LOOP,  ## X en boucle, tourné vers le joueur, sans se déplacer
}

@export var behavior: Behavior = Behavior.IDLE
## Intervalle (ticks) entre deux actions du mannequin (saut, X).
@export_range(1, 600) var action_interval_ticks := 45

@export_group("Règles")
## PV infinis : le mannequin (et le joueur si `infinite_health_player`) ne tombe jamais KO ;
## ses PV remontent au maximum après `refill_delay_ticks` sans coup reçu.
@export var infinite_health := true
@export var infinite_health_player := true
@export var refill_delay_ticks := 90
## Retour en place : après `reset_delay_ticks` sans coup reçu, un mannequin éloigné de
## plus de `reset_distance` m de sa position de départ y revient (0 = désactivé).
@export var reset_delay_ticks := 120
@export var reset_distance := 0.5
## Le joueur revient aussi à sa position de départ lors de ce retour.
@export var reset_player_too := false
