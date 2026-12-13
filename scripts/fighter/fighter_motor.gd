extends Node
## FighterMotor (issue #7, M2) : course, saut, coyote, tampon, double saut, saut court,
## gravité, plateformes traversables, rebond de champignon, plan Z.
## Extrait tel quel de fighter_3d.gd (`_apply_movement` et `_movement_*`, #5).
## Le corps est le parent (CharacterBody3D) ; les réglages viennent de sa copie `stats`.
## Pas de _physics_process : la façade appelle tick() dans un ordre fixe (plan §2.5).

const FighterInput = preload("res://scripts/input/fighter_input.gd")
const OneWayPlatform = preload("res://scripts/one_way_platform.gd")

var air_jumps_left := 1
## Recul horizontal après un coup (écrit par le combat, amorti ici).
var recoil := 0.0
var air_ticks := 0
var coyote_open := false
var buffer_age := -1
var jump_cut_armed := false
var drop_platform: Node3D
var drop_ticks := 0
## S2 contract: horizontal velocity imposed by launch() for launch_lock_ticks ticks
## (dash specials, ejections); input and recoil are ignored meanwhile.
var launch_lock_ticks := 0
var launch_velocity_x := 0.0

## Hauteur du filet de sécurité (y monde).
const FALL_LIMIT_Y := -8.0
## Modes (#14) : règle de chute, appelée avec le combattant quand il passe sous
## FALL_LIMIT_Y. Elle doit le replacer (ou le mettre hors jeu). Vide = réapparition gratuite.
var fall_handler: Callable

var body: CharacterBody3D:
    get: return get_parent() as CharacterBody3D

## Order per tick: timers -> jump/drop intent -> horizontal -> gravity -> one-way
## filtering (with this tick's velocity) -> move_and_slide.
func tick(intent: FighterInput.Frame, delta: float) -> void:
    var fighter := body
    var stats: Resource = fighter.stats
    var on_floor := fighter.is_on_floor()
    if on_floor:
        air_ticks = 0
        coyote_open = true
        air_jumps_left = stats.max_air_jumps
    else:
        air_ticks += 1
    if buffer_age >= 0:
        buffer_age += 1
        if buffer_age > stats.jump_buffer_ticks:
            buffer_age = -1
    var jump_pressed := intent.is_pressed(FighterInput.JUMP)
    if jump_pressed:
        var platform := _one_way_under_feet() if on_floor and intent.move.y < stats.drop_axis_threshold else null
        if platform != null:
            _start_drop(platform)
            on_floor = false
        else:
            buffer_age = 0
    if buffer_age >= 0:
        _try_jump(jump_pressed, on_floor)
    # Short hop: releasing A during the ascent of an input jump cuts vy once.
    # A same-tick tap (AI, tests, legacy adapter) keeps the full jump.
    if jump_cut_armed and intent.is_released(FighterInput.JUMP) and not jump_pressed and fighter.velocity.y > 0.0:
        fighter.velocity.y *= stats.jump_release_multiplier
        jump_cut_armed = false
    if launch_lock_ticks > 0:
        launch_lock_ticks -= 1
        fighter.velocity.x = launch_velocity_x
    else:
        # A dash/launch goes through; otherwise bodies push each other apart.
        fighter.velocity.x = clampf(intent.move.x, -1.0, 1.0) * stats.move_speed * speed_multiplier() + recoil + body_push_speed()
    recoil = move_toward(recoil, 0.0, delta * 18.0)
    if not on_floor:
        fighter.velocity.y = maxf(fighter.velocity.y - stats.gravity * delta, -stats.max_fall_speed)
    if fighter.velocity.y <= 0.0:
        jump_cut_armed = false
    fighter.velocity.z = 0.0
    _update_one_way(delta)
    fighter.move_and_slide()
    fighter.global_position.z = 0.0
    if fighter.is_on_floor():
        air_jumps_left = stats.max_air_jumps
    # Filet de sécurité sous y = −8. Modes (#14) : si l'arène a posé `fall_handler`
    # (MatchController), la règle du mode décide (pénalité en Survival, vie perdue en
    # Smash) ; sinon réapparition gratuite au point de départ (comportement d'avant #14).
    if fighter.global_position.y < FALL_LIMIT_Y:
        if fall_handler.is_valid():
            fall_handler.call(fighter)
        else:
            fighter.global_position = fighter.spawn_position
            fighter.velocity = Vector3.ZERO
            reset()

## Ground jump (floor or coyote) has priority; otherwise a fresh press in the air
## spends an air jump. A buffered press waits for the landing.
func _try_jump(pressed_now: bool, on_floor: bool) -> void:
    var fighter := body
    var stats: Resource = fighter.stats
    var coyote: bool = coyote_open and air_ticks <= stats.coyote_ticks and fighter.velocity.y <= 0.1
    if on_floor or coyote:
        fighter.velocity.y = maxf(fighter.velocity.y, stats.jump_speed)
        air_jumps_left = stats.max_air_jumps
    elif pressed_now and air_jumps_left > 0:
        fighter.velocity.y = stats.double_jump_speed
        air_jumps_left -= 1
    else:
        return
    buffer_age = -1
    coyote_open = false
    jump_cut_armed = true

