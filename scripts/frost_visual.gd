extends Node3D

## Original procedural ice sentinel. All geometry and poses are authored here.
##
## #12 — couche procédurale par-dessus l'AnimationPlayer (poses de base inchangées) :
## - l'AnimationPlayer est avancé à la main (mode MANUAL) dans _process, puis la couche
##   procédurale est appliquée : l'ordre est déterministe ;
## - attaque et spécial SYNCHRONISÉS sur les frames du coup en cours (AttackData /
##   SpecialData) : anticipation pendant la startup, pose de frappe pendant TOUTES les
##   frames actives et seulement elles, retour pendant la recovery, tassement pendant le
##   landing lag (`pose_phase` : windup, strike, recover, landing) ;
## - squash et stretch au saut et à l'atterrissage, recul au coup encaissé, tremblement
##   pendant le hitstop, posture de garde abaissée, flash d'émission à la parade, KO tassé.
## La façade appelle sync_fighter(self) à chaque tick (update_visual) ; CombatVfx appelle
## react_to_hit / flash / on_takeoff / on_landing.
const ANIMATIONS := ["Idle", "Run", "Jump", "Fall", "Attack", "Block", "Parry", "Hit", "KO"]
const CombatTypes = preload("res://scripts/combat/combat_types.gd")
## Pose procédurale par coup : bras (R, L ou both), angle d'anticipation et de frappe des
## bras (rad, + = vers l'avant), inclinaison du buste (rad, − = penché en avant) à
## l'anticipation et à la frappe, fente (m vers l'avant) et tassement (m) à la frappe.
const ATTACK_POSES := {
    &"x1": {"arm": "R", "windup": -0.7, "strike": 1.65, "lean_windup": 0.08, "lean_strike": -0.12, "lunge": 0.12, "crouch": 0.0},
    &"x2": {"arm": "L", "windup": -0.8, "strike": 1.7, "lean_windup": 0.1, "lean_strike": -0.16, "lunge": 0.16, "crouch": 0.0},
    &"x3": {"arm": "both", "windup": -2.5, "strike": 1.25, "lean_windup": 0.22, "lean_strike": -0.32, "lunge": 0.26, "crouch": 0.12},
    &"up": {"arm": "R", "windup": 0.3, "strike": 3.0, "lean_windup": -0.08, "lean_strike": 0.12, "lunge": 0.0, "crouch": -0.08},
    &"down": {"arm": "R", "windup": -0.4, "strike": 0.85, "lean_windup": 0.05, "lean_strike": -0.3, "lunge": 0.18, "crouch": 0.22},
    &"air": {"arm": "both", "windup": -0.9, "strike": 1.9, "lean_windup": 0.15, "lean_strike": -0.25, "lunge": 0.1, "crouch": 0.0},
    &"special": {"arm": "both", "windup": -1.1, "strike": 1.8, "lean_windup": 0.15, "lean_strike": -0.2, "lunge": 0.15, "crouch": 0.05},
}
## Élément du personnage (couleur des impacts et des spéciaux, CombatVfx).
var element := &"ice"
var animation_player: AnimationPlayer
var ice_effect: Node3D
var state := ""
var effect_clock := 0.0
## Phase de la pose procédurale d'action : "", windup, strike, recover, landing.
var pose_phase := ""
## Identifiant du coup dont la pose est jouée (&"" sans coup).
var pose_attack: StringName = &""
var _rig: Node3D
var _arms := {}
var _base_rig_position := Vector3.ZERO
var _base_tilt := 0.0
var _arm_override := {}
var _tilt_override := NAN
var _rig_offset := Vector3.ZERO
var _squash := 0.0
var _flinch := 0.0
var _flinch_dir := 1.0
var _tremble := 0.0
var _tremble_tick := 0
var _flash_ticks := 0
var _flash_total := 1
var _flash_color := Color.WHITE
var _materials: Array = []
var _fighter: Node

