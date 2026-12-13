extends Resource
class_name AiProfile
## Niveau de difficulté de l'IA (issue #15). Valeurs PROPOSITION, réglables dans
## data/ai/*.tres. Le code charge ce script par preload ; `class_name` sert à l'inspecteur.
##
## Les valeurs par défaut de ce script reproduisent EXACTEMENT l'IA historique (S3, #41) :
## réaction 12 ticks, poursuite jusqu'au contact, X dès que l'adversaire est vu à portée,
## ni garde, ni parade, ni spécial, ni erreur. Un combattant sans profil garde donc le
## comportement que test_bot.gd et test_fairness.gd vérifient.
##
## Équité (docs/design/AI_AUDIT.md) : un profil ne règle que la PERCEPTION et les DÉCISIONS
## de l'IA. Il ne touche jamais aux coups, aux dégâts ni à la vitesse : chaque niveau a
## exactement le kit du joueur (même FighterStats, mêmes AttackData et SpecialData).

@export var id: StringName = &"classic"
@export var display_name := "Classique"

@export_group("Perception")
## Temps de réaction en ticks (60 Hz) : l'IA décide avec l'état de l'adversaire tel qu'il
## était il y a `reaction_ticks` ticks (positions, attaque en cours, projectiles). Elle ne
## lit jamais l'entrée du joueur.
@export_range(1, 60) var reaction_ticks := 12

@export_group("Défense")
## Probabilité de garder (B maintenu) quand elle VOIT une attaque adverse menaçante
## (coup, spécial ou projectile proche), tirée une fois par attaque vue.
@export_range(0.0, 1.0) var guard_chance := 0.0
## Probabilité de tenter une parade (pression fraîche de B calée sur l'impact estimé)
## plutôt qu'une garde simple. Tirée seulement si l'impact est encore à venir.
@export_range(0.0, 1.0) var parry_chance := 0.0
## Durée de maintien de la garde après une attaque vue (prolongée par la suivante).
@export var guard_hold_ticks := 24
## Probabilité de riposter (lâcher B et frapper) dès la fin du blockstun d'un coup gardé :
## l'attaquant est alors en retard (COMBAT_SPEC §6, BAL-06). État propre, connu sans délai.
@export_range(0.0, 1.0) var counter_chance := 0.0
## Durée (ticks) de la fenêtre de riposte, pendant laquelle elle ne regarde plus.
@export var counter_ticks := 12
## Distance horizontale (m) en deçà de laquelle une attaque vue est jugée menaçante.
@export var threat_range := 2.6

@export_group("Attaque")
## Portée de déclenchement de X : |dx| ≤ x et |dy| ≤ y (COMBAT_SPEC §4, valeur historique).
@export var attack_range := Vector2(1.5, 0.9)
## Ticks minimum entre deux pressions de X décidées par l'IA (0 = à chaque tick, historique).
@export var attack_interval_ticks := 0
## Probabilité d'utiliser un spécial Y adapté à la situation, tirée à chaque décision.
@export_range(0.0, 1.0) var special_chance := 0.0
## Probabilité, à chaque décision, d'aller au contact ; sinon elle tient sa distance
## préférée. 1 = poursuite permanente (historique).
@export_range(0.0, 1.0) var aggression := 1.0
## Distance (m) tenue quand elle ne va pas au contact.
@export var preferred_distance := 0.4
## Une décision (agressivité, spécial, erreur) est prise tous les N ticks.
@export_range(1, 120) var decision_interval_ticks := 10

@export_group("Erreurs volontaires")
## Probabilité, à chaque décision, d'une erreur : X dans le vide un peu hors de portée, ou
## hésitation (aucune action pendant `hesitation_ticks`).
@export_range(0.0, 1.0) var mistake_chance := 0.0
@export var hesitation_ticks := 20

@export_group("Navigation")
## Délai minimum entre deux sauts de poursuite (ticks ; 54 = 0,9 s historique).
@export var jump_cooldown_ticks := 54

@export_group("Aléatoire")
## Graine du RandomNumberGenerator de l'IA : à graine égale, décisions identiques.
@export var rng_seed := 15