## Recul horizontal après un coup (vitesse en u/s, amortie à chaque tick).
func apply_recoil(speed_x: float) -> void:
    recoil = speed_x

## Called by spring mushrooms: a bounce gives the air jump back (D9).
## Retour téléphone (2026-12-12) : les combattants ne se traversent plus. Pas de collision
## dure entre corps (empilement, blocage sur la tête) : une poussée douce, plus forte que la
## course (9 > 7 m/s), sépare deux combattants qui se chevauchent à la même hauteur.
## Sauter par-dessus l'adversaire reste possible (écart vertical >= BODY_PUSH_HEIGHT).
const BODY_PUSH_WIDTH := 0.7
const BODY_PUSH_HEIGHT := 1.6
const BODY_PUSH_SPEED := 9.0

func body_push_speed() -> float:
    var fighter := body
    var other = fighter.get("opponent")
    if other == null or not is_instance_valid(other) or other.defeated_state or fighter.defeated_state:
        return 0.0
    var dx: float = fighter.global_position.x - other.global_position.x
    if absf(dx) >= BODY_PUSH_WIDTH or absf(fighter.global_position.y - other.global_position.y) >= BODY_PUSH_HEIGHT:
        return 0.0
    var side := signf(dx)
    if side == 0.0:
        side = -1.0 if fighter.get_instance_id() < other.get_instance_id() else 1.0
    return side * BODY_PUSH_SPEED * (1.0 - absf(dx) / BODY_PUSH_WIDTH)

## S2 contract: status effects on the run speed (slow from #10), 1.0 without status.
## Read every tick, never written into stats.
func speed_multiplier() -> float:
    var combat: Node = body.get_node_or_null(^"Combat")
    if combat == null:
        return 1.0
    return combat.specials.move_speed_multiplier()

## S2 contract (specials #10, ejections #8): set the velocity now. With lock_ticks > 0
## the horizontal speed is held for that many ticks. A launch ends variable-jump control.
func launch(velocity: Vector2, lock_ticks := 0) -> void:
    var fighter := body
    fighter.velocity.x = velocity.x
    fighter.velocity.y = velocity.y
    launch_velocity_x = velocity.x
    launch_lock_ticks = maxi(lock_ticks, 0)
    jump_cut_armed = false

func on_spring_bounce() -> void:
    air_jumps_left = body.stats.max_air_jumps
    coyote_open = false
    jump_cut_armed = false

func reset() -> void:
    air_jumps_left = body.stats.max_air_jumps
    air_ticks = 0
    coyote_open = false
    buffer_age = -1
    jump_cut_armed = false
    drop_platform = null
    drop_ticks = 0
    launch_lock_ticks = 0
    launch_velocity_x = 0.0

func _start_drop(platform: Node3D) -> void:
    drop_platform = platform
    drop_ticks = body.stats.drop_through_ticks
    buffer_age = -1
    coyote_open = false
    jump_cut_armed = false

## One-way platform currently supporting the feet, or null (full floor, air).
func _one_way_under_feet() -> Node3D:
    var fighter := body
    var foot_half := _foot_half_width()
    for platform in get_tree().get_nodes_in_group(OneWayPlatform.GROUP):
        if absf(fighter.global_position.y - platform.surface_top()) <= 0.05 \
                and absf(fighter.global_position.x - OneWayPlatform.box_center_x(platform)) < platform.surface_half_width() + foot_half:
            return platform
    return null

func _foot_half_width() -> float:
    var foot := body.get_node_or_null("FootShape") as CollisionShape3D
    if foot != null and foot.shape is BoxShape3D:
        return (foot.shape as BoxShape3D).size.x * 0.5
    return 0.3

## Decides, for this fighter and this tick, which one-way platforms are solid.
## Rising (vy > 0.1) or feet under the top minus tolerance: pass through.
## Descending with the feet at/above the top: solid (the shape sweep lands it).
func _update_one_way(delta: float) -> void:
    var fighter := body
    var stats: Resource = fighter.stats
    if drop_ticks > 0:
        drop_ticks -= 1
    var feet := fighter.global_position.y
    var tolerance := maxf(stats.one_way_min_tolerance, -fighter.velocity.y * delta + 0.02)
    for platform in get_tree().get_nodes_in_group(OneWayPlatform.GROUP):
        var top: float = platform.surface_top()
        var passing := fighter.velocity.y > 0.1 or feet < top - tolerance
        if platform == drop_platform:
            if drop_ticks > 0 and feet >= top - stats.drop_through_depth:
                passing = true
            else:
                drop_platform = null
        platform.set_pass_through(fighter, passing)
