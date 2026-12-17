extends Node3D
class_name CombatVfx
## Effets visuels et sonores de combat d'un combattant (#12). Nœud enfant « CombatVfx »
## de la façade (scripts/fighter_3d.gd), créé dans son _ready. Il ÉCOUTE le combat sans
## jamais le modifier :
## - `combat.hit_resolved` (émis par le DÉFENSEUR, contrat §3) : étincelle d'impact
##   orientée et proportionnelle aux dégâts, couleur de l'élément de l'ATTAQUANT (glace
##   cyan pour Frost, braise orange pour Cinder) pour lire « qui touche qui » ; bouclier
##   de garde qui s'illumine (BLOCKED) ; anneau et éclat de parade (PARRIED) ; sons
##   coup léger / lourd / garde / parade ; réaction du modèle (recul, tremblement pendant
##   le hitstop, flash de parade) ; petit tremblement de caméra sur X3 et sur la parade.
## - `combat.special_started` : éclats de glace (Frost), braises (Cinder), rafale de vent
##   horizontale (Zephyr) ou poussière et cailloux qui retombent (Terra, #16).
## - `specials.projectile_spawned` (#16) : habillage des projectiles de vent (anneau de
##   rafale) et de terre (pilier, onde au sol) ; le maillage simple du projectile est caché,
##   un seul maillage le remplace (aucun appel de dessin en plus).
## - `combat.defeated` : son de KO et poussière.
## - par tick : saut et atterrissage (son, poussière, squash/stretch du modèle).
##
## Budget mobile (GL Compatibility) :
## - 2 CPUParticles3D par combattant, au plus MAX_ACTIVE_EMITTERS (3) en émission en même
##   temps pour TOUTE la scène (registre statique : l'émetteur le plus ancien est coupé) ;
##   2 en mode « effets réduits », avec moitié moins de particules ;
## - 3 maillages animés (étincelle, bouclier, anneau), cachés au repos (0 appel de dessin) ;
## - aucun material_overlay (réservé au liseré de l'arène) : nœuds dédiés uniquement.
##
## Réglage « effets réduits » : CombatVfx.set_reduced_effects(bool) (statique, vaut pour
## tous les combattants, appelable aussi sur une instance). Coupe le tremblement de caméra
## et réduit les particules.

const CombatTypes = preload("res://scripts/combat/combat_types.gd")
const SfxBank = preload("res://scripts/audio/sfx_bank.gd")
const CameraShake = preload("res://scripts/vfx/camera_shake.gd")

const EMITTERS_PER_FIGHTER := 2
const MAX_ACTIVE_EMITTERS := 3
const REDUCED_ACTIVE_EMITTERS := 2
const SFX_BUS := &"SFX"
const HISTORY_SIZE := 48
## Couleurs d'élément (PROPOSITION) : cohérentes avec les modèles et les projectiles.
const ELEMENT_COLORS := {
    &"ice": Color(0.62, 0.94, 1.0),
    &"ember": Color(1.0, 0.56, 0.18),
    # #16 : vent d'Aeralis (menthe pâle) et terre de Thaloria (ocre).
    &"wind": Color(0.75, 0.95, 0.88),
    &"earth": Color(0.78, 0.63, 0.38),
}
const BLOCK_COLOR := Color(0.78, 0.86, 0.95)
const PARRY_COLOR := Color(0.92, 1.0, 1.0)
const DUST_COLOR := Color(0.72, 0.66, 0.55)

## Mode « effets réduits » (option d'accessibilité, branchée par l'UI).
static var reduced_effects := false
## Émetteurs en cours d'émission, tous combattants confondus (budget global).
static var _live: Array = []
## Composants dans l'arbre : le dernier qui sort vide le cache de sons.
static var _instances := 0
static var _headless := DisplayServer.get_name() == "headless"

## Tremblement de caméra sur X3 / finisher et sur la parade (désactivable).
@export var effects_shake := true
## Amplitudes (m, bornées par CameraShake.MAX_AMPLITUDE) et durée (ticks) du tremblement.
@export var heavy_shake := 0.07
@export var parry_shake := 0.09
@export var shake_ticks := 10
## Amplitude (m) du tremblement du défenseur pendant le hitstop.
@export var hitstop_tremble := 0.05
## Seuil de dégâts d'un coup « lourd » (son, taille) en plus de X3, finisher et spéciaux.
@export var heavy_damage := 9
## Volume des sons de ce combattant (dB), avant le bus « SFX ».
@export var sfx_volume_db := -6.0

