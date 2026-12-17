class_name GameSettings
extends Resource

## Réglages joueur persistants (S3, issue #11). Un seul service pour tout le jeu :
## - réglages d'affichage et de confort, enregistrés dans `user://settings.cfg` (ConfigFile) ;
## - réglages des commandes tactiles : la ressource existante TouchControlsConfig (#6) est
##   réutilisée telle quelle (`touch`) et garde son fichier `user://touch_controls.cfg`, pour
##   ne perdre aucun réglage déjà enregistré sur un téléphone.
##
## Qui écoute `settings_changed` :
## - l'arène (`scripts/arena_3d.gd`, `_apply_settings()`) applique `reduced_effects` au décor
##   (SkyIsland.apply_reduced_effects, particules de la forêt) ;
## - POINT DE BRANCHEMENT #12 (VFX, shake caméra) : son composant expose
##   `set_reduced_effects(bool)` ; l'orchestrateur l'appelle dans `_apply_settings()` de l'arène,
##   avec `screen_shake` pour couper le shake (voir le commentaire à cet endroit).
## Le signal n'est émis que par `notify_changed()` (menu pause) ou après `load_from_disk()`.

signal settings_changed

const SAVE_PATH := "user://settings.cfg"
const SECTION := "display"
const MATCH_SECTION := "match"

## Mode « effets réduits » pour les téléphones modestes : pas de liseré ni de lumière de
## contour sur les combattants, moins de particules et de couches transparentes dans le décor,
## et (#12) VFX allégés. Faux par défaut : la direction « Elyndor suspendue » complète.
@export var reduced_effects := false
## Secousses de l'écran (shake caméra, #12) et vibrations éventuelles. Vrai par défaut ;
## à couper pour le confort (sensibilité au mouvement).
@export var screen_shake := true
## Dernier mode choisi à l'écran de sélection (#14) : id d'un `data/modes/*.tres`.
@export var mode_id: StringName = &"survival"
## Dernier niveau d'IA choisi (#14) : easy, normal ou hard (`data/ai/*.tres`). Normal par défaut.
@export var ai_level: StringName = &"normal"
## Personnages choisis (#16) : id d'un `data/fighters/*.tres` (Roster.IDS). Frost contre
## Cinder Warden par défaut (PROPOSITION).
@export var player_fighter: StringName = &"frost"
@export var opponent_fighter: StringName = &"cinder_warden"
## Réglages des commandes tactiles (côté, taille, opacité, zone morte).
var touch: TouchControlsConfig

func _init() -> void:
    touch = TouchControlsConfig.new()

## Émet `settings_changed` (appelé quand le joueur modifie un réglage).
func notify_changed() -> void:
    settings_changed.emit()

## Écrit les deux fichiers. Renvoie OK, ou le premier code d'erreur.
func save_to_disk(path := SAVE_PATH, touch_path := TouchControlsConfig.SAVE_PATH) -> int:
    var file := ConfigFile.new()
    file.set_value(SECTION, "reduced_effects", reduced_effects)
    file.set_value(SECTION, "screen_shake", screen_shake)
    file.set_value(MATCH_SECTION, "mode", String(mode_id))
    file.set_value(MATCH_SECTION, "ai_level", String(ai_level))
    file.set_value(MATCH_SECTION, "player", String(player_fighter))
    file.set_value(MATCH_SECTION, "opponent", String(opponent_fighter))
    var result := file.save(path)
    var touch_result := touch.save_to_disk(touch_path)
    return result if result != OK else touch_result

## Lit les deux fichiers ; une valeur absente ou un fichier absent garde la valeur par défaut.
func load_from_disk(path := SAVE_PATH, touch_path := TouchControlsConfig.SAVE_PATH) -> void:
    touch.load_from_disk(touch_path)
    var file := ConfigFile.new()
    if file.load(path) == OK:
        reduced_effects = bool(file.get_value(SECTION, "reduced_effects", reduced_effects))
        screen_shake = bool(file.get_value(SECTION, "screen_shake", screen_shake))
        mode_id = StringName(str(file.get_value(MATCH_SECTION, "mode", mode_id)))
        ai_level = StringName(str(file.get_value(MATCH_SECTION, "ai_level", ai_level)))
        player_fighter = StringName(str(file.get_value(MATCH_SECTION, "player", player_fighter)))
        opponent_fighter = StringName(str(file.get_value(MATCH_SECTION, "opponent", opponent_fighter)))
    settings_changed.emit()
