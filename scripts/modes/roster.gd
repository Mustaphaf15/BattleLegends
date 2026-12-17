class_name Roster
extends RefCounted
## Personnages jouables (#16) : identifiants, données (`data/fighters/<id>.tres`), modèle
## procédural et couleur de HUD. Utilisé par l'écran de sélection, l'arène, la simulation
## d'équilibrage et les tests. Aucune règle de combat ici : tout le kit est dans les données
## (FighterStats, AttackData, SpecialData).
## Fiches : docs/lore/BIBLE.md §2.5 ; équilibrage : docs/design/ROSTER_BALANCE.md.

## Ordre d'affichage.
const IDS: Array[StringName] = [&"frost", &"cinder_warden", &"zephyr", &"terra"]
## PROPOSITION : Frost contre Cinder Warden par défaut (comportement d'avant #16).
const DEFAULT_PLAYER: StringName = &"frost"
const DEFAULT_OPPONENT: StringName = &"cinder_warden"
## Nom court des boutons de sélection.
const SHORT_NAMES := {&"frost": "FROST", &"cinder_warden": "CINDER", &"zephyr": "ZEPHYR", &"terra": "TERRA"}
## Modèle procédural de chaque personnage (même squelette et mêmes poses que Frost).
const VISUALS := {
    &"frost": "res://scripts/frost_visual.gd",
    &"cinder_warden": "res://scripts/bot_visual.gd",
    &"zephyr": "res://scripts/visual/zephyr_visual.gd",
    &"terra": "res://scripts/visual/terra_visual.gd",
}
## Couleur de HUD = accent du royaume (BIBLE §2.4, PROPOSITION) : Nivareth (cyan glacé),
## Vulkhar (braise), Aeralis (or pâle), Thaloria (mousse). Aucune n'est cyan ni orange
## pour Zephyr et Terra.
const HUD_COLORS := {
    &"frost": Color("#a2f2ff"),
    &"cinder_warden": Color("#ff9e46"),
    &"zephyr": Color("#f2d88f"),
    &"terra": Color("#8fae5a"),
}

static func is_fighter(id: StringName) -> bool:
    return IDS.has(id)

static func stats_path(id: StringName) -> String:
    return "res://data/fighters/%s.tres" % id

## FighterStats du personnage `id` (null si inconnu).
static func load_stats(id: StringName) -> Resource:
    return load(stats_path(id)) if is_fighter(id) else null

static func visual_path(id: StringName) -> String:
    return VISUALS.get(id, VISUALS[DEFAULT_PLAYER])

static func hud_color(id: StringName) -> Color:
    return HUD_COLORS.get(id, Color("#d0eaff"))

static func short_name(id: StringName) -> String:
    return SHORT_NAMES.get(id, String(id).to_upper())

## Donne au combattant `fighter` (scripts/fighter_3d.gd) le personnage `id` : données, puis
## modèle procédural s'il diffère. Le modèle garde le nom de nœud d'origine. Renvoie faux
## si `id` est inconnu (le combattant reste tel quel).
static func apply(fighter: Node, id: StringName) -> bool:
    var stats: Resource = load_stats(id)
    if stats == null or fighter == null:
        return false
    if fighter.stats.id != id:
        fighter.stats = stats
    var script: Script = load(visual_path(id))
    var old: Node3D = fighter.frost_visual
    if not is_instance_valid(old) or old.get_script() != script:
        var visual := Node3D.new()
        visual.set_script(script)
        if is_instance_valid(old):
            visual.name = old.name
            fighter.remove_child(old)
            old.free()
        else:
            visual.name = "Visual"
        fighter.add_child(visual)
        fighter.frost_visual = visual
    fighter.reset_fighter()
    return true