var fighter: CharacterBody3D
var spark: MeshInstance3D
var shield: MeshInstance3D
var ring: MeshInstance3D
var emitters: Array[CPUParticles3D] = []
var players: Array[AudioStreamPlayer] = []
## Journal des derniers effets déclenchés (« sfx:hit_light », « vfx:spark »…), pour les tests.
var history: Array[String] = []
## Dernier tremblement de caméra demandé (amplitude appliquée), pour les tests.
var last_shake := 0.0
## Échelle de la dernière étincelle (proportionnelle aux dégâts).
var last_spark_scale := 0.0

var _spark_material: StandardMaterial3D
var _shield_material: StandardMaterial3D
var _ring_material: StandardMaterial3D
var _spark_ticks := 0
var _ring_ticks := 0
var _shield_flash := 0
var _was_on_floor := true
var _air_ticks := 0
var _min_vy := 0.0
var _last_vy := 0.0
var _hits := 0
var _player_index := 0

## Active ou coupe le mode « effets réduits » pour tous les combattants.
static func set_reduced_effects(enabled: bool) -> void:
    reduced_effects = enabled
    if enabled:
        while _live.size() > REDUCED_ACTIVE_EMITTERS:
            _release(_live[0])

static func is_reduced_effects() -> bool:
    return reduced_effects

static func max_active_emitters() -> int:
    return REDUCED_ACTIVE_EMITTERS if reduced_effects else MAX_ACTIVE_EMITTERS

## Émetteurs en émission dans toute la scène (après purge des émetteurs terminés).
static func active_emitter_count() -> int:
    _prune()
    return _live.size()

func _enter_tree() -> void:
    _instances += 1

func _exit_tree() -> void:
    _instances -= 1
    for player in players:
        player.stop()
        player.stream = null
    for emitter in emitters:
        _live.erase(emitter)
    if _instances <= 0:
        SfxBank.clear_cache()

func _ready() -> void:
    fighter = get_parent() as CharacterBody3D
    _build_meshes()
    for index in EMITTERS_PER_FIGHTER:
        emitters.append(_build_emitter(index))
    _ensure_bus()
    for index in 3:
        var player := AudioStreamPlayer.new()
        player.name = "Sfx%d" % index
        player.bus = SFX_BUS
        player.volume_db = sfx_volume_db
        add_child(player)
        players.append(player)
    if fighter != null and fighter.get("combat") != null:
        var combat: Node = fighter.combat
        combat.hit_resolved.connect(_on_hit_resolved)
        combat.special_started.connect(_on_special_started)
        combat.defeated.connect(_on_defeated)
        var specials: Node = combat.get("specials")
        if specials != null and specials.has_signal(&"projectile_spawned"):
            specials.projectile_spawned.connect(_on_projectile_spawned)

# --- Construction ---------------------------------------------------------------------

func _unshaded(color: Color, transparent := false) -> StandardMaterial3D:
    var result := StandardMaterial3D.new()
    result.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    result.albedo_color = color
    result.cull_mode = BaseMaterial3D.CULL_DISABLED
    if transparent:
        result.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    return result

func _build_meshes() -> void:
    # Étincelle : étoile plate à 4 branches, la branche principale suit le coup (+x).
    _spark_material = _unshaded(Color.WHITE)
    spark = _mesh_node("ImpactSpark", _star_mesh(), _spark_material)
    spark.top_level = true
    # Bouclier de garde : hexagone translucide devant le combattant.
    var hexagon := CylinderMesh.new()
    hexagon.top_radius = 0.8
    hexagon.bottom_radius = 0.8
    hexagon.height = 0.03
    hexagon.radial_segments = 6
    hexagon.rings = 1
    _shield_material = _unshaded(Color(0.6, 0.9, 1.0, 0.25), true)
    shield = _mesh_node("GuardShield", hexagon, _shield_material)
    shield.rotation = Vector3(PI / 2.0, 0.0, PI / 6.0)
    # Parade : anneau qui s'élargit.
    var torus := TorusMesh.new()
    torus.inner_radius = 0.55
    torus.outer_radius = 0.68
    torus.rings = 16
    torus.ring_segments = 4
    _ring_material = _unshaded(PARRY_COLOR)
    ring = _mesh_node("ParryRing", torus, _ring_material)
    ring.top_level = true

func _mesh_node(title: String, mesh: Mesh, surface: Material) -> MeshInstance3D:
    var node := MeshInstance3D.new()
    node.name = title
    node.mesh = mesh
    node.material_override = surface
    node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    node.visible = false
    add_child(node)
    return node

