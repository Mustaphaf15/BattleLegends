extends CharacterBody3D

const FighterInput = preload("res://scripts/input/fighter_input.gd")
const OneWayPlatform = preload("res://scripts/one_way_platform.gd")
const FighterStatsScript = preload("res://scripts/fighter/fighter_stats.gd")
const FighterMotorScript = preload("res://scripts/fighter/fighter_motor.gd")
const FighterCombatScript = preload("res://scripts/fighter/fighter_combat.gd")
const CombatVfxScript = preload("res://scripts/vfx/combat_vfx.gd")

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
var facing := 1.0
var opponent: CharacterBody3D
var match_active := true
var ai_jump_cooldown := 0.0
## IA : ticks passés à portée d'attaque ; elle ne frappe qu'après ai_reaction_ticks
## (temps de réaction humain à l'approche), remis à zéro hors de portée.
@export var ai_reaction_ticks := 12
var ai_range_ticks := 0
var ai_takeoff_x := INF
var ai_step_platform: StaticBody3D
## Mouvement (#5) : composant FighterMotor, nœud enfant « Motor » (M2).
var motor: FighterMotorScript:
    get:
        if _motor == null:
            _motor = get_node_or_null(^"Motor")
            if _motor == null:
                _motor = FighterMotorScript.new()
                _motor.name = "Motor"
                add_child(_motor)
        return _motor
var _motor: FighterMotorScript
## Combat : composant FighterCombat, nœud enfant « Combat » (M3). Ses signaux sont
## relayés sous les mêmes noms ; un coup reçu devient un recul du Motor.
var combat: FighterCombatScript:
    get:
        if _combat == null:
            _combat = get_node_or_null(^"Combat")
            if _combat == null:
                _combat = FighterCombatScript.new()
                _combat.name = "Combat"
                add_child(_combat)
            _combat.attack_started.connect(attack_started.emit)
            _combat.special_started.connect(special_started.emit)
            _combat.defeated.connect(defeated.emit)
            _combat.hit_resolved.connect(_on_hit_resolved)
        return _combat
var _combat: FighterCombatScript
## Proxys historiques (tests, arène, champignon) vers l'état du Combat.
var health: int:
    get: return combat.health
    set(value): combat.health = value
var defeated_state: bool:
    get: return combat.defeated_state
    set(value): combat.defeated_state = value
var stun_time: float:
    get: return combat.stun_time
    set(value): combat.stun_time = value
var attack_cooldown: float:
    get: return combat.attack_cooldown
    set(value): combat.attack_cooldown = value
var attack_windup: float:
    get: return combat.attack_windup
    set(value): combat.attack_windup = value
var attack_pending: bool:
    get: return combat.attack_pending
    set(value): combat.attack_pending = value
var action_state: String:
    get: return combat.action_state
    set(value): combat.action_state = value
var action_time: float:
    get: return combat.action_time
    set(value): combat.action_time = value
## Proxys historiques (tests, champignon) vers l'état du Motor.
var recoil: float:
    get: return motor.recoil
    set(value): motor.recoil = value
var air_jumps_left: int:
    get: return motor.air_jumps_left
    set(value): motor.air_jumps_left = value
var _movement_jump_cut_armed: bool:
    get: return motor.jump_cut_armed
    set(value): motor.jump_cut_armed = value

func _ready() -> void:
    $Body.hide()
    combat.health = stats.max_health
    frost_visual = Node3D.new()
    frost_visual.set_script(preload("res://scripts/frost_visual.gd") if player_controlled else preload("res://scripts/bot_visual.gd"))
    frost_visual.name = "FrostVisual" if player_controlled else "BotVisual"
    add_child(frost_visual)
    # #12 : effets visuels et sonores, à l'écoute des signaux du combat (aucune logique).
    var vfx := CombatVfxScript.new()
    vfx.name = "CombatVfx"
    add_child(vfx)
    if not player_controlled:
        facing = -1.0

func request_attack() -> void:
    combat.request_attack()

## Temporary S1 special (Y): visual placeholder only. Real specials arrive in #10.
func request_special() -> void:
    combat.request_special()

func request_pose(pose: String, duration: float) -> void:
    combat.request_pose(pose, duration)

func receive_hit(damage: int, direction: float) -> void:
    combat.receive_hit(damage, direction)

## Alias conservé : test_bot l'appelle directement.
func _resolve_attack() -> void:
    combat.resolve_attack()

## S2 contract: a landed hit pushes the defender along hit.knockback (S1 hits carry
## direction * the defender's recoil_speed, so the S1 recoil is unchanged).
func _on_hit_resolved(_fighter: Node, hit: RefCounted) -> void:
    if hit.result == FighterCombatScript.CombatTypes.Result.HIT:
        motor.launch_lock_ticks = 0  # a hit ends any dash/launch lock
        motor.apply_recoil(hit.knockback.x)
        if hit.knockback.y != 0.0:
            motor.launch(Vector2(hit.knockback.x, hit.knockback.y), 0)

func reset_fighter() -> void:
    global_position = spawn_position
    velocity = Vector3.ZERO
    move_input = 0.0
    input.release_all()
    combat.reset()
    match_active = true
    ai_jump_cooldown = 0.0
    ai_range_ticks = 0
    ai_takeoff_x = INF
    ai_step_platform = null
    recoil = 0.0
    _movement_reset()
    facing = 1.0 if player_controlled else -1.0
    update_visual(0.0)

func update_visual(delta: float) -> void:
    combat.advance_action(delta)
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
    # A launch (dash special) keeps the facing chosen when it started.
    # The facing is also locked from startup to the end of the active frames (#8).
    if absf(velocity.x) > 0.1 and stun_time <= 0.0 and motor.launch_lock_ticks <= 0 and not combat.is_facing_locked():
        facing = signf(velocity.x)
    if is_instance_valid(frost_visual):
        frost_visual.scale.x = facing
        frost_visual.play_state(animation_state)
        frost_visual.sync_fighter(self)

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
        ai_range_ticks += 1
        if ai_range_ticks >= ai_reaction_ticks:
            input.tap(&"ai", FighterInput.ATTACK)
        return 0.0
    ai_range_ticks = 0
    return signf(gap.x) if absf(gap.x) > 0.4 else 0.0

func _physics_process(delta: float) -> void:
    # Hitstop (S2 contract): the fighter is frozen; latched input edges wait for the
    # first tick after the freeze.
    if combat.hitstop_ticks > 0:
        combat.hitstop_ticks -= 1
        update_visual(0.0)
        return
    ai_jump_cooldown = maxf(ai_jump_cooldown - delta, 0.0)
    combat.tick_timers(delta)
    var can_act := combat.can_act()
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

## COMBAT domain (#6 wiring now, #8 #9 #10 later): délégué au FighterCombat (M3).
func _apply_actions(intent: FighterInput.Frame) -> void:
    combat.apply(intent)

## PHYSICS/MOVEMENT domain (#5): délégué au FighterMotor (M2).
func _apply_movement(intent: FighterInput.Frame, delta: float) -> void:
    motor.tick(intent, delta)

## Called by spring mushrooms (mushroom.gd): a bounce gives the air jump back.
func _movement_restore_air_jumps() -> void:
    motor.on_spring_bounce()

func _movement_reset() -> void:
    motor.reset()
