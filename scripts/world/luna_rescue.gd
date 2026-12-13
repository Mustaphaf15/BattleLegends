extends Node3D
## Sauvetage de Luna (S3, #13) : mécanique d'arène, générique et équitable.
##
## Quand un combattant tombe dans le vide sous `fall_threshold_y`, une silhouette
## lumineuse (halo lunaire, voile et phalènes de lumière) le remonte vers la plateforme
## principale, au plus `rescues_per_fighter` fois par match et par combattant.
## - `rescues_per_fighter = 0` désactive la mécanique (mode compétition) : le comportement
##   d'avant #13 reste inchangé (réapparition au point de départ sous y = −8, sans dégâts,
##   par le Motor).
## - Même règle, même trajectoire (en miroir) et même durée pour les deux combattants :
##   aucun tirage, aucune dépendance aux statistiques du combattant.
## - Aucun dégât. Le combattant est intouchable et sans commande pendant le portage puis
##   la courte descente : `match_active` est mis à faux (le pipeline des coups renvoie alors
##   IGNORED, COMBAT_CONTRACT §3) et rendu à l'atterrissage.
## - Remontée par **repositionnement** le long d'un chemin fixe (voir `_build_path`), puis
##   `motor.launch(Vector2.ZERO)` au lâcher (efface un éventuel verrou de dash).
## - Luna n'est jamais un combattant : pas de corps physique, pas de santé, pas de liseré,
##   rendu non éclairé et translucide sur la couche du décor ; elle n'est jamais enfant
##   d'un combattant.
## Ne modifie aucun script de `scripts/fighter*` : n'utilise que l'API publique
## (`match_active`, `defeated_state`, `motor.launch`, `combat.apply_stun`).
## Toutes les valeurs sont des PROPOSITIONS réglables (@export).

const OneWayPlatform = preload("res://scripts/one_way_platform.gd")
const SfxBank = preload("res://scripts/audio/sfx_bank.gd")

## Un sauvetage commence (le combattant vient d'être saisi sous le seuil).
signal rescue_started(fighter)
## Le combattant a retrouvé le sol (ou la descente a expiré) : il est de nouveau actif.
signal rescue_finished(fighter)

enum Phase { IDLE, CARRY, DESCENT }

## Sauvetages par combattant et par match. 0 = désactivé (compétition).
@export_range(0, 9) var rescues_per_fighter := 1
## Hauteur des pieds (y monde) sous laquelle le sauvetage se déclenche. −2,2 : même avec
## son saut aérien (+1,74 m), le combattant ne peut plus atteindre le chapeau d'un
## champignon (−0,21) ni le sol (0,5) : Luna ne vole jamais un rattrapage possible. Bien
## au-dessus du filet de sécurité du Motor (y = −8), tête encore au-dessus des commandes
## tactiles (tools/test_world_visibility.gd).
@export var fall_threshold_y := -2.2
## Durée fixe du portage (ticks à 60 Hz), quelle que soit la distance.
@export var carry_ticks := 72
## Descente libre après le lâcher : au-delà, le combattant est rendu actif quand même.
@export var max_descent_ticks := 90
## Colonne de remontée, à cette distance du bord de la plateforme principale (m).
@export var column_margin := 1.8
## Point de lâcher : à cette distance à l'intérieur du bord (m)...
@export var release_inset := 1.2
## ... et à cette hauteur au-dessus de la plateforme principale (m).
@export var release_height := 1.4
@export var main_platform_path := NodePath("../MainPlatform")
@export var fighter_paths: Array[NodePath] = [^"../Frost", ^"../Bot"]
## Silhouette lumineuse (désactivable pour les tests de performance).
@export var show_visual := true
## Son de l'apparition : identifiant de SfxBank (tintement), hauteur et volume (dB).
@export var appear_sfx: StringName = &"parry"
@export var appear_pitch := 0.7
@export var appear_volume_db := -10.0

## Couleurs (PROPOSITION, palette « Aube d'Elyndor » : clarté lunaire froide, phalènes or pâle).
const HALO_COLOR := Color(0.86, 0.92, 1.0, 0.55)
const VEIL_COLOR := Color(0.95, 0.94, 1.0, 0.8)
const TETHER_COLOR := Color(0.8, 0.9, 1.0, 0.35)
const MOTH_COLOR := Color(1.0, 0.95, 0.78, 0.95)
const MOTH_COUNT := 6
const DECOR_LAYER := 2
const FADE_TICKS := 18

var fighters: Array = []
var last_sfx: StringName = &""
var _states := {}
var _match_over := false
var _headless := DisplayServer.get_name() == "headless"
var _sfx: AudioStreamPlayer

class RescueState:
    var used := 0
    var phase := 0
    var tick := 0
    var path := PackedVector3Array()
    var lengths := PackedFloat32Array()
    var visual: Node3D
    var fade := 0
    var anchor := Vector3.ZERO