func _star_mesh() -> ArrayMesh:
    # Branches : (direction, longueur, demi-largeur). Triangles dans le plan XY.
    var spikes := [[Vector2(1, 0), 1.0, 0.13], [Vector2(-1, 0), 0.35, 0.10], [Vector2(0, 1), 0.5, 0.09], [Vector2(0, -1), 0.5, 0.09],
            [Vector2(0.7, 0.7), 0.42, 0.07], [Vector2(0.7, -0.7), 0.42, 0.07]]
    var vertices := PackedVector3Array()
    for spike in spikes:
        var axis: Vector2 = spike[0].normalized()
        var side := Vector2(-axis.y, axis.x) * float(spike[2])
        var tip: Vector2 = axis * float(spike[1])
        vertices.append(Vector3(side.x, side.y, 0))
        vertices.append(Vector3(tip.x, tip.y, 0))
        vertices.append(Vector3(-side.x, -side.y, 0))
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = vertices
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    return mesh

func _build_emitter(index: int) -> CPUParticles3D:
    var emitter := CPUParticles3D.new()
    emitter.name = "Emitter%d" % index
    emitter.top_level = true
    emitter.emitting = false
    emitter.visible = false
    emitter.one_shot = true
    emitter.explosiveness = 1.0
    emitter.local_coords = false
    emitter.amount = 8
    emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var cube := BoxMesh.new()
    cube.size = Vector3(0.09, 0.09, 0.09)
    emitter.mesh = cube
    var surface := _unshaded(Color.WHITE)
    surface.vertex_color_use_as_albedo = true
    emitter.material_override = surface
    var shrink := Curve.new()
    shrink.add_point(Vector2(0.0, 1.0))
    shrink.add_point(Vector2(1.0, 0.0))
    emitter.scale_amount_curve = shrink
    emitter.set_meta(&"ticks_left", 0)
    add_child(emitter)
    return emitter

func _ensure_bus() -> void:
    # default_bus_layout.tres déclare « SFX » ; repli si un projet de test ne l'a pas chargé.
    if AudioServer.get_bus_index(SFX_BUS) < 0:
        AudioServer.add_bus()
        var index := AudioServer.bus_count - 1
        AudioServer.set_bus_name(index, SFX_BUS)
        AudioServer.set_bus_send(index, &"Master")
        AudioServer.set_bus_volume_db(index, -4.0)

# --- Évènements de combat -------------------------------------------------------------

## Couleur d'élément d'un combattant (lue sur son modèle), blanc à défaut.
static func element_color(node: Node) -> Color:
    if node != null and is_instance_valid(node):
        var visual = node.get("frost_visual")
        if visual != null and is_instance_valid(visual) and visual.get("element") != null:
            return ELEMENT_COLORS.get(visual.element, Color.WHITE)
    return Color.WHITE

func is_heavy(hit: RefCounted) -> bool:
    return hit.is_finisher or hit.is_special or hit.damage >= heavy_damage or _is_x3(hit)

func _is_x3(hit: RefCounted) -> bool:
    return hit.is_finisher or (hit.attack != null and hit.attack.id == &"x3")

## Point d'impact : côté du défenseur tourné vers le coup, à la hauteur de la hitbox
## (ou au projectile).
func _impact_point(hit: RefCounted) -> Vector3:
    var base := fighter.global_position
    var height := 1.2
    if hit.attack != null:
        height = clampf(hit.attack.hitbox_center.y, 0.4, 1.9)
    if hit.source != null and is_instance_valid(hit.source) and hit.source != hit.attacker and hit.source is Node3D:
        height = clampf((hit.source as Node3D).global_position.y - base.y, 0.3, 2.0)
    return base + Vector3(-hit.direction * 0.3, height, 0.7)

