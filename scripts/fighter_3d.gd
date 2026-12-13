extends CharacterBody3D

const FighterInput = preload("res://scripts/input/fighter_input.gd")
const FighterStatsScript = preload("res://scripts/fighter/fighter_stats.gd")
const FighterMotorScript = preload("res://scripts/fighter/fighter_motor.gd")
const FighterCombatScript = preload("res://scripts/fighter/fighter_combat.gd")
const CombatVfxScript = preload("res://scripts/vfx/combat_vfx.gd")
const FighterAIScript = preload("res://scripts/ai/fighter_ai.gd")

signal attack_started(fighter)
signal special_started(fighter)
signal defeated(fighter)

## Physical fighters share the X/Y combat plane and animation API.
@export var player_controlled := true
## IA (#15) : composant FighterAI, nœud enfant « AI » (scripts/ai/fighter_ai.gd), actif
## si `player_controlled` est faux. Elle n'écrit que dans `input`, sous la source &"ai".
@export var ai_enabled := true
## Niveau (data/ai/easy|normal|hard.tres) ; vide = IA historique (S3). Voir AI_LEVELS.md.
@export var ai_profile: Resource:
    set(value):
        ai_profile = value
        if _ai != null:
            _ai.configure(ai_profile, training)
## Mannequin d'entraînement (data/ai/training_*.tres) ; vide = combat. Voir AI_TRAINING.md.
@export var training: Resource:
    set(value):
        training = value
        if _ai != null:
            _ai.configure(ai_profile, training)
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
## Proxy historique (test_fairness) : temps de réaction du profil de l'IA, en ticks.
var ai_reaction_ticks: int:
    get: return ai.profile.reaction_ticks
    set(value): ai.profile.reaction_ticks = value
var ai: FighterAIScript:
    get:
        if _ai == null:
            _ai = FighterAIScript.new()
            _ai.name = "AI"
            add_child(_ai)
            _ai.configure(ai_profile, training)
        return _ai
var _ai: FighterAIScript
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
        ai.reset()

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
    if _ai != null:
        _ai.reset()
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

func _physics_process(delta: float) -> void:
    # Hitstop (S2 contract): the fighter is frozen; latched input edges wait for the
    # first tick after the freeze.
    if combat.hitstop_ticks > 0:
        combat.hitstop_ticks -= 1
        update_visual(0.0)
        return
    combat.tick_timers(delta)
    var can_act := combat.can_act()
    if not player_controlled:
        # The AI is just another input source: it writes intents, then they are consumed.
        ai.think(can_act)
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
