class_name ModeCatalog
extends RefCounted
## Modes et niveaux d'IA proposés à l'écran de sélection (#14), et passage du choix à
## l'arène. Préréglages : `data/modes/<id>.tres` (MatchRules) ; niveaux : `data/ai/<id>.tres`.

const ARENA_SCENE := "res://scenes/arena_3d.tscn"
const MODE_SELECT_SCENE := "res://scenes/ui/mode_select.tscn"
## Ordre d'affichage des boutons.
const MODE_IDS: Array[StringName] = [&"survival", &"smash", &"competitive", &"training"]
const DEFAULT_MODE: StringName = &"survival"
const AI_LEVELS: Array[StringName] = [&"easy", &"normal", &"hard"]
const AI_LEVEL_NAMES := {&"easy": "FACILE", &"normal": "NORMAL", &"hard": "DIFFICILE"}
## PROPOSITION (AI_LEVELS.md §5, décision 1) : Normal par défaut.
const DEFAULT_AI_LEVEL: StringName = &"normal"

## Choix en attente pour la prochaine arène chargée (écran de sélection -> arène).
## Vide = l'arène garde ses réglages de scène (tests, lancement direct de l'arène).
static var pending_mode: StringName = &""
static var pending_ai_level: StringName = &""
## Personnages en attente (#16) : ids de Roster ; vide = personnages de la scène.
static var pending_player: StringName = &""
static var pending_opponent: StringName = &""

static func is_mode(id: StringName) -> bool:
    return MODE_IDS.has(id)

static func is_ai_level(id: StringName) -> bool:
    return AI_LEVELS.has(id)

static func rules_path(id: StringName) -> String:
    return "res://data/modes/%s.tres" % id

## Préréglage du mode `id` (Survival si inconnu).
static func load_rules(id: StringName) -> Resource:
    return load(rules_path(id if is_mode(id) else DEFAULT_MODE))

## Profil d'IA du niveau `id` (Normal si inconnu).
static func load_ai_profile(id: StringName) -> Resource:
    return load("res://data/ai/%s.tres" % (id if is_ai_level(id) else DEFAULT_AI_LEVEL))

## Mémorise le choix pour l'arène qui va être chargée (personnages : #16, facultatifs).
static func request(mode: StringName, ai_level: StringName, player: StringName = &"", opponent: StringName = &"") -> void:
    pending_mode = mode
    pending_ai_level = ai_level
    pending_player = player
    pending_opponent = opponent

## Rend le choix en attente ([mode, niveau, joueur, adversaire], vides si aucun) et l'efface.
static func take_request() -> Array:
    var request_list := [pending_mode, pending_ai_level, pending_player, pending_opponent]
    pending_mode = &""
    pending_ai_level = &""
    pending_player = &""
    pending_opponent = &""
    return request_list
