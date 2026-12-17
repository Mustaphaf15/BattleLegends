extends SceneTree
## TouchUiBridge : un bouton dont l'appui retire son propre écran de l'arbre (cas réel :
## toucher SURVIVAL change de scène) ne doit produire aucune erreur.
## Régression vue en conteneur Android le 2026-12-17 :
## « SCRIPT ERROR: Cannot call method 'set_input_as_handled' on a null value »
## (TouchUiBridge._input), car get_viewport() est nul une fois le nœud sorti de l'arbre.
## tools/run_tests.sh échoue sur toute ligne « ERROR: » : la sortie du test le prouve.

const TestHelpers = preload("res://tools/lib/test_helpers.gd")

var t: TestHelpers
var pressed_count := 0

func _initialize() -> void:
    call_deferred("run_tests")

func run_tests() -> void:
    t = TestHelpers.new(self, "Touch UI bridge")
    var screen := Control.new()
    screen.set_anchors_preset(Control.PRESET_FULL_RECT)
    root.add_child(screen)
    var button := Button.new()
    button.position = Vector2(100, 100)
    button.size = Vector2(200, 100)
    screen.add_child(button)
    var bridge := TouchUiBridge.attach(button)
    # Comme ModeSelect.choose_mode → change_scene_to_file : l'écran quitte l'arbre.
    button.pressed.connect(func() -> void:
        pressed_count += 1
        root.remove_child(screen))
    await process_frame
    var center := button.get_global_rect().get_center()
    for pressed in [true, false]:
        var touch := InputEventScreenTouch.new()
        touch.index = 1
        touch.position = center
        touch.pressed = pressed
        # Le chemin réel : Node._input → handle_input_event → set_input_as_handled.
        # (Window.push_input n'achemine pas les touchers en headless.)
        bridge._input(touch)
        await process_frame
    t.check(pressed_count == 1, "A finger-1 tap fires the button once (%d)" % pressed_count)
    t.check(not screen.is_inside_tree(), "The button's screen left the tree during the tap")
    t.check(not bridge.is_inside_tree(), "The bridge left with it, without a null viewport error")
    screen.free()
    t.finish()