func _ready() -> void:
    var armor := material(Color("287dba"), 0.55)
    var dark := material(Color("123e69"), 0.7)
    var ice := material(Color("a2f2ff"), 0.22, true)
    var pale := material(Color("d0eaff"), 0.5)
    var rig := joint("Rig", self, Vector3.ZERO)
    box("Torso", rig, Vector3(0, 1.25, 0), Vector3(0.76, 0.65, 0.42), armor)
    box("Waist", rig, Vector3(0, 0.86, 0), Vector3(0.48, 0.19, 0.35), dark)
    box("ChestCrystal", rig, Vector3(0, 1.28, 0.25), Vector3(0.19, 0.28, 0.12), ice).rotation.z = PI / 4
    box("Head", rig, Vector3(0, 1.82, 0), Vector3(0.45, 0.44, 0.38), pale)
    box("Helmet", rig, Vector3(0, 2.03, -0.025), Vector3(0.55, 0.16, 0.44), armor)
    box("Visor", rig, Vector3(0, 1.86, 0.2), Vector3(0.39, 0.10, 0.035), dark)
    box("Eyes", rig, Vector3(0, 1.87, 0.225), Vector3(0.30, 0.035, 0.025), ice)
    for side in [-1, 1]:
        var suffix := "L" if side < 0 else "R"
        var arm := joint("Arm" + suffix, rig, Vector3(side * 0.48, 1.48, 0))
        box("Shoulder", arm, Vector3.ZERO, Vector3(0.36, 0.31, 0.46), armor)
        box("Gauntlet", arm, Vector3(0, -0.36, 0), Vector3(0.24, 0.53, 0.3), dark)
        box("Hand", arm, Vector3(0, -0.65, 0), Vector3(0.26, 0.22, 0.3), ice)
        crystal("ShoulderSpike", arm, Vector3(side * 0.06, 0.25, 0), 0.16, 0.52, ice).rotation.z = -side * 0.4
        var leg := joint("Leg" + suffix, rig, Vector3(side * 0.23, 0.81, 0))
        box("Greave", leg, Vector3(0, -0.32, 0), Vector3(0.32, 0.64, 0.36), armor)
        box("Boot", leg, Vector3(0.04, -0.69, 0.06), Vector3(0.40, 0.22, 0.48), dark)
    for index in range(3):
        crystal("Crown" + str(index), rig, Vector3((index - 1) * 0.17, 2.16, -0.025), 0.09, 0.40 if index == 1 else 0.27, ice)
    # Faceted back crystals make Frost recognizable in silhouette.
    for index in range(3):
        crystal("BackCrystal" + str(index), rig, Vector3((index - 1) * 0.25, 1.52, -0.3), 0.11, 0.5, ice).rotation.x = -0.55
    ice_effect = joint("IceEffect", self, Vector3(0, 1.15, 0))
    for index in range(5):
        var angle := TAU * index / 5.0
        var shard := crystal("Shard" + str(index), ice_effect, Vector3(cos(angle) * 0.9, sin(angle) * 0.6, 0.25), 0.045, 0.20, ice)
        shard.rotation.z = -angle
        shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _build_animations()
    _rig = rig
    _arms = {"R": get_node("Rig/ArmR"), "L": get_node("Rig/ArmL")}
    play_state("Idle")

func material(color: Color, roughness: float, glowing := false) -> StandardMaterial3D:
    var result := StandardMaterial3D.new()
    result.albedo_color = color
    result.roughness = roughness
    result.metallic = 0.18
    # Émission toujours active (noire hors cristaux) : le flash de parade (#12) ne change
    # que sa couleur, sans recompiler de shader en plein combat.
    result.emission_enabled = true
    result.emission = color * 0.35 if glowing else Color.BLACK
    return result

func joint(title: String, parent: Node3D, location: Vector3) -> Node3D:
    var result := Node3D.new()
    result.name = title
    result.position = location
    parent.add_child(result)
    return result

func box(title: String, parent: Node3D, location: Vector3, size: Vector3, surface: Material) -> MeshInstance3D:
    var mesh := BoxMesh.new()
    mesh.size = size
    return mesh_part(title, parent, location, mesh, surface)

func crystal(title: String, parent: Node3D, location: Vector3, radius: float, height: float, surface: Material) -> MeshInstance3D:
    var mesh := CylinderMesh.new()
    mesh.top_radius = 0.0
    mesh.bottom_radius = radius
    mesh.height = height
    mesh.radial_segments = 5
    mesh.rings = 1
    return mesh_part(title, parent, location, mesh, surface)

func mesh_part(title: String, parent: Node3D, location: Vector3, mesh: Mesh, surface: Material) -> MeshInstance3D:
    var result := MeshInstance3D.new()
    result.name = title
    result.mesh = mesh
    result.material_override = surface
    result.position = location
    parent.add_child(result)
    return result

