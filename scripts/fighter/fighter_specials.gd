extends Node
## FighterSpecials — #10 : spéciaux Y (neutre, côté, haut, bas), cooldowns, projectiles,
## armure, ralentissement. Contrat S2 : docs/architecture/COMBAT_CONTRACT.md (signatures
## figées : try_start, tick, is_busy, on_interrupted, reset).
## Kits et valeurs : data/specials/<id>/<slot>.tres (SpecialData, PROPOSITION), désignés
## par le groupe « Specials » de FighterStats. Timers en ticks entiers (60 Hz).
## Les coups passent par combat.deliver_hit(cible, hit) ; le mouvement par
## body.motor.launch(vitesse, lock_ticks).
##
## Déroulé d'un spécial (ticks comptés depuis le déclenchement, `elapsed`) :
##   0 … startup−1   : préparation (ancré au sol si root_on_ground)
##   startup         : activation (projectile, mur, dash, élan vertical)
##   startup … +active−1 : hitbox au corps (DASH, RISE, WAVE), une touche par activation
##   … total_ticks() : récupération ; is_busy() reste vrai jusqu'à la fin.

const FighterInput = preload("res://scripts/input/fighter_input.gd")
const CombatTypes = preload("res://scripts/combat/combat_types.gd")
const HitInfo = preload("res://scripts/combat/hit_info.gd")
const HitGeometry = preload("res://scripts/combat/hit_geometry.gd")
const SpecialData = preload("res://scripts/combat/special_data.gd")
const ProjectileScene = preload("res://scenes/combat/projectile.tscn")

const NEUTRAL := &"neutral"
const SIDE := &"side"
const UP := &"up"
const DOWN := &"down"
const SLOTS: Array[StringName] = [NEUTRAL, SIDE, UP, DOWN]
## Repli quand FighterStats ne désigne pas de ressource : data/specials/<id>/<slot>.tres.
const KIT_PATH := "res://data/specials/%s/%s.tres"

## Projectile ou mur créé (tests, futurs VFX #12).
signal projectile_spawned(projectile)

var combat: Node:
    get: return get_parent()

## Recharge restante par emplacement (ticks).
var cooldowns := {}
## Spécial en cours (null sinon), son emplacement, son tick courant et son sens (+1/−1).
var active: SpecialData
var active_slot: StringName = &""
var elapsed := 0
var direction := 1.0
## Coups encore absorbables par l'armure du spécial en cours.
var armor_left := 0
## Emplacements « une fois par vol » déjà utilisés depuis le dernier contact au sol.
var air_used := {}
## Statut ralenti (non cumulable) : ticks restants et ratio appliqué.
var slow_ticks_left := 0
var slow_ratio := 0.0
var _slow_base_speed := 0.0
var _hit_targets: Array = []
var _spawned: Array = []

## Y pressé ce tick (intent.move donne la direction). Vrai si un spécial démarre.
func try_start(intent: FighterInput.Frame) -> bool:
    var fighter: Node = combat.body
    if not fighter.match_active or combat.defeated_state or combat.stun_time > 0.0:
        return false
    if is_busy() or combat.action_time > 0.0 or combat.attack_pending:
        return false
    var move: Vector2 = intent.move if intent != null else Vector2.ZERO
    var slot := slot_for(move)
    var data := special_for(slot)
    if data == null or cooldown_left(slot) > 0:
        return false
    if data.once_per_air and air_used.get(slot, false):
        return false
    _ensure_connected()
    active = data
    active_slot = slot
    elapsed = 0
    _hit_targets.clear()
    direction = signf(move.x) if slot == SIDE and move.x != 0.0 else (signf(fighter.facing) if fighter.facing != 0.0 else 1.0)
    cooldowns[slot] = data.cooldown_ticks
    if data.once_per_air:
        air_used[slot] = true
    armor_left = data.armor_hits
    combat.request_pose(data.pose, data.total_ticks() / float(CombatTypes.TICK_RATE))
    _root()
    combat.special_started.emit(fighter)
    return true

