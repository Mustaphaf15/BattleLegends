class_name MatchRules
extends Resource
## Règles d'un mode de jeu (issue #14). Un préréglage `.tres` par mode dans `data/modes/`.
## Spécification : docs/design/COMBAT_SPEC.md §10 ; détail et formules : docs/design/MODES.md.
##
## Appliquées par `MatchController` (scripts/modes/match_controller.gd), nœud de l'arène.
## Les combattants ne lisent que `combat.match_rules` (dégâts en pourcentage et éjection en
## Smash) ; tout le reste (zones d'éjection, vies, chute, sauvetage de Luna, mannequin) est
## une règle d'arène. Toutes les valeurs sont des PROPOSITIONS réglables.

## Condition de victoire et HUD.
enum Kind {
    SURVIVAL,  ## barre de PV ; KO à 0 PV
    SMASH,     ## pourcentage de dégâts qui monte ; éjection hors zone ; vies (stocks)
}
## Règle de chute sous le filet de sécurité du Motor (y = −8), une fois Luna épuisée.
enum FallRule {
    FREE_RESPAWN,  ## comportement d'avant #14 : réapparition au départ, sans pénalité
    PENALTY,       ## réapparition au départ, −`fall_damage` PV, intangibilité (Survival)
    LOSE_STOCK,    ## éjection : une vie en moins (Smash)
}

@export var id: StringName = &"survival"
@export var display_name := "Survival"
## Une ligne, affichée sous le bouton de l'écran de sélection.
@export var description := ""
@export var kind: Kind = Kind.SURVIVAL
@export var fall_rule: FallRule = FallRule.PENALTY
## PV perdus à chaque chute (FallRule.PENALTY). COMBAT_SPEC §10.1 : 15 (décision ouverte n° 4).
@export_range(0, 100) var fall_damage := 15
## Intangibilité après une réapparition (chute ou éjection), en ticks à 60 Hz (§4 : 90 f).
## Le combattant reste jouable ; elle s'arrête dès qu'il attaque (`combat.set_intangible_ticks`).
@export_range(0, 600) var respawn_intangible_ticks := 90

@export_group("Luna")
## Sauvetages de Luna par combattant et par match (0 = désactivé). Écrit dans LunaRescue.
@export_range(0, 9) var rescues_per_fighter := 1
## Intangibilité au lâcher de Luna (#48), en ticks.
@export_range(0, 600) var rescue_intangible_ticks := 30

@export_group("Smash")
## Vies par combattant.
@export_range(1, 9) var stocks := 3
## Pourcentage maximum.
@export var max_percent := 999
## Vitesse d'éjection (m/s), PROPOSITION fondée sur COMBAT_SPEC §10.2 :
##   v = base + croissance × (dégâts / dégâts_réf) × (pct / 100) × (100 / poids)
## - base = norme du `knockback` du coup (AttackData, X3 Frost : 4 m/s, comme la spec) ;
## - croissance = `knockback_growth` (9 m/s, X3 Frost dans la spec), pondérée par les
##   dégâts du coup rapportés à `knockback_reference_damage` (9 = X3) : un X1 éjecte moins ;
## - pct = pourcentage de la cible APRÈS le coup ; poids de la cible (`weights`).
@export var knockback_growth := 9.0
@export var knockback_reference_damage := 9.0
## #16 (PROPOSITION) : exposant de (dégâts / dégâts_réf) dans la croissance. 1 = formule de
## #14 (un coup qui fait 1,35 fois plus de dégâts fait monter le % ET éjecte 1,35 fois plus
## fort : avantage au carré pour les gros frappeurs, Smash déséquilibré, ROSTER_BALANCE.md).
## 0 = la croissance ne dépend que du % (qui compte déjà les dégâts) ; la base du coup
## (`AttackData.knockback`) garde un X1 moins éjectant qu'un X3.
@export_range(0.0, 1.0) var knockback_damage_exponent := 0.0
## Poids par FighterStats.id (spec §10.2 : Frost 95, Cinder Warden 115) ; sinon `default_weight`.
## #16 (PROPOSITION, ROSTER_BALANCE.md §4.2) : Zephyr léger (88), Cinder 100, Frost 110,
## Terra lourde (118).
@export var weights := {&"frost": 110.0, &"cinder_warden": 100.0, &"zephyr": 88.0, &"terra": 118.0}
@export var default_weight := 100.0
## En dessous de cette vitesse, le coup garde son recul habituel (pas d'éjection).
@export var launch_min_speed := 6.0
## Angle d'éjection (degrés au-dessus de l'horizontale) d'un coup sans composante verticale.
@export var launch_angle_deg := 40.0
## Durée pendant laquelle la vitesse horizontale d'éjection est tenue (Motor.launch) :
## `launch_lock_per_speed × v` ticks, plafonnée à `max_launch_lock_ticks`. Distance
## horizontale ≈ v·cos(a) × durée : elle croît comme v², donc avec le pourcentage.
@export var launch_lock_per_speed := 3.5
@export var max_launch_lock_ticks := 90
## Zones d'éjection (monde, m), spec §10.2 : x ±14, y > +12, y < −6 (hors de l'écran).
@export var blast_left := -14.0
@export var blast_right := 14.0
@export var blast_top := 12.0
@export var blast_bottom := -6.0

@export_group("Entraînement")
## Mannequin (TrainingConfig, data/ai/training_*.tres) ; vide = combat contre l'IA.
@export var training: Resource
## Le niveau d'IA choisi s'applique (faux pour le mannequin).
@export var uses_ai_level := true

@export_group("Compétitif")
## Préréglage compétitif : aucune aide (Luna) ni aléa de match. Seul aléa du jeu : l'IA,
## semée par une graine fixe (AiProfile.rng_seed) donc reproductible.
@export var competitive := false

func is_smash() -> bool:
    return kind == Kind.SMASH

func weight_of(fighter_id: StringName) -> float:
    return float(weights.get(fighter_id, default_weight))

## Vitesse d'éjection (m/s) d'un coup de `knockback_base` m/s et `damage` dégâts, sur une
## cible à `percent` % (après le coup) de poids `weight`.
func launch_speed(knockback_base: float, damage: float, percent: float, weight: float) -> float:
    var ratio := maxf(damage, 0.0) / maxf(knockback_reference_damage, 0.001)
    var growth := knockback_growth * pow(ratio, knockback_damage_exponent)
    return knockback_base + growth * (percent / 100.0) * (100.0 / maxf(weight, 1.0))

## Ticks pendant lesquels la vitesse horizontale d'éjection est tenue.
func launch_lock_ticks(speed: float) -> int:
    return clampi(roundi(launch_lock_per_speed * speed), 0, max_launch_lock_ticks)

## Vrai si `position` est hors des zones d'éjection.
func is_out_of_blast_zone(position: Vector3) -> bool:
    return position.x < blast_left or position.x > blast_right \
            or position.y > blast_top or position.y < blast_bottom