func _build_animations() -> void:
    animation_player = AnimationPlayer.new()
    animation_player.name = "AnimationPlayer"
    # Avancé à la main dans _process, juste avant la couche procédurale (#12).
    animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    add_child(animation_player)
    var library := AnimationLibrary.new()
    for title in ANIMATIONS:
        var animation := Animation.new()
        animation.length = 0.65 if title == "Run" else 1.2
        if title == "Attack" or title == "Parry" or title == "Hit":
            animation.length = 0.4
        if title == "Idle" or title == "Run" or title == "Block":
            animation.loop_mode = Animation.LOOP_LINEAR
        var arm_l := [0.06, -0.06, 0.06]
        var arm_r := [-0.06, 0.06, -0.06]
        var leg_l := [0.0, 0.0, 0.0]
        var leg_r := [0.0, 0.0, 0.0]
        var tilt := [0.0, 0.0, 0.0]
        var lift := [0.0, 0.035, 0.0]
        match title:
            "Run":
                arm_l = [-0.75, 0.75, -0.75]
                arm_r = [0.75, -0.75, 0.75]
                leg_l = [0.6, -0.6, 0.6]
                leg_r = [-0.6, 0.6, -0.6]
                tilt = [-0.08, -0.08, -0.08]
                lift = [0.0, 0.07, 0.0]
            "Jump":
                arm_l = [0.6, 0.7, 0.6]
                arm_r = [-0.6, -0.7, -0.6]
                leg_l = [0.2, 0.3, 0.2]
                leg_r = [-0.3, -0.4, -0.3]
            "Fall":
                arm_l = [0.95, 1.1, 0.95]
                arm_r = [-0.95, -1.1, -0.95]
                leg_l = [0.1, 0.15, 0.1]
                leg_r = [-0.1, -0.15, -0.1]
            "Attack":
                arm_r = [-0.2, 1.7, -0.2]
                tilt = [0.05, -0.2, 0.0]
            "Block":
                arm_l = [0.2, 0.25, 0.2]
                arm_r = [1.3, 1.4, 1.3]
                tilt = [0.12, 0.12, 0.12]
            "Parry":
                arm_r = [0.5, 2.3, 1.2]
                arm_l = [-0.2, -0.4, -0.2]
            "Hit":
                tilt = [0.0, 0.38, 0.0]
                arm_r = [-0.3, -0.7, -0.1]
            "KO":
                tilt = [0.0, -1.45, -1.45]
                lift = [0.0, -0.1, -0.1]
        _rotation_track(animation, "Rig/ArmL:rotation", arm_l)
        _rotation_track(animation, "Rig/ArmR:rotation", arm_r)
        _rotation_track(animation, "Rig/LegL:rotation", leg_l)
        _rotation_track(animation, "Rig/LegR:rotation", leg_r)
        _rotation_track(animation, "Rig:rotation", tilt)
        var lift_track := animation.add_track(Animation.TYPE_VALUE)
        animation.track_set_path(lift_track, NodePath("Rig:position"))
        for index in range(3):
            animation.track_insert_key(lift_track, animation.length * index / 2.0, Vector3(0, lift[index], 0))
        library.add_animation(title, animation)
    animation_player.add_animation_library("", library)

func _rotation_track(animation: Animation, path: String, values: Array) -> void:
    var track := animation.add_track(Animation.TYPE_VALUE)
    animation.track_set_path(track, NodePath(path))
    for index in range(3):
        animation.track_insert_key(track, animation.length * index / 2.0, Vector3(0, 0, values[index]))

func play_state(next_state: String) -> void:
    if next_state == state or not ANIMATIONS.has(next_state):
        return
    state = next_state
    animation_player.play(next_state, 0.08)
    animation_player.advance(0.0)
    _capture_base()

func _process(delta: float) -> void:
    effect_clock += delta
    ice_effect.rotation.z = effect_clock * (3.0 if state == "Attack" else 0.45)
    ice_effect.scale = Vector3.ONE * (1.3 if state == "Parry" or state == "Attack" else 0.72)
    animation_player.advance(delta)
    _capture_base()
    _apply_layer()

# --- Couche procédurale (#12) -----------------------------------------------------------

## Appelé par la façade à chaque tick (y compris pendant le hitstop) : calcule la pose
## d'action à partir de l'état du combat, fait décroître les impulsions et l'applique.
func sync_fighter(fighter: Node) -> void:
    _fighter = fighter
    var combat: Node = fighter.get("combat")
    if combat == null:
        return
    var frozen: bool = combat.hitstop_ticks > 0
    _compute_action_pose(combat, fighter)
    if not frozen:
        _squash *= 0.72
        if absf(_squash) < 0.01:
            _squash = 0.0
        _flinch *= 0.8
        if _flinch < 0.02:
            _flinch = 0.0
        _tremble = 0.0
    else:
        _tremble_tick += 1
    if _flash_ticks > 0:
        _flash_ticks -= 1
        _apply_flash(float(_flash_ticks) / _flash_total)
    _apply_layer()

