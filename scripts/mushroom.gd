extends Node3D

## Original spring mushroom. Each entry bounces once, with a bounded cooldown.
##
## S3 (#13) : rebond déterministe et lisible.
## - Hauteur fixe : au rebond, les pieds sont replacés sur le dessus du chapeau et la
##   vitesse est corrigée de la gravité que le Motor applique (ou non) dans le même tick
##   selon qu'il est encore au sol. Le sommet ne dépend plus de la hauteur de chute
##   (avant : 3,75 m ou 3,96 m selon l'arrivée). Voir `predicted_apex()`.
## - Aucun aléa : ni tirage, ni bruit ; même code pour les deux combattants.
## - Retour visuel : léger écrasement du chapeau (`squash_ticks`), petit son (son « jump »
##   de `scripts/audio/sfx_bank.gd`, joué plus aigu ; aucun son lu en headless).
## Timers en ticks entiers (60 Hz), comme les timers de gameplay S2.

const SfxBank = preload("res://scripts/audio/sfx_bank.gd")
const TICK_RATE := 60
## Dessus du chapeau (surface de rebond) au-dessus de l'origine du champignon.
const CAP_TOP := 0.69
const SFX_BUS := &"SFX"

## Vitesse verticale de départ (m/s), identique pour tous les combattants.
@export var bounce_speed := 14.5
## Délai avant qu'un même combattant puisse rebondir à nouveau (ticks, 48 = 0,8 s).
@export var cooldown_ticks := 48
## Écrasement visuel du chapeau : durée (ticks) et amplitude (part de la hauteur).
@export var squash_ticks := 12
@export_range(0.0, 0.6) var squash_amount := 0.32
## Son du rebond : identifiant de SfxBank, hauteur et volume (dB).
@export var bounce_sfx: StringName = &"jump"
@export var bounce_pitch := 1.45
@export var bounce_volume_db := -6.0

var bounce_count := 0
var occupants := {}
var last_bounce := {}
## Ticks écoulés (horloge du cooldown).
var elapsed := 0
var trigger: Area3D
var cap: MeshInstance3D
var squash_left := 0
var sfx_player: AudioStreamPlayer
## Dernier son demandé (lisible en headless, où rien n'est joué).
var last_sfx: StringName = &""
var _headless := DisplayServer.get_name() == "headless"

func _ready() -> void:
    var stem_material := StandardMaterial3D.new()
    stem_material.albedo_color = Color(0.66, 0.8, 0.65)
    var cap_material := StandardMaterial3D.new()
    cap_material.albedo_color = Color(0.7, 0.14, 0.62)
    cap_material.emission_enabled = true
    cap_material.emission = Color(0.2, 0.03, 0.17)
    var stem := CylinderMesh.new()
    stem.top_radius = 0.19
    stem.bottom_radius = 0.25
    stem.height = 0.45
    stem.radial_segments = 8
    stem.material = stem_material
    var stalk := MeshInstance3D.new()
    stalk.mesh = stem
    stalk.position.y = 0.225
    add_child(stalk)
    var cap_mesh := SphereMesh.new()
    cap_mesh.radius = 0.7
    cap_mesh.height = 0.5
    cap_mesh.radial_segments = 10
    cap_mesh.rings = 4
    cap_mesh.material = cap_material
    cap = MeshInstance3D.new()
    cap.name = "Cap"
    cap.mesh = cap_mesh
    cap.position.y = 0.48
    add_child(cap)
    var solid := StaticBody3D.new()
    solid.name = "SpringSurface"
    solid.collision_layer = 1
    solid.collision_mask = 2
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(1.2, 0.18, 1.0)
    shape.shape = box
    shape.position.y = 0.6
    solid.add_child(shape)
    add_child(solid)
    trigger = Area3D.new()
    trigger.name = "BounceTrigger"
    trigger.collision_layer = 0
    trigger.collision_mask = 2
    var detection := CollisionShape3D.new()
    var detection_box := BoxShape3D.new()
    detection_box.size = Vector3(1.1, 0.2, 0.9)
    detection.shape = detection_box
    detection.position.y = 0.76
    trigger.add_child(detection)
    add_child(trigger)
    trigger.body_exited.connect(_body_exited)
    sfx_player = AudioStreamPlayer.new()
    sfx_player.name = "BounceSfx"
    sfx_player.bus = SFX_BUS if AudioServer.get_bus_index(SFX_BUS) >= 0 else &"Master"
    add_child(sfx_player)