## Timers par tick (recharges, statut, spécial en cours), avant l'application de l'intent.
func tick(_delta: float) -> void:
    for slot in cooldowns.keys():
        cooldowns[slot] = maxi(int(cooldowns[slot]) - 1, 0)
    _tick_slow()
    var fighter: Node = combat.body
    if active == null:
        if fighter.is_on_floor():
            air_used.clear()
        return
    # Parry-Stunned, Guard-Broken… : un étourdissement annule aussi le spécial.
    if combat.stun_time > 0.0 or combat.defeated_state:
        _end()
        return
    elapsed += 1
    var data := active
    if elapsed == data.startup:
        _activate()
    if data.kind in [SpecialData.Kind.DASH, SpecialData.Kind.RISE, SpecialData.Kind.WAVE] \
            and elapsed >= data.startup and elapsed < data.startup + data.active:
        _check_body_hit()
    if active == null:
        return
    _root()
    if elapsed >= data.total_ticks():
        _end()

## Vrai tant qu'un spécial possède le combattant (X et autres spéciaux refusés).
func is_busy() -> bool:
    return active != null

## Ce combattant a pris un HIT : le spécial en cours est annulé (dash, tir pas encore
## parti…). Les projectiles déjà lancés restent (ils appartiennent à la scène).
func on_interrupted(_hit: RefCounted) -> void:
    if active != null:
        _end()

func reset() -> void:
    cooldowns.clear()
    active = null
    active_slot = &""
    elapsed = 0
    armor_left = 0
    air_used.clear()
    _hit_targets.clear()
    _clear_slow()
    clear_projectiles()

# --- API #10 hors contrat (lecture par Guard #9, tests, HUD) ------------------------

## Super-armure active : la garde (#9) doit alors renvoyer Result.ARMORED.
## Le coup absorbé est décompté ici, sur le signal hit_resolved (ARMORED).
func has_armor() -> bool:
    return active != null and armor_left > 0 and elapsed >= active.armor_from \
            and elapsed < active.startup + active.active

## Ralentissement non cumulable : un nouveau ralenti rafraîchit la durée (max) et garde
## le plus fort ratio, sans jamais les multiplier.
## Effet : vitesse de déplacement de la COPIE locale de stats (voir besoin de contrat
## dans la PR #10 : à remplacer par un multiplicateur lu par le Motor).
func apply_slow(ratio: float, ticks: int) -> void:
    if ticks <= 0 or ratio <= 0.0 or combat.defeated_state:
        return
    var stats: Resource = combat.body.stats
    if slow_ticks_left <= 0:
        _slow_base_speed = stats.move_speed
        slow_ratio = 0.0
    if ratio > slow_ratio:
        slow_ratio = ratio
        stats.move_speed = _slow_base_speed * (1.0 - slow_ratio)
    slow_ticks_left = maxi(slow_ticks_left, ticks)

func is_slowed() -> bool:
    return slow_ticks_left > 0

## Multiplicateur de vitesse de déplacement dû aux statuts (1.0 sans statut).
func move_speed_multiplier() -> float:
    return 1.0 - slow_ratio if slow_ticks_left > 0 else 1.0

func cooldown_left(slot: StringName) -> int:
    return int(cooldowns.get(slot, 0))

## Direction du stick → emplacement. Haut/bas priment quand |y| ≥ |x|.
func slot_for(move: Vector2) -> StringName:
    var threshold: float = _threshold()
    if move.y >= threshold and move.y >= absf(move.x):
        return UP
    if move.y <= -threshold and -move.y >= absf(move.x):
        return DOWN
    if absf(move.x) >= threshold:
        return SIDE
    return NEUTRAL

## SpecialData de l'emplacement pour ce combattant (FighterStats, sinon data/specials/<id>/).
func special_for(slot: StringName) -> SpecialData:
    var stats: Resource = combat.body.stats
    var res: Resource = stats.get("special_%s" % slot)
    if res == null:
        var path := KIT_PATH % [stats.id, slot]
        if ResourceLoader.exists(path):
            res = load(path)
    return res as SpecialData

## Projectiles et murs encore en jeu.
func live_projectiles() -> Array:
    _spawned = _spawned.filter(func(p) -> bool: return is_instance_valid(p) and not p.dead)
    return _spawned