func _compute_action_pose(combat: Node, fighter: Node) -> void:
    _arm_override.clear()
    _tilt_override = NAN
    _rig_offset = Vector3.ZERO
    pose_phase = ""
    pose_attack = &""
    var data: Resource = null
    var tick := 0
    var landing := false
    if combat.defeated_state:
        _rig_offset.y = -0.12
        return
    if combat.current_attack != null:
        data = combat.current_attack
        tick = combat.attack_tick
    elif combat.landing_lag_ticks > 0:
        landing = true
    elif combat.specials.active != null:
        data = combat.specials.active
        tick = combat.specials.elapsed
    if landing:
        pose_phase = "landing"
        _squash = maxf(_squash, 0.35)
        _rig_offset.y = -0.1
        return
    if data == null:
        if state == "Block" or state == "Parry":
            # Garde : buste abaissé et légèrement reculé.
            _rig_offset = Vector3(-0.05, -0.08, 0.0)
        return
    var key: StringName = &"special" if data.get("kind") != null else data.id
    var pose: Dictionary = ATTACK_POSES.get(key, ATTACK_POSES[&"x1"])
    pose_attack = data.id
    var weight := 0.0
    var amount := 0.0  # -1 = anticipation complète, 1 = frappe
    if tick < data.startup:
        pose_phase = "windup"
        weight = ease(float(tick + 1) / maxf(data.startup, 1.0), 0.5)
        amount = -weight
    elif tick < data.startup + data.active:
        pose_phase = "strike"
        amount = 1.0
    else:
        pose_phase = "recover"
        var back := float(tick - data.startup - data.active + 1) / maxf(data.recovery, 1.0)
        amount = 1.0 - ease(clampf(back, 0.0, 1.0), 0.6)
    var arm_angle: float = pose.windup * -amount if amount < 0.0 else pose.strike * amount
    var lean: float = pose.lean_windup * -amount if amount < 0.0 else pose.lean_strike * amount
    if pose.arm == "both" or pose.arm == "R":
        _arm_override["R"] = arm_angle
    if pose.arm == "both" or pose.arm == "L":
        _arm_override["L"] = arm_angle
    _tilt_override = lean
    if amount > 0.0:
        _rig_offset.x = pose.lunge * amount
        _rig_offset.y = -pose.crouch * amount
    else:
        _rig_offset.x = -0.05 * -amount
    # Étirement à la frappe, tassement à l'anticipation (léger).
    if pose_phase == "strike" and tick == data.startup:
        _squash = minf(_squash, -0.25 if pose.arm == "both" else -0.15)

## Angle (rad) imposé au bras `side` ("R" ou "L") par la pose d'action, NAN sinon.
func arm_override(side: String) -> float:
    return _arm_override.get(side, NAN)

## Coup encaissé : recul (dans le sens du coup) et tremblement pendant le hitstop.
func react_to_hit(direction: float, strength: float, tremble: float) -> void:
    _flinch = maxf(_flinch, strength)
    # Le modèle est retourné par scale.x = facing : le recul est exprimé en local.
    _flinch_dir = signf(direction) * signf(scale.x if scale.x != 0.0 else 1.0)
    _tremble = tremble
    _tremble_tick = 0

## Flash d'émission (parade parfaite) pendant `ticks` ticks.
func flash(color: Color, ticks: int) -> void:
    if _materials.is_empty():
        for part in find_children("*", "MeshInstance3D", true, false):
            var surface := (part as MeshInstance3D).material_override as StandardMaterial3D
            if surface != null and not _materials.any(func(entry): return entry[0] == surface):
                _materials.append([surface, surface.emission])
    _flash_color = color
    _flash_ticks = ticks
    _flash_total = maxi(ticks, 1)
    _apply_flash(1.0)

func is_flashing() -> bool:
    return _flash_ticks > 0

func on_takeoff() -> void:
    _squash = -0.35

func on_landing(strength: float) -> void:
    _squash = 0.2 + 0.3 * clampf(strength, 0.0, 1.0)

func _apply_flash(amount: float) -> void:
    for entry in _materials:
        entry[0].emission = entry[1].lerp(_flash_color, amount)

func _capture_base() -> void:
    if _rig == null:
        return
    _base_rig_position = _rig.position
    _base_tilt = _rig.rotation.z

func _apply_layer() -> void:
    if _rig == null:
        return
    for side in _arm_override:
        _arms[side].rotation.z = _arm_override[side]
    var tilt := _base_tilt if is_nan(_tilt_override) else _tilt_override
    tilt += 0.3 * _flinch
    _rig.rotation.z = tilt
    _rig.position = _base_rig_position + _rig_offset + Vector3(0.18 * _flinch * _flinch_dir, 0.0, 0.0)
    # squash > 0 : tassé (atterrissage) ; < 0 : étiré (saut, frappe).
    _rig.scale = Vector3(1.0 + 0.5 * _squash, 1.0 - 0.6 * _squash, 1.0 + 0.5 * _squash)
    position.x = _tremble * (1.0 if _tremble_tick % 2 == 0 else -1.0) if _tremble > 0.0 else 0.0
