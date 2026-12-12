extends CharacterBody3D

const FighterInput = preload("res://scripts/input/fighter_input.gd")
const OneWayPlatform = preload("res://scripts/one_way_platform.gd")
const FighterStatsScript = preload("res://scripts/fighter/fighter_stats.gd")

signal attack_started(fighter)
signal special_started(fighter)
signal defeated(fighter)

## Physical fighters share the X/Y combat plane and animation API.
@export var player_controlled := true
@export var ai_enabled := true
## Données du personnage (M1, docs/architecture/MODULAR_PLAN.md §2.4). Le setter garde
## une copie locale : modifier un combattant ne touche ni le .tres ni l'autre combattant.
@export var stats: Resource = FighterStatsScript.new():
    set(value):
        stats = (value if value != null else FighterStatsScript.new()).duplicate(true)
@export var spawn_position := Vector3(-4, 0.6, 0)
## Proxys historiques (tests, outils) vers la copie locale de `stats`.
var move_speed: float:
    get: return stats.move_speed
    set(value): stats.move_speed = value
var jump_speed: float:
    get: return stats.jump_speed
    set(value): stats.jump_speed = value
var gravity: float:
    get: return stats.gravity
    set(value): stats.gravity = value
var attack_interval: float:
    get: return stats.attack_interval
    set(value): stats.attack_interval = value
var attack_damage: int:
    get: return stats.attack_damage
    set(value): stats.attack_damage = value
var double_jump_speed: float:
    get: return stats.double_jump_speed
    set(value): stats.double_jump_speed = value
var max_air_jumps: int:
    get: return stats.max_air_jumps
    set(value): stats.max_air_jumps = value
var coyote_ticks: int:
    get: return stats.coyote_ticks
    set(value): stats.coyote_ticks = value
var jump_buffer_ticks: int:
    get: return stats.jump_buffer_ticks
    set(value): stats.jump_buffer_ticks = value
var jump_release_multiplier: float:
    get: return stats.jump_release_multiplier
    set(value): stats.jump_release_multiplier = value
var max_fall_speed: float:
    get: return stats.max_fall_speed
    set(value): stats.max_fall_speed = value
var drop_through_ticks: int:
    get: return stats.drop_through_ticks
    set(value): stats.drop_through_ticks = value
var drop_through_depth: float:
    get: return stats.drop_through_depth
    set(value): stats.drop_through_depth = value
var drop_axis_threshold: float:
    get: return stats.drop_axis_threshold
    set(value): stats.drop_axis_threshold = value
var one_way_min_tolerance: float:
    get: return stats.one_way_min_tolerance
    set(value): stats.one_way_min_tolerance = value
## S1 input contract: every source (keyboard, touch, AI, tests) writes here.
## See docs/architecture/INPUT_CONTRACT.md. Read once per tick in _physics_process.
var input := FighterInput.new()
## Legacy adapters kept for existing tests/tools; new code must use `input`.
var move_input := 0.0:
    set(value):
        move_input = value
        input.set_axis(&"legacy", Vector2(value, 0.0))
var jump_requested := false:
    set(value):
        if value:
            input.tap(&"legacy", FighterInput.JUMP)
var frost_visual: Node3D
var animation_state := "Idle"
var action_state := ""
var action_time := 0.0
var facing := 1.0
var opponent: CharacterBody3D
var health := 100
var defeated_state := false
var match_active := true
var stun_time := 0.0
var attack_cooldown := 0.0
var attack_windup := 0.0
var attack_pending := false
var ai_jump_cooldown := 0.0
var ai_takeoff_x := INF
var ai_step_platform: StaticBody3D
var recoil := 0.0
## Movement state (#5).
var air_jumps_left := 1
var _movement_air_ticks := 0
var _movement_coyote_open := false
var _movement_buffer_age := -1
var _movement_jump_cut_armed := false
var _movement_drop_platform: Node3D
var _movement_drop_ticks := 0

func _ready() -> void:
    $Body.hide()
    health = stats.max_health
    frost_visual = Node3D.new()
    frost_visual.set_script(preload("res://scripts/frost_visual.gd") if player_controlled else preload("res://scripts/bot_visual.gd"))
    frost_visual.name = "FrostVisual" if player_controlled else "BotVisual"
    add_child(frost_visual)
    if not player_controlled:
        facing = -1.0