func _body_exited(body: Node3D) -> void:
    occupants.erase(body.get_instance_id())

## World height of the bounce surface (feet of a fighter standing on the cap).
func cap_top() -> float:
    return global_position.y + CAP_TOP

func try_bounce(body: CharacterBody3D) -> bool:
    var id := body.get_instance_id()
    if occupants.has(id) or elapsed - int(last_bounce.get(id, -100000)) < cooldown_ticks:
        return false
    # Area overlap notifications can arrive one physics tick after solid contact.
    # Accept the actual cap landing as well as a still-descending body.
    if body.velocity.y > 0.1:
        return false
    var on_cap := body.is_on_floor() and absf(body.global_position.y - cap_top()) < 0.1
    if (body.velocity.y >= -0.1 and not on_cap) or body.global_position.y < global_position.y + 0.5:
        return false
    if body.get("defeated_state") == true or body.get("match_active") == false:
        return false
    # Fixed height: same start point and same effective speed whatever the arrival.
    # The Motor of `body` ticks after this node (Forest comes before the fighters) and
    # applies one tick of gravity only when it no longer reads the floor: compensate it.
    body.global_position.y = cap_top()
    body.velocity.y = bounce_speed if body.is_on_floor() else bounce_speed + _gravity(body) / TICK_RATE
    # S1 #5: a spring bounce gives the air jump back (COMBAT_SPEC §3.3).
    if body.has_method("_movement_restore_air_jumps"):
        body._movement_restore_air_jumps()
    occupants[id] = true
    last_bounce[id] = elapsed
    bounce_count += 1
    _feedback()
    return true

## Apex (feet, world y) of a bounce for a body of gravity `gravity`, computed tick by
## tick like the Motor (first tick without gravity, then v -= g/60, y += v/60).
func predicted_apex(gravity: float) -> float:
    var y := cap_top()
    var speed := bounce_speed
    var apex := y
    var first := true
    while speed > 0.0:
        if not first:
            speed -= gravity / TICK_RATE
        first = false
        y += speed / TICK_RATE
        apex = maxf(apex, y)
    return apex

static func _gravity(body: Node) -> float:
    var stats = body.get("stats")
    return float(stats.gravity) if stats != null and "gravity" in stats else 26.0

func _feedback() -> void:
    squash_left = squash_ticks
    last_sfx = bounce_sfx
    var wav := SfxBank.stream(bounce_sfx)
    if wav == null or sfx_player == null:
        return
    sfx_player.stream = wav
    sfx_player.pitch_scale = bounce_pitch
    sfx_player.volume_db = bounce_volume_db
    # Headless (tests, CI): no audio output, nothing left playing at shutdown.
    if not _headless:
        sfx_player.play()

## Cap scale for the squash animation: flattened then back to rest (1, 1, 1).
func squash_scale() -> Vector3:
    if squash_left <= 0 or squash_ticks <= 0:
        return Vector3.ONE
    var k := squash_amount * float(squash_left) / squash_ticks
    return Vector3(1.0 + k * 0.6, 1.0 - k, 1.0 + k * 0.6)

func _physics_process(_delta: float) -> void:
    elapsed += 1
    for body in trigger.get_overlapping_bodies():
        if body is CharacterBody3D:
            try_bounce(body)
    if is_instance_valid(cap):
        cap.scale = squash_scale()
    if squash_left > 0:
        squash_left -= 1
    # Entries expire so repeated scene changes cannot grow the dictionary.
    for id in last_bounce.keys():
        if elapsed - int(last_bounce[id]) > 10 * TICK_RATE:
            last_bounce.erase(id)