func _on_hit_resolved(_defender: Node, hit: RefCounted) -> void:
    var visual = fighter.get("frost_visual")
    var point := _impact_point(hit)
    var dir := Vector3(hit.direction, 0.25, 0.0)
    var attacker_color := element_color(hit.attacker)
    match hit.result:
        CombatTypes.Result.HIT:
            var heavy := is_heavy(hit)
            _show_spark(point, hit.direction, hit.damage, attacker_color.lerp(Color.WHITE, 0.25))
            emit_burst(&"impact", point, dir, attacker_color, 6 + hit.damage, 50.0, 6.0, 0.28)
            play_sfx(&"hit_heavy" if heavy else &"hit_light")
            if visual != null and visual.has_method("react_to_hit"):
                visual.react_to_hit(hit.direction, 1.0 if heavy else 0.6, _tremble())
            if _is_x3(hit):
                _shake(heavy_shake)
        CombatTypes.Result.BLOCKED:
            _show_spark(point, hit.direction, maxi(hit.damage / 2, 2), BLOCK_COLOR)
            _shield_flash = 8
            play_sfx(&"guard")
            if visual != null and visual.has_method("react_to_hit"):
                visual.react_to_hit(hit.direction, 0.25, _tremble() * 0.5)
            _log("vfx:shield_flash")
        CombatTypes.Result.ARMORED:
            # Couleur de l'élément du DÉFENSEUR (celui qui porte l'armure), braise par défaut.
            var armor_color := element_color(fighter)
            _show_spark(point, hit.direction, hit.damage, ELEMENT_COLORS[&"ember"] if armor_color == Color.WHITE else armor_color)
            play_sfx(&"hit_light")
        CombatTypes.Result.PARRIED:
            _show_ring(point)
            emit_burst(&"parry", point, dir, PARRY_COLOR, 14, 180.0, 5.0, 0.32)
            play_sfx(&"parry")
            if visual != null and visual.has_method("flash"):
                visual.flash(PARRY_COLOR, 10)
            _shake(parry_shake)

func _on_special_started(_fighter: Node) -> void:
    var visual = fighter.get("frost_visual")
    var element: StringName = visual.element if visual != null and visual.get("element") != null else &"ice"
    var chest := fighter.global_position + Vector3(0.0, 1.2, 0.3)
    if element == &"ember":
        emit_burst(&"special_ember", chest, Vector3.UP, ELEMENT_COLORS[&"ember"], 12, 60.0, 2.5, 0.5, Vector3(0, 3.0, 0))
    elif element == &"wind":
        # Rafale : traits qui filent vers l'avant, presque sans gravité.
        var facing: float = fighter.facing if fighter.facing != 0.0 else 1.0
        emit_burst(&"special_wind", chest, Vector3(facing, 0.15, 0.0), ELEMENT_COLORS[&"wind"], 12, 25.0, 6.0, 0.35, Vector3(0, 0.5, 0))
    elif element == &"earth":
        # Poussière et cailloux soulevés depuis le sol, qui retombent.
        emit_burst(&"special_earth", fighter.global_position + Vector3(0.0, 0.15, 0.3), Vector3.UP, ELEMENT_COLORS[&"earth"], 12, 55.0, 4.0, 0.45, Vector3(0, -12.0, 0))
    else:
        emit_burst(&"special_ice", chest, Vector3.UP, ELEMENT_COLORS[&"ice"], 12, 70.0, 3.5, 0.4, Vector3(0, -4.0, 0))

## Habillage d'un projectile de vent ou de terre (#16). Purement visuel : le projectile garde
## sa boîte de coup et son comportement (scripts/combat/projectile.gd).
func _on_projectile_spawned(projectile: Node3D) -> void:
    var data: Resource = projectile.get("data")
    if data == null:
        return
    var style: StringName = data.projectile_style
    var mesh: Mesh
    var rotation := Vector3.ZERO
    var colour: Color = data.projectile_color
    match style:
        &"gust":
            # Anneau de rafale, face au sens du tir.
            var torus := TorusMesh.new()
            torus.inner_radius = data.hitbox_size.y * 0.28
            torus.outer_radius = data.hitbox_size.y * 0.5
            torus.rings = 10
            torus.ring_segments = 4
            mesh = torus
            rotation = Vector3(0.0, 0.0, PI / 2.0)
        &"pillar":
            # Pilier de roche dressé (la boîte de coup en donne la taille).
            var column := CylinderMesh.new()
            column.top_radius = data.hitbox_size.x * 0.32
            column.bottom_radius = data.hitbox_size.x * 0.5
            column.height = data.hitbox_size.y
            column.radial_segments = 6
            column.rings = 1
            mesh = column
        &"quake":
            # Onde au sol : bourrelet de terre bas et allongé.
            var ridge := PrismMesh.new()
            ridge.size = Vector3(data.hitbox_size.x, data.hitbox_size.y, 0.7)
            mesh = ridge
        _:
            return
    var base := projectile.get_node_or_null(^"Mesh") as MeshInstance3D
    if base != null:
        base.visible = false
    var surface := _unshaded(colour)
    surface.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
    surface.roughness = 0.8
    var node := MeshInstance3D.new()
    node.name = "ElementMesh"
    node.mesh = mesh
    node.material_override = surface
    node.rotation = rotation
    node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    projectile.add_child(node)
    _log("vfx:projectile_" + String(style))