func request_attack() -> void:
    if not match_active or defeated_state or stun_time > 0.0 or action_time > 0.0 or attack_cooldown > 0.0:
        return
    request_pose("Attack", 0.4)
    attack_cooldown = attack_interval
    attack_windup = stats.attack_windup
    attack_pending = true
    attack_started.emit(self)

## Temporary S1 special (Y): visual placeholder only. Real specials arrive in #10.
func request_special() -> void:
    if not match_active or defeated_state or stun_time > 0.0 or action_time > 0.0:
        return
    request_pose("Parry", 0.4)
    special_started.emit(self)

func request_pose(pose: String, duration: float) -> void:
    if pose in ["Attack", "Block", "Parry", "Hit", "KO"]:
        action_state = pose
        action_time = maxf(duration, 0.01)

func receive_hit(damage: int, direction: float) -> void:
    if not match_active or defeated_state:
        return
    health = maxi(health - maxi(damage, 0), 0)
    attack_pending = false
    recoil = direction * stats.recoil_speed
    if health == 0:
        defeated_state = true
        request_pose("KO", 10.0)
        defeated.emit(self)
    else:
        stun_time = stats.hitstun
        request_pose("Hit", stun_time)

func _resolve_attack() -> void:
    if not is_instance_valid(opponent) or opponent.defeated_state:
        return
    var gap: Vector3 = opponent.global_position - global_position
    # Baseline distance check; formal hitbox/hurtbox rules arrive in task07.
    if absf(gap.x) <= 1.7 and absf(gap.y) <= 0.9 and gap.x * facing >= -0.15:
        opponent.receive_hit(attack_damage, facing)

func reset_fighter() -> void:
    global_position = spawn_position
    velocity = Vector3.ZERO
    move_input = 0.0
    input.release_all()
    health = stats.max_health
    defeated_state = false
    match_active = true
    stun_time = 0.0
    attack_cooldown = 0.0
    attack_windup = 0.0
    attack_pending = false
    ai_jump_cooldown = 0.0
    ai_takeoff_x = INF
    ai_step_platform = null
    recoil = 0.0
    _movement_reset()
    action_state = ""
    action_time = 0.0
    facing = 1.0 if player_controlled else -1.0
    update_visual(0.0)

func update_visual(delta: float) -> void:
    action_time = maxf(action_time - delta, 0.0)
    if action_time <= 0.0:
        action_state = ""
    if defeated_state:
        animation_state = "KO"
    elif action_state != "":
        animation_state = action_state
    elif not is_on_floor():
        animation_state = "Jump" if velocity.y > 0.0 else "Fall"
    elif absf(velocity.x) > 0.1:
        animation_state = "Run"
    else:
        animation_state = "Idle"
    if absf(velocity.x) > 0.1 and stun_time <= 0.0:
        facing = signf(velocity.x)
    if is_instance_valid(frost_visual):
        frost_visual.scale.x = facing
        frost_visual.play_state(animation_state)

