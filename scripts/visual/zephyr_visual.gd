extends "res://scripts/frost_visual.gd"

## Zephyr (#16) : combattant du vent d'Aeralis, modèle procédural original low-poly.
## Même squelette, mêmes poses et même couche procédurale synchronisée sur les frames que
## Frost (#12) : seules la géométrie et les matériaux changent.
## Silhouette (BIBLE §2.5, PROPOSITION) : fine et élancée, lignes longues et flottantes
## (écharpe à deux pans, ailerons dorsaux, capuchon effilé), jamais de cristaux.
## Palette d'Aeralis (BIBLE §2.4) : ciel haut #2f4f6a, #5fa8b8, #9fd8cf, #e8f1ee, or pâle #f2d88f.

const SCARF_SWAY := 0.18
var scarf: Node3D
var _scarf_clock := 0.0

func _ready() -> void:
    element = &"wind"
    super._ready()
    var sky := material(Color("2f4f6a"), 0.6)
    var teal := material(Color("5fa8b8"), 0.45)
    var mint := material(Color("9fd8cf"), 0.3, true)
    var pale := material(Color("e8f1ee"), 0.5)
    var gold := material(Color("f2d88f"), 0.4, true)
    for part in find_children("*", "MeshInstance3D", true, false):
        match String(part.name):
            "Torso", "Shoulder", "Greave": part.material_override = teal
            "Head": part.material_override = pale
            "Hand": part.material_override = mint
            _: part.material_override = sky
    # Aucun cristal : couronne, cristaux dorsaux et pointes d'épaule retirés.
    for index in range(3):
        get_node("Rig/Crown" + str(index)).free()
        get_node("Rig/BackCrystal" + str(index)).free()
    var rig: Node3D = get_node("Rig")
    get_node("Rig/Torso").scale = Vector3(0.8, 1.05, 0.8)
    get_node("Rig/Waist").scale = Vector3(0.8, 1.0, 0.85)
    # Bandeau doré à la place du cristal de poitrine.
    var band: Node3D = get_node("Rig/ChestCrystal")
    band.material_override = gold
    band.rotation.z = 0.0
    band.scale = Vector3(2.4, 0.3, 1.0)
    get_node("Rig/Eyes").material_override = gold
    # Capuchon effilé, pointe vers l'arrière.
    var hood: Node3D = get_node("Rig/Helmet")
    hood.material_override = teal
    hood.scale = Vector3(0.95, 1.3, 1.05)
    box("HoodTip", rig, Vector3(-0.3, 2.06, -0.02), Vector3(0.42, 0.1, 0.3), teal).rotation.z = 0.35
    for side in ["L", "R"]:
        get_node("Rig/Arm" + side + "/ShoulderSpike").free()
        get_node("Rig/Arm" + side + "/Shoulder").scale = Vector3(0.75, 0.8, 0.75)
        get_node("Rig/Arm" + side + "/Gauntlet").scale = Vector3(0.75, 1.05, 0.8)
        get_node("Rig/Arm" + side).position.x *= 0.85
        get_node("Rig/Leg" + side + "/Greave").scale = Vector3(0.8, 1.05, 0.8)
        # Brassard flottant (ligne longue).
        box("Ribbon", get_node("Rig/Arm" + side), Vector3(-0.16, -0.3, 0.0), Vector3(0.05, 0.62, 0.16), mint).rotation.z = 0.25
    # Ailerons dorsaux : deux lignes longues inclinées vers l'arrière.
    for index in range(2):
        var fin := box("Fin" + str(index), rig, Vector3(-0.26 - 0.06 * index, 1.62 - 0.12 * index, -0.12 + 0.24 * index),
                Vector3(0.06, 1.05 - 0.2 * index, 0.05), mint)
        fin.rotation.z = 0.85 + 0.15 * index
    # Écharpe à deux pans, qui flotte derrière (animée dans _process).
    scarf = joint("Scarf", rig, Vector3(-0.12, 1.6, 0.0))
    box("ScarfKnot", scarf, Vector3(0.05, 0.0, 0.0), Vector3(0.36, 0.12, 0.46), gold)
    box("ScarfTail0", scarf, Vector3(-0.55, -0.06, 0.06), Vector3(1.0, 0.1, 0.2), gold).rotation.z = 0.12
    box("ScarfTail1", scarf, Vector3(-0.45, -0.22, -0.06), Vector3(0.8, 0.08, 0.16), gold).rotation.z = 0.3
    # Rafales en orbite à la place des éclats de glace (même nœud, même animation).
    for child in ice_effect.get_children():
        child.free()
    for index in range(3):
        var angle := TAU * index / 3.0
        var streak := box("Gust" + str(index), ice_effect, Vector3(cos(angle) * 0.95, sin(angle) * 0.65, 0.25), Vector3(0.55, 0.035, 0.035), mint)
        streak.rotation.z = angle + PI / 2.0
        streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _process(delta: float) -> void:
    super._process(delta)
    if scarf == null:
        return
    _scarf_clock += delta
    # L'écharpe flotte plus fort en course, en saut et pendant une action.
    var lift := 0.35 if state in ["Run", "Jump", "Fall", "Attack"] else 0.1
    scarf.rotation.z = lift + SCARF_SWAY * sin(_scarf_clock * 7.0)