func _on_defeated(_fighter: Node) -> void:
    play_sfx(&"ko")
    emit_burst(&"ko_dust", fighter.global_position + Vector3(0, 0.2, 0.3), Vector3.UP, DUST_COLOR, 14, 75.0, 2.5, 0.5)

# --- Tick -------------------------------------------------------------------------------

func _physics_process(_delta: float) -> void:
    _keep_overlay_free()
    _tick_emitters()
    _tick_meshes()
    if fighter == null or fighter.get("combat") == null:
        return
    var combat: Node = fighter.combat
    _update_shield(combat)
    if combat.hitstop_ticks > 0:
        return
    var on_floor := fighter.is_on_floor()
    var vy := fighter.velocity.y
    var free: bool = combat.stun_ticks <= 0 and not combat.defeated_state
    if _was_on_floor and not on_floor and vy > 1.0 and free:
        _on_takeoff()
    elif not on_floor and not _was_on_floor and vy - _last_vy > 4.0 and free:
        _on_takeoff()  # saut aérien ou rebond
    if not on_floor:
        _air_ticks += 1
        _min_vy = minf(_min_vy, vy)
    elif not _was_on_floor:
        if _air_ticks >= 4 and _min_vy < -3.0:
            _on_landing(clampf(-_min_vy / 14.0, 0.2, 1.0))
        _air_ticks = 0
        _min_vy = 0.0
    _was_on_floor = on_floor
    _last_vy = vy

func _on_takeoff() -> void:
    play_sfx(&"jump")
    var visual = fighter.get("frost_visual")
    if visual != null and visual.has_method("on_takeoff"):
        visual.on_takeoff()

func _on_landing(strength: float) -> void:
    play_sfx(&"land")
    emit_burst(&"dust", fighter.global_position + Vector3(0, 0.05, 0.3), Vector3.UP, DUST_COLOR, int(4 + 6 * strength), 80.0, 1.5 + 1.5 * strength, 0.35, Vector3(0, -2.0, 0))
    var visual = fighter.get("frost_visual")
    if visual != null and visual.has_method("on_landing"):
        visual.on_landing(strength)

func _update_shield(combat: Node) -> void:
    var guarding: bool = not combat.defeated_state and combat.action_state in ["Block", "Parry"]
    shield.visible = guarding or _shield_flash > 0
    if not shield.visible:
        return
    var facing: float = fighter.facing if fighter.facing != 0.0 else 1.0
    shield.position = Vector3(facing * 0.55, 1.05, 0.15)
    var flash := float(_shield_flash) / 8.0
    _shield_material.albedo_color = Color(0.6, 0.9, 1.0, 0.22 + 0.45 * flash)
    shield.scale = Vector3.ONE * (1.0 + 0.15 * flash)

## Le liseré de l'arène (material_overlay) est posé sur les maillages VISIBLES d'un
## combattant, y compris quand l'option « effets réduits » est recoupée en plein combat :
## un effet visible à cet instant le recevrait. Les VFX n'en portent jamais.
func _keep_overlay_free() -> void:
    for node in [spark, shield, ring]:
        if node.material_overlay != null:
            node.material_overlay = null

func _tick_meshes() -> void:
    if _shield_flash > 0:
        _shield_flash -= 1
    # L'étincelle reste pleine taille pendant le hitstop du défenseur (image d'impact).
    var frozen: bool = fighter != null and fighter.get("combat") != null and fighter.combat.hitstop_ticks > 0
    if _spark_ticks > 0 and not frozen:
        _spark_ticks -= 1
        # Apparition pleine taille, puis rétrécissement sur 6 ticks.
        var life := float(_spark_ticks) / 6.0
        spark.scale = Vector3.ONE * last_spark_scale * (0.4 + 0.6 * life)
        spark.visible = _spark_ticks > 0
    if _ring_ticks > 0:
        _ring_ticks -= 1
        var grow := 1.0 - float(_ring_ticks) / 14.0
        ring.scale = Vector3.ONE * (0.5 + 1.2 * grow)
        ring.visible = _ring_ticks > 0

# --- Effets -----------------------------------------------------------------------------