func _ai_axis() -> float:
    if not ai_enabled or not is_instance_valid(opponent) or opponent.defeated_state:
        return 0.0
    var goal: Vector3 = opponent.global_position
    # Use a reachable side platform when the target is above one-jump height.
    if is_instance_valid(ai_step_platform):
        var step_top: float = OneWayPlatform.box_top(ai_step_platform)
        if (is_on_floor() and global_position.y >= step_top - 0.1) or goal.y <= global_position.y + 0.5:
            ai_step_platform = null
        else:
            goal = Vector3(ai_step_platform.global_position.x, step_top, 0.0)
    if not is_instance_valid(ai_step_platform) and goal.y - global_position.y > jump_speed * jump_speed / (2.0 * gravity) - 0.1:
        var best_distance := INF
        for candidate in get_parent().get_children():
            if candidate is StaticBody3D:
                var top: float = OneWayPlatform.box_top(candidate)
                var rise: float = top - global_position.y
                if rise > 0.4 and rise < jump_speed * jump_speed / (2.0 * gravity) - 0.1:
                    var distance: float = absf(candidate.global_position.x - global_position.x)
                    if distance < best_distance:
                        best_distance = distance
                        ai_step_platform = candidate
                        goal = Vector3(candidate.global_position.x, top, 0.0)
    var gap: Vector3 = goal - global_position
    if absf(gap.x) > 0.05:
        facing = signf(gap.x)
    if is_on_floor() and gap.y > 0.6:
        if is_inf(ai_takeoff_x) and ai_jump_cooldown <= 0.0:
            # If a platform blocks a direct jump, run past its nearest edge first.
            var ray := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 2.05, 0), global_position + Vector3(0, 3.1, 0), 1)
            var ceiling := get_world_3d().direct_space_state.intersect_ray(ray)
            if not ceiling.is_empty():
                var platform = ceiling["collider"]
                if platform is StaticBody3D:
                    var half_width: float = OneWayPlatform.box_half_width(platform)
                    var side := -1.0 if global_position.x < platform.global_position.x else 1.0
                    ai_takeoff_x = platform.global_position.x + side * (half_width + 0.75)
        if not is_inf(ai_takeoff_x):
            if absf(global_position.x - ai_takeoff_x) > 0.12:
                return signf(ai_takeoff_x - global_position.x)
            ai_takeoff_x = INF
        if ai_jump_cooldown <= 0.0:
            input.tap(&"ai", FighterInput.JUMP)
            ai_jump_cooldown = 0.9
    var attack_gap: Vector3 = opponent.global_position - global_position
    if absf(attack_gap.x) <= 1.5 and absf(attack_gap.y) <= 0.9:
        input.tap(&"ai", FighterInput.ATTACK)
        return 0.0
    return signf(gap.x) if absf(gap.x) > 0.4 else 0.0

func _physics_process(delta: float) -> void:
    attack_cooldown = maxf(attack_cooldown - delta, 0.0)
    stun_time = maxf(stun_time - delta, 0.0)
    ai_jump_cooldown = maxf(ai_jump_cooldown - delta, 0.0)
    if attack_pending:
        attack_windup = maxf(attack_windup - delta, 0.0)
        if attack_windup <= 0.0:
            attack_pending = false
            _resolve_attack()
    var can_act := match_active and not defeated_state and stun_time <= 0.0
    if not player_controlled:
        # The AI is just another input source: it writes intents, then they are consumed.
        input.set_axis(&"ai", Vector2(_ai_axis(), 0.0) if can_act else Vector2.ZERO)
    var intent: FighterInput.Frame = input.consume()
    if not can_act:
        intent = FighterInput.Frame.new()
        # Losing control (stun, KO, end of round) also ends variable-jump control:
        # the release edge is not seen while stunned, so never leave the cut armed.
        _movement_jump_cut_armed = false
    _apply_actions(intent)
    _apply_movement(intent, delta)
    update_visual(delta)

## COMBAT domain (#6 wiring now, #8 #9 #10 later): attack, special, guard.
func _apply_actions(intent: FighterInput.Frame) -> void:
    if intent.is_pressed(FighterInput.ATTACK):
        request_attack()
    if intent.is_pressed(FighterInput.SPECIAL):
        request_special()
    # Guard is held: refresh a short Block pose while B stays down (real guard in #9).
    if intent.is_held(FighterInput.GUARD) and (action_state == "" or action_state == "Block"):
        request_pose("Block", 0.1)