func _ready() -> void:
    if fighters.is_empty():
        var found: Array = []
        for path in fighter_paths:
            var node := get_node_or_null(path)
            if node != null:
                found.append(node)
        setup(found)
    _sfx = AudioStreamPlayer.new()
    _sfx.name = "LunaSfx"
    _sfx.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"
    add_child(_sfx)

## Fighters watched by Luna (the arena calls it; also done from fighter_paths at _ready).
func setup(list: Array) -> void:
    fighters = list.duplicate()
    for fighter in fighters:
        if not _states.has(fighter):
            _states[fighter] = RescueState.new()

func rescues_used(fighter) -> int:
    return _states[fighter].used if _states.has(fighter) else 0

func rescues_left(fighter) -> int:
    return maxi(rescues_per_fighter - rescues_used(fighter), 0)

func is_rescuing(fighter) -> bool:
    return _states.has(fighter) and _states[fighter].phase != Phase.IDLE

func visual_of(fighter) -> Node3D:
    return _states[fighter].visual if _states.has(fighter) else null

## Match over (KO): ongoing rescues stop; the arena owns match_active from now on.
func cancel_all() -> void:
    _match_over = true
    for fighter in _states:
        var state: RescueState = _states[fighter]
        if state.phase != Phase.IDLE:
            state.phase = Phase.IDLE
            state.fade = FADE_TICKS

## New match: counters back to zero, visuals hidden. Call before fighter.reset_fighter().
func reset_match() -> void:
    _match_over = false
    for fighter in _states:
        var state: RescueState = _states[fighter]
        state.used = 0
        state.phase = Phase.IDLE
        state.tick = 0
        state.fade = 0
        if state.visual != null:
            state.visual.visible = false

func _physics_process(_delta: float) -> void:
    for fighter in fighters:
        if not is_instance_valid(fighter):
            continue
        var state: RescueState = _states[fighter]
        match state.phase:
            Phase.IDLE:
                if _should_rescue(fighter, state):
                    _start(fighter, state)
            Phase.CARRY:
                _carry(fighter, state)
            Phase.DESCENT:
                state.tick += 1
                if fighter.is_on_floor() or state.tick >= max_descent_ticks:
                    _finish(fighter, state)
        _update_visual(fighter, state)

func _should_rescue(fighter, state: RescueState) -> bool:
    return not _match_over and state.used < rescues_per_fighter \
            and fighter.global_position.y < fall_threshold_y \
            and fighter.match_active and not fighter.defeated_state

func _start(fighter, state: RescueState) -> void:
    state.used += 1
    state.phase = Phase.CARRY
    state.tick = 0
    state.fade = 0
    _build_path(fighter.global_position, state)
    # Intangible and without control while carried (hits resolve as IGNORED).
    fighter.match_active = false
    # A 1-tick stun cancels an attack in progress (frozen combat API); no damage.
    fighter.combat.apply_stun(1, "Fall")
    fighter.velocity = Vector3.ZERO
    _play_sfx()
    rescue_started.emit(fighter)

## Fixed path, mirrored by side: to a column outside the main platform edge, straight
## up to above the floor, then inward to the release point. Its duration never depends
## on its length (`carry_ticks`).
func _build_path(from: Vector3, state: RescueState) -> void:
    var center_x := 0.0
    var half := 9.0
    var top := 0.5
    var platform := get_node_or_null(main_platform_path) as Node3D
    if platform != null:
        center_x = OneWayPlatform.box_center_x(platform)
        half = OneWayPlatform.box_half_width(platform)
        top = OneWayPlatform.box_top(platform)
    var side := 1.0 if from.x >= center_x else -1.0
    var column_x := center_x + side * (half + column_margin)
    var high := top + release_height
    var release_x := center_x + side * (half - release_inset)
    state.path = PackedVector3Array([Vector3(from.x, from.y, 0.0), Vector3(column_x, from.y, 0.0), Vector3(column_x, high, 0.0), Vector3(release_x, high, 0.0)])
    state.lengths = PackedFloat32Array([0.0])
    for index in range(1, state.path.size()):
        state.lengths.append(state.lengths[index - 1] + state.path[index].distance_to(state.path[index - 1]))

## Point at `progress` (0..1) along the path, by arc length.
static func path_point(path: PackedVector3Array, lengths: PackedFloat32Array, progress: float) -> Vector3:
    var total := lengths[lengths.size() - 1]
    if total <= 0.0:
        return path[path.size() - 1]
    var distance := clampf(progress, 0.0, 1.0) * total
    for index in range(1, path.size()):
        if distance <= lengths[index] or index == path.size() - 1:
            var span := maxf(lengths[index] - lengths[index - 1], 0.0001)
            return path[index - 1].lerp(path[index], clampf((distance - lengths[index - 1]) / span, 0.0, 1.0))
    return path[path.size() - 1]

func release_point(fighter) -> Vector3:
    var state: RescueState = _states[fighter]
    return state.path[state.path.size() - 1] if state.path.size() > 0 else Vector3.ZERO