func _show_spark(point: Vector3, direction: float, damage: int, color: Color) -> void:
    _hits += 1
    last_spark_scale = clampf(0.5 + 0.08 * damage, 0.6, 1.6)
    _spark_material.albedo_color = color
    spark.global_position = point
    # Branche principale dans le sens du coup, légère variation d'angle d'un coup à l'autre.
    var tilt := 0.22 if _hits % 2 == 0 else -0.22
    spark.global_rotation = Vector3(0.0, 0.0, (0.0 if direction >= 0.0 else PI) + tilt)
    spark.scale = Vector3.ONE * last_spark_scale
    spark.visible = true
    _spark_ticks = 6
    _log("vfx:spark")

func _show_ring(point: Vector3) -> void:
    ring.global_position = point
    ring.global_rotation = Vector3(PI / 2.0, 0.0, 0.0)
    ring.scale = Vector3.ONE * 0.5
    ring.visible = true
    _ring_ticks = 14
    _log("vfx:parry_ring")

## Rafale de particules (un émetteur du budget). `amount` est divisé par deux en mode
## « effets réduits ». Renvoie l'émetteur utilisé.
func emit_burst(kind: StringName, point: Vector3, direction: Vector3, color: Color, amount: int, spread: float,
        speed: float, lifetime: float, gravity := Vector3(0, -9.0, 0)) -> CPUParticles3D:
    var emitter := _acquire_emitter()
    var count := maxi(amount, 2)
    if reduced_effects:
        count = maxi(count / 2, 2)
    emitter.amount = count
    emitter.lifetime = lifetime
    emitter.direction = direction.normalized()
    emitter.spread = spread
    emitter.initial_velocity_min = speed * 0.6
    emitter.initial_velocity_max = speed
    emitter.gravity = gravity
    emitter.color = color
    emitter.global_position = point
    emitter.visible = true
    emitter.restart()
    emitter.set_meta(&"ticks_left", ceili(lifetime * CombatTypes.TICK_RATE) + 1)
    emitter.set_meta(&"kind", kind)
    _log("vfx:" + String(kind))
    return emitter

func _acquire_emitter() -> CPUParticles3D:
    _prune()
    var chosen: CPUParticles3D = null
    for emitter in emitters:
        if not _live.has(emitter):
            chosen = emitter
            break
    if chosen == null:
        # Les deux émetteurs du combattant sont pris : on réutilise le plus ancien.
        for emitter in _live:
            if emitters.has(emitter):
                chosen = emitter
                break
        _release(chosen)
    while _live.size() >= max_active_emitters():
        _release(_live[0])
    _live.append(chosen)
    return chosen

func _tick_emitters() -> void:
    for emitter in emitters:
        var left: int = emitter.get_meta(&"ticks_left", 0)
        if left > 0:
            emitter.set_meta(&"ticks_left", left - 1)
            if left - 1 <= 0:
                _release(emitter)

static func _release(emitter) -> void:
    _live.erase(emitter)
    if emitter != null and is_instance_valid(emitter):
        emitter.emitting = false
        emitter.visible = false
        emitter.set_meta(&"ticks_left", 0)

static func _prune() -> void:
    for index in range(_live.size() - 1, -1, -1):
        var emitter = _live[index]
        if emitter == null or not is_instance_valid(emitter) or not emitter.is_inside_tree():
            _live.remove_at(index)

func _tremble() -> float:
    return hitstop_tremble * (0.5 if reduced_effects else 1.0)

func _shake(amplitude: float) -> void:
    if not effects_shake or reduced_effects or not is_inside_tree():
        return
    var applied := CameraShake.shake(get_viewport().get_camera_3d(), amplitude, shake_ticks)
    if applied > 0.0:
        last_shake = applied
        _log("vfx:camera_shake")

func play_sfx(id: StringName) -> void:
    var wav := SfxBank.stream(id)
    if wav == null:
        return
    var player := players[_player_index]
    for candidate in players:
        if not candidate.playing:
            player = candidate
            break
    _player_index = (_player_index + 1) % players.size()
    player.stream = wav
    # Headless (tests, CI) : pas de sortie audio ; jouer laisserait des lectures en cours
    # dans l'AudioServer à la fermeture (fuites signalées). Le son est choisi et journalisé.
    if not _headless:
        player.play()
    _log("sfx:" + String(id))

func _log(entry: String) -> void:
    history.append(entry)
    if history.size() > HISTORY_SIZE:
        history.remove_at(0)

## Nombre d'occurrences de `entry` dans le journal (tests).
func count(entry: String) -> int:
    return history.count(entry)
