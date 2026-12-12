extends Resource
class_name FighterStats
## Données d'un personnage (issue #7, M1). Voir docs/architecture/MODULAR_PLAN.md §2.4.
## Valeurs par défaut = Frost actuel. Ne jamais modifier une instance partagée à
## l'exécution : le combattant travaille sur sa copie (fighter_3d.gd, setter `stats`).
## Le code charge ce script par preload ; `class_name` sert seulement à l'inspecteur.

@export var id: StringName = &"frost"
@export var display_name := "Frost"
@export_group("Movement")
@export var move_speed := 7.0
@export var jump_speed := 11.0
@export var gravity := 26.0
## Valeurs PROPOSITION de #5 (COMBAT_SPEC §3), timers en ticks physiques (60 Hz).
@export var double_jump_speed := 9.5
@export var max_air_jumps := 1
@export var coyote_ticks := 6
@export var jump_buffer_ticks := 6
## Relâcher le saut en montée multiplie vy par ce facteur (1.0 désactive le saut court).
## 0.36 donne le saut court validé d'environ 0,6 m (MOV-15).
@export_range(0.0, 1.0) var jump_release_multiplier := 0.36
@export var max_fall_speed := 16.0
## Bas + A sur une plateforme traversable : traversée pendant ce nombre de ticks, ou
## jusqu'à ce que les pieds soient à cette profondeur sous le dessus.
@export var drop_through_ticks := 12
@export var drop_through_depth := 0.3
@export var drop_axis_threshold := -0.5
## Tolérance d'atterrissage traversable : max(min, |vy|·dt + 0.02).
@export var one_way_min_tolerance := 0.1
@export_group("Combat")
@export var max_health := 100
@export var attack_damage := 12
@export var attack_interval := 0.65
@export var attack_windup := 0.14
@export var hitstun := 0.35
@export var recoil_speed := 3.0
@export_group("Attacks")
## #8 (COMBAT_SPEC §6) : attaques normales du personnage (AttackData, ticks à 60 Hz).
## X1-X2-X3 au sol (annulations par AttackData.cancel_into), Haut+X, Bas+X, X aérien.
## Valeurs PROPOSITION ; défauts = Frost.
@export var attack_x1: Resource = preload("res://data/attacks/frost/x1.tres")
@export var attack_x2: Resource = preload("res://data/attacks/frost/x2.tres")
@export var attack_x3: Resource = preload("res://data/attacks/frost/x3.tres")
@export var attack_up: Resource = preload("res://data/attacks/frost/up.tres")
@export var attack_down: Resource = preload("res://data/attacks/frost/down.tres")
@export var attack_air: Resource = preload("res://data/attacks/frost/air.tres")
## Tampon d'entrée X : une pression reste valable ce nombre de ticks.
@export var attack_buffer_ticks := 6
## Seuil de l'axe vertical pour Haut+X / Bas+X (la direction dominante l'emporte).
@export_range(0.0, 1.0) var attack_direction_threshold := 0.5
## Hitstun decay : chaque coup consécutif sans retour au neutre retire ce nombre de ticks…
@export var hitstun_decay_ticks := 2
## … sans descendre sous ce plancher (ni sous le hitstun d'origine s'il est plus court).
@export var hitstun_decay_min_ticks := 8
## Retour au neutre : ce nombre de ticks actionnables consécutifs remet à zéro le compteur
## de coups consécutifs et lève la protection anti-reprise après un finisher (X3).
@export var combo_reset_actionable_ticks := 10
