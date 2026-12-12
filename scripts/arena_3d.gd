extends Node3D

const FighterInput = preload("res://scripts/input/fighter_input.gd")
const KeyboardInputSource = preload("res://scripts/input/keyboard_input_source.gd")

## Arena coordinates baseline rounds; formal modes arrive in task08.
@onready var player = $Frost
@onready var bot = $Bot
var match_finished := false

func _ready() -> void:
    player.opponent = bot
    bot.opponent = player
    player.defeated.connect(_on_defeated)
    bot.defeated.connect(_on_defeated)
    $Interface/ReferenceButton.pressed.connect(_open_reference)
    var keyboard := KeyboardInputSource.new()
    keyboard.name = "KeyboardInput"
    keyboard.target = player.input
    add_child(keyboard)
    # Provisional touch buttons, routed through the S1 input contract (one source id
    # per control). The real multitouch controls replace them in #6.
    var touch: FighterInput = player.input
    $Interface/Left.button_down.connect(func() -> void: touch.set_axis(&"touch_left", Vector2.LEFT))
    $Interface/Left.button_up.connect(func() -> void: touch.set_axis(&"touch_left", Vector2.ZERO))
    $Interface/Right.button_down.connect(func() -> void: touch.set_axis(&"touch_right", Vector2.RIGHT))
    $Interface/Right.button_up.connect(func() -> void: touch.set_axis(&"touch_right", Vector2.ZERO))
    $Interface/Attack.button_down.connect(func() -> void: touch.press(&"touch_attack", FighterInput.ATTACK))
    $Interface/Attack.button_up.connect(func() -> void: touch.release(&"touch_attack", FighterInput.ATTACK))
    $Interface/Jump.button_down.connect(func() -> void: touch.press(&"touch_jump", FighterInput.JUMP))
    $Interface/Jump.button_up.connect(func() -> void: touch.release(&"touch_jump", FighterInput.JUMP))
    $Interface/Replay.pressed.connect(restart_match)

func _process(_delta: float) -> void:
    $Interface/PlayerHealth.value = player.health
    $Interface/BotHealth.value = bot.health

func _on_defeated(fighter) -> void:
    if match_finished:
        return
    match_finished = true
    player.match_active = false
    bot.match_active = false
    player.attack_pending = false
    bot.attack_pending = false
    $Interface/MatchMessage.text = "VICTOIRE !" if fighter == bot else "DÉFAITE !"
    $Interface/Replay.show()

func restart_match() -> void:
    match_finished = false
    player.reset_fighter()
    bot.reset_fighter()
    $Interface/MatchMessage.text = "FROST VS CINDER WARDEN"
    $Interface/Replay.hide()

func _notification(what: int) -> void:
    if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
        if is_instance_valid(player):
            player.move_input = 0.0
            player.input.release_all()

func _open_reference() -> void:
    get_tree().change_scene_to_file("res://scenes/arena.tscn")