func _carry(fighter, state: RescueState) -> void:
    state.tick += 1
    var progress := smoothstep(0.0, 1.0, float(state.tick) / maxi(carry_ticks, 1))
    # The fighter ticked before this node (scene order): its Motor ran with an empty
    # Frame; the carried position wins.
    fighter.global_position = path_point(state.path, state.lengths, progress)
    fighter.velocity = Vector3.ZERO
    if state.tick >= carry_ticks:
        state.phase = Phase.DESCENT
        state.tick = 0
        state.anchor = fighter.global_position
        fighter.motor.launch(Vector2.ZERO, 0)

func _finish(fighter, state: RescueState) -> void:
    state.phase = Phase.IDLE
    state.tick = 0
    state.fade = FADE_TICKS
    if not _match_over and not fighter.defeated_state:
        fighter.match_active = true
    rescue_finished.emit(fighter)

func _play_sfx() -> void:
    last_sfx = appear_sfx
    var wav := SfxBank.stream(appear_sfx)
    if wav == null or _sfx == null:
        return
    _sfx.stream = wav
    _sfx.pitch_scale = appear_pitch
    _sfx.volume_db = appear_volume_db
    if not _headless:
        _sfx.play()

# --- Silhouette lumineuse ------------------------------------------------------------

func _update_visual(fighter, state: RescueState) -> void:
    if not show_visual:
        return
    var active: bool = state.phase != Phase.IDLE
    if not active and state.fade <= 0:
        if state.visual != null:
            state.visual.visible = false
        return
    if state.visual == null:
        state.visual = _make_visual()
        add_child(state.visual)
    var visual := state.visual
    visual.visible = true
    var strength := 1.0
    var clock := state.tick
    if state.phase == Phase.CARRY:
        strength = clampf(state.tick / 10.0, 0.25, 1.0)
        state.anchor = fighter.global_position
    elif state.phase == Phase.IDLE:
        state.fade -= 1
        strength = clampf(state.fade / float(FADE_TICKS), 0.0, 1.0)
        clock = FADE_TICKS - state.fade
    # Luna hovers above the fighter she carries, slightly behind the play plane.
    visual.global_position = state.anchor + Vector3(0.0, 2.9 + 0.12 * sin(clock * 0.1), -0.4)
    visual.scale = Vector3.ONE * (0.4 + 0.6 * strength)
    var tether := visual.get_node("Tether") as Node3D
    tether.visible = state.phase == Phase.CARRY
    for index in MOTH_COUNT:
        var moth := visual.get_node("Moth%d" % index) as Node3D
        var angle := TAU * index / MOTH_COUNT + clock * 0.07 * (1.0 if index % 2 == 0 else -1.0)
        var radius := 1.0 + 0.25 * sin(clock * 0.05 + index)
        moth.position = Vector3(cos(angle) * radius, sin(angle) * radius * 0.7 - 0.2, 0.15)
        moth.scale = Vector3(1.0, 0.45 + 0.55 * absf(sin(clock * 0.45 + index * 1.3)), 1.0)

static func _glow_material(color: Color, billboard := true) -> StandardMaterial3D:
    var gradient := Gradient.new()
    gradient.set_color(0, Color(1, 1, 1, 1))
    gradient.set_color(1, Color(1, 1, 1, 0))
    gradient.add_point(0.35, Color(1, 1, 1, 0.55))
    var texture := GradientTexture2D.new()
    texture.gradient = gradient
    texture.fill = GradientTexture2D.FILL_RADIAL
    texture.fill_from = Vector2(0.5, 0.5)
    texture.fill_to = Vector2(0.5, 0.0)
    texture.width = 64
    texture.height = 64
    var material := StandardMaterial3D.new()
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
    material.cull_mode = BaseMaterial3D.CULL_DISABLED
    material.albedo_color = color
    material.albedo_texture = texture
    if billboard:
        material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
    return material

static func _quad(title: String, size: Vector2, material: Material, at := Vector3.ZERO) -> MeshInstance3D:
    var mesh := QuadMesh.new()
    mesh.size = size
    var node := MeshInstance3D.new()
    node.name = title
    node.mesh = mesh
    node.material_override = material
    node.position = at
    node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    node.layers = 1 << (DECOR_LAYER - 1)
    return node

## Halo + veil (a soft, faceless column of light) + thread of light + moths. No limbs,
## no armour, no outline: it cannot be read as a fighter.
func _make_visual() -> Node3D:
    var root := Node3D.new()
    root.name = "LunaSilhouette"
    root.add_child(_quad("Halo", Vector2(2.6, 2.6), _glow_material(HALO_COLOR)))
    root.add_child(_quad("Veil", Vector2(0.9, 2.0), _glow_material(VEIL_COLOR), Vector3(0.0, -0.1, 0.05)))
    root.add_child(_quad("Tether", Vector2(0.14, 2.4), _glow_material(TETHER_COLOR, false), Vector3(0.0, -1.6, 0.1)))
    var moth_material := _glow_material(MOTH_COLOR)
    for index in MOTH_COUNT:
        root.add_child(_quad("Moth%d" % index, Vector2(0.26, 0.18), moth_material))
    return root
