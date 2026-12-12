extends "res://scripts/combat/attack_data.gd"
class_name SpecialData
## Spécial Y (#10, COMBAT_SPEC §9). Étend AttackData : les champs de coup (startup,
## active, recovery, damage, hitstun, hitstop, knockback, hitbox…) gardent leur sens,
## en ticks entiers à 60 Hz. Les valeurs des .tres de data/specials/** sont des
## PROPOSITIONS paramétrables. Lecture seule à l'exécution.
## Le code charge ce script par preload ; `class_name` sert seulement à l'inspecteur.

## Comportement à l'activation (premier tick actif, après `startup`).
enum Kind {
    PROJECTILE,  ## tire un projectile (scenes/combat/projectile.tscn)
    DASH,        ## motor.launch horizontal pendant `active` ticks, hitbox au corps
    RISE,        ## motor.launch vertical, hitbox au corps, une fois par vol
    BARRIER,     ## pose un mur qui détruit les projectiles adverses
    WAVE,        ## onde au sol des deux côtés (hitbox centrée sur le lanceur)
}

@export var display_name := "Spécial"
@export var kind: Kind = Kind.PROJECTILE
@export_group("Resource")
## Recharge propre à ce spécial, comptée à partir du déclenchement (ticks).
@export var cooldown_ticks := 120
## Utilisable une seule fois entre deux contacts avec le sol (spéciaux haut).
@export var once_per_air := false
@export_group("Pose")
## Pose existante jouée pendant tout le spécial (Attack, Parry).
@export var pose := "Attack"
## Ancré au sol pendant le spécial (vitesse horizontale nulle), sauf DASH et RISE.
@export var root_on_ground := true
@export_group("Motion")
## DASH : vitesse horizontale (m/s, x dans le sens du spécial) tenue `active` ticks.
## RISE : vitesse (x orienté, y vers le haut) donnée au premier tick actif.
@export var launch_velocity := Vector2.ZERO
@export_group("Armor")
## Super-armure : absorbe `armor_hits` coups (Result.ARMORED) entre le tick
## `armor_from` et la fin de la phase active. 0 = pas d'armure.
@export var armor_hits := 0
@export var armor_from := 1
@export_group("Projectile")
## Point d'apparition relatif aux pieds, x dans le sens du spécial.
@export var spawn_offset := Vector2(0.7, 1.2)
## Vitesse initiale (m/s, x orienté) et gravité propre (m/s², 0 = trajectoire droite).
@export var projectile_velocity := Vector2(14.0, 0.0)
@export var projectile_gravity := 0.0
## Durée de vie bornée (ticks) ; le projectile disparaît aussi au premier contact.
@export var projectile_lifetime := 50
## Le projectile disparaît en touchant le décor (couche 1) en descente.
@export var projectile_hits_world := false
## Style visuel du maillage simple : &"crystal" (Frost) ou &"ember" (Cinder).
@export var projectile_style: StringName = &"crystal"
@export var projectile_color := Color(0.55, 0.85, 1.0)
@export_group("Barrier")
## Mur : durée (ticks), centre (relatif aux pieds, x orienté) et taille dans le plan XY.
@export var barrier_ticks := 120
@export var barrier_offset := Vector2(1.0, 1.1)
@export var barrier_size := Vector2(0.5, 2.2)
@export_group("Status")
## Ralentissement appliqué sur HIT : vitesse de déplacement × (1 − slow_ratio)
## pendant slow_ticks. Non cumulable (durée rafraîchie, ratio non multiplié).
@export_range(0.0, 0.9) var slow_ratio := 0.0
@export var slow_ticks := 0