## PHYSICS/MOVEMENT domain (#5): run, jump, gravity, platforms.
## Order per tick: timers -> jump/drop intent -> horizontal -> gravity -> one-way
## filtering (with this tick's velocity) -> move_and_slide.
func _apply_movement(intent: FighterInput.Frame, delta: float) -> void:
    var on_floor := is_on_floor()
    if on_floor:
        _movement_air_ticks = 0
        _movement_coyote_open = true
        air_jumps_left = max_air_jumps
    else:
        _movement_air_ticks += 1
    if _movement_buffer_age >= 0:
        _movement_buffer_age += 1
        if _movement_buffer_age > jump_buffer_ticks:
            _movement_buffer_age = -1
    var jump_pressed := intent.is_pressed(FighterInput.JUMP)
    if jump_pressed:
        var drop_platform := _movement_one_way_under_feet() if on_floor and intent.move.y < drop_axis_threshold else null
        if drop_platform != null:
            _movement_start_drop(drop_platform)
            on_floor = false
        else:
            _movement_buffer_age = 0
    if _movement_buffer_age >= 0:
        _movement_try_jump(jump_pressed, on_floor)
    # Short hop: releasing A during the ascent of an input jump cuts vy once.
    # A same-tick tap (AI, tests, legacy adapter) keeps the full jump.
    if _movement_jump_cut_armed and intent.is_released(FighterInput.JUMP) and not jump_pressed and velocity.y > 0.0:
        velocity.y *= jump_release_multiplier
        _movement_jump_cut_armed = false
    velocity.x = clampf(intent.move.x, -1.0, 1.0) * move_speed + recoil
    recoil = move_toward(recoil, 0.0, delta * 18.0)
    if not on_floor:
        velocity.y = maxf(velocity.y - gravity * delta, -max_fall_speed)
    if velocity.y <= 0.0:
        _movement_jump_cut_armed = false
    velocity.z = 0.0
    _movement_update_one_way(delta)
    move_and_slide()
    global_position.z = 0.0
    if is_on_floor():
        air_jumps_left = max_air_jumps
    # Temporary safety reset until the Smash match rules are introduced.
    if global_position.y < -8.0:
        global_position = spawn_position
        velocity = Vector3.ZERO
        _movement_reset()

## Ground jump (floor or coyote) has priority; otherwise a fresh press in the air
## spends an air jump. A buffered press waits for the landing.
func _movement_try_jump(pressed_now: bool, on_floor: bool) -> void:
    var coyote := _movement_coyote_open and _movement_air_ticks <= coyote_ticks and velocity.y <= 0.1
    if on_floor or coyote:
        velocity.y = maxf(velocity.y, jump_speed)
        air_jumps_left = max_air_jumps
    elif pressed_now and air_jumps_left > 0:
        velocity.y = double_jump_speed
        air_jumps_left -= 1
    else:
        return
    _movement_buffer_age = -1
    _movement_coyote_open = false
    _movement_jump_cut_armed = true

## Called by spring mushrooms: a bounce gives the air jump back.
func _movement_restore_air_jumps() -> void:
    air_jumps_left = max_air_jumps
    _movement_coyote_open = false
    _movement_jump_cut_armed = false

func _movement_reset() -> void:
    air_jumps_left = max_air_jumps
    _movement_air_ticks = 0
    _movement_coyote_open = false
    _movement_buffer_age = -1
    _movement_jump_cut_armed = false
    _movement_drop_platform = null
    _movement_drop_ticks = 0

func _movement_start_drop(platform: Node3D) -> void:
    _movement_drop_platform = platform
    _movement_drop_ticks = drop_through_ticks
    _movement_buffer_age = -1
    _movement_coyote_open = false
    _movement_jump_cut_armed = false

## One-way platform currently supporting the feet, or null (full floor, air).
func _movement_one_way_under_feet() -> Node3D:
    var foot_half := _movement_foot_half_width()
    for platform in get_tree().get_nodes_in_group(OneWayPlatform.GROUP):
        if absf(global_position.y - platform.surface_top()) <= 0.05 \
                and absf(global_position.x - OneWayPlatform.box_center_x(platform)) < platform.surface_half_width() + foot_half:
            return platform
    return null

func _movement_foot_half_width() -> float:
    var foot := get_node_or_null("FootShape") as CollisionShape3D
    if foot != null and foot.shape is BoxShape3D:
        return (foot.shape as BoxShape3D).size.x * 0.5
    return 0.3

## Decides, for this fighter and this tick, which one-way platforms are solid.
## Rising (vy > 0.1) or feet under the top minus tolerance: pass through.
## Descending with the feet at/above the top: solid (the shape sweep lands it).
func _movement_update_one_way(delta: float) -> void:
    if _movement_drop_ticks > 0:
        _movement_drop_ticks -= 1
    var feet := global_position.y
    var tolerance := maxf(one_way_min_tolerance, -velocity.y * delta + 0.02)
    for platform in get_tree().get_nodes_in_group(OneWayPlatform.GROUP):
        var top: float = platform.surface_top()
        var passing := velocity.y > 0.1 or feet < top - tolerance
        if platform == _movement_drop_platform:
            if _movement_drop_ticks > 0 and feet >= top - drop_through_depth:
                passing = true
            else:
                _movement_drop_platform = null
        platform.set_pass_through(self, passing)
