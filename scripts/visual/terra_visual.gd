extends "res://scripts/frost_visual.gd"

## Terra (#16) : combattante de la terre de Thaloria, modèle procédural original low-poly.
## Même squelette, mêmes poses et même couche procédurale synchronisée sur les frames que
## Frost (#12) : seules la géométrie et les matériaux changent.
## Silhouette (BIBLE §2.5, PROPOSITION) : masse large et basse, plaques de roche, lignes
## horizontales (épaulières en dalles, ceinture, plaque dorsale), poings de pierre ;
## ni cornes (Cinder) ni cristaux (Frost).
## Palette de Thaloria (BIBLE §2.4) : #3a2e25, #7a5a3a, ocre #b89a62, mousse #6f8a4a,
## accent #d9c9a3 (veines lumineuses).

func _ready() -> void:
    element = &"earth"
    super._ready()
    var dark := material(Color("3a2e25"), 0.95)
    var brown := material(Color("7a5a3a"), 0.9)
    var ochre := material(Color("b89a62"), 0.85)
    var moss := material(Color("6f8a4a"), 0.9)
    var vein := material(Color("d9c9a3"), 0.5, true)
    for part in find_children("*", "MeshInstance3D", true, false):
        match String(part.name):
            "Torso", "Greave": part.material_override = brown
            "Shoulder", "Hand", "Head": part.material_override = ochre
            _: part.material_override = dark
    for index in range(3):
        get_node("Rig/Crown" + str(index)).free()
        get_node("Rig/BackCrystal" + str(index)).free()
    var rig: Node3D = get_node("Rig")
    get_node("Rig/Torso").scale = Vector3(1.4, 0.92, 1.25)
    get_node("Rig/Waist").scale = Vector3(1.75, 1.4, 1.3)
    # Tête basse, enfoncée entre les épaules, sous une dalle plate.
    var head: Node3D = get_node("Rig/Head")
    head.position.y = 1.72
    head.scale = Vector3(0.95, 0.8, 1.0)
    var slab: Node3D = get_node("Rig/Helmet")
    slab.material_override = brown
    slab.position.y = 1.9
    slab.scale = Vector3(1.45, 0.85, 1.2)
    get_node("Rig/Visor").position.y = 1.75
    var eyes: Node3D = get_node("Rig/Eyes")
    eyes.position.y = 1.76
    eyes.material_override = vein
    # Veine lumineuse horizontale à la place du cristal de poitrine.
    var core: Node3D = get_node("Rig/ChestCrystal")
    core.material_override = vein
    core.rotation.z = 0.0
    core.scale = Vector3(3.2, 0.25, 1.0)
    for side in [-1, 1]:
        var suffix := "L" if side < 0 else "R"
        var arm: Node3D = get_node("Rig/Arm" + suffix)
        arm.position.x = side * 0.66
        get_node("Rig/Arm" + suffix + "/ShoulderSpike").free()
        # Épaulière en dalle large et plate, couverte de mousse.
        get_node("Rig/Arm" + suffix + "/Shoulder").scale = Vector3(1.6, 0.8, 1.3)
        box("MossCap", arm, Vector3(0.0, 0.16, 0.0), Vector3(0.6, 0.07, 0.6), moss)
        get_node("Rig/Arm" + suffix + "/Gauntlet").scale = Vector3(1.35, 1.0, 1.25)
        get_node("Rig/Arm" + suffix + "/Hand").scale = Vector3(1.6, 1.5, 1.4)
        var leg: Node3D = get_node("Rig/Leg" + suffix)
        leg.position.x = side * 0.3
        get_node("Rig/Leg" + suffix + "/Greave").scale = Vector3(1.35, 0.95, 1.2)
        get_node("Rig/Leg" + suffix + "/Boot").scale = Vector3(1.3, 1.0, 1.1)
    # Lignes horizontales : ceinture de plaques et plaque dorsale.
    box("BeltPlate", rig, Vector3(0, 0.98, 0.0), Vector3(1.12, 0.1, 0.54), moss)
    box("BackPlate", rig, Vector3(-0.05, 1.3, -0.34), Vector3(1.05, 0.5, 0.2), brown)
    box("BackVein", rig, Vector3(-0.05, 1.3, -0.45), Vector3(0.8, 0.06, 0.03), vein)
    # Cailloux en orbite à la place des éclats de glace (même nœud, même animation).
    for child in ice_effect.get_children():
        child.free()
    for index in range(4):
        var angle := TAU * index / 4.0
        var pebble := box("Pebble" + str(index), ice_effect, Vector3(cos(angle) * 0.95, sin(angle) * 0.55, 0.25), Vector3(0.13, 0.1, 0.12), ochre)
        pebble.rotation = Vector3(0.4, 0.3, angle)
        pebble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