func clear_projectiles() -> void:
    for p in _spawned:
        if is_instance_valid(p):
            p.expire()
    _spawned.clear()

# --- interne -------------------------------------------------------------------------

func _activate() -> void:
    var fighter: Node = combat.body
    var data := active
    match data.kind:
        SpecialData.Kind.PROJECTILE:
            _spawn(data, false)
        SpecialData.Kind.BARRIER:
            _spawn(data, true)
        SpecialData.Kind.DASH:
            fighter.motor.launch(Vector2(data.launch_velocity.x * direction, 0.0), data.active)
        SpecialData.Kind.RISE:
            fighter.motor.launch(Vector2(data.launch_velocity.x * direction, data.launch_velocity.y), 0)

func _spawn(data: SpecialData, barrier: bool) -> void:
    var fighter: Node3D = combat.body
    var parent := fighter.get_parent()
    if parent == null:
        return
    var node: Node3D = ProjectileScene.instantiate()
    node.setup(fighter, data, direction, barrier)
    parent.add_child(node)
    var offset: Vector2 = data.barrier_offset if barrier else data.spawn_offset
    node.global_position = fighter.global_position + Vector3(offset.x * direction, offset.y, 0.0)
    _spawned.append(node)
    projectile_spawned.emit(node)

## Hitbox au corps (DASH, RISE, WAVE) : une seule touche par activation.
func _check_body_hit() -> void:
    var fighter: Node3D = combat.body
    var target: Node3D = fighter.opponent
    if not is_instance_valid(target) or _hit_targets.has(target):
        return
    var data := active
    var hit_dir := direction
    var box: Rect2
    if data.kind == SpecialData.Kind.WAVE:
        # Onde symétrique : la cible est repoussée vers l'extérieur.
        box = HitGeometry.hitbox(fighter.global_position, 1.0, Vector2(0.0, data.hitbox_center.y), data.hitbox_size)
        var dx := target.global_position.x - fighter.global_position.x
        hit_dir = signf(dx) if dx != 0.0 else direction
    else:
        box = HitGeometry.hitbox(fighter.global_position, direction, data.hitbox_center, data.hitbox_size)
    if not HitGeometry.overlaps(box, target):
        return
    _hit_targets.append(target)
    combat.deliver_hit(target, HitInfo.from_attack(data, fighter, hit_dir, fighter))

## Ancrage au sol : vitesse horizontale nulle pour ce tick (via launch, sans toucher vy).
func _root() -> void:
    if active == null or not active.root_on_ground:
        return
    # DASH et RISE : ancrés pendant la préparation seulement, le launch gère la suite.
    if (active.kind == SpecialData.Kind.DASH or active.kind == SpecialData.Kind.RISE) \
            and elapsed >= active.startup and elapsed < active.startup + active.active:
        return
    var fighter: CharacterBody3D = combat.body
    if fighter.is_on_floor():
        fighter.motor.launch(Vector2(0.0, fighter.velocity.y), 1)

func _end() -> void:
    active = null
    active_slot = &""
    armor_left = 0
    _hit_targets.clear()

func _tick_slow() -> void:
    if slow_ticks_left > 0:
        slow_ticks_left -= 1
        if slow_ticks_left == 0:
            _clear_slow()

func _clear_slow() -> void:
    if slow_ratio > 0.0 and is_instance_valid(combat) and combat.body != null:
        combat.body.stats.move_speed = _slow_base_speed
    slow_ticks_left = 0
    slow_ratio = 0.0

func _threshold() -> float:
    var value = combat.body.stats.get("special_axis_threshold")
    return float(value) if value != null else 0.5

func _ensure_connected() -> void:
    if not combat.hit_resolved.is_connected(_on_hit_resolved):
        combat.hit_resolved.connect(_on_hit_resolved)

func _ready() -> void:
    _ensure_connected()

## Coup absorbé par l'armure (ARMORED décidé par la garde) : décompte.
func _on_hit_resolved(_fighter: Node, hit: RefCounted) -> void:
    if hit.result == CombatTypes.Result.ARMORED and armor_left > 0:
        armor_left -= 1

func _exit_tree() -> void:
    clear_projectiles()
