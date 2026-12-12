extends SceneTree
## Script de MESURE de l'audit S0 (#2). Hors suite : run_tests.sh ne lance que tools/test_*.gd.
## Usage : $GODOT_BIN --headless --path . --script tools/measure_s0_physics.gd

var arena: Node3D
var frost: CharacterBody3D
var bot: CharacterBody3D

func _initialize() -> void:
    call_deferred("run")

func frames(n: int) -> void:
    for i in range(n):
        await physics_frame

func place(pos: Vector3, vel := Vector3.ZERO) -> void:
    frost.global_position = pos
    frost.velocity = vel
    frost.move_input = 0.0
    frost.jump_requested = false

func run() -> void:
    arena = load("res://scenes/arena_3d.tscn").instantiate()
    root.add_child(arena)
    frost = arena.get_node("Frost")
    bot = arena.get_node("Bot")
    bot.ai_enabled = false
    bot.set_physics_process(false)
    bot.global_position = Vector3(0, -20, 0)
    frost.opponent = null
    await frames(30)

    # 0. Ordre de traitement physique (ordre de l'arbre).
    var order: Array[String] = []
    for child in arena.get_children():
        if child.has_method("_physics_process") or child.get_script() != null:
            order.append(child.name)
    print("M0 ordre enfants avec script: ", order)

    # 1. Hauteur max de saut depuis le sol.
    place(Vector3(0, 0.5, 0))
    await frames(10)
    var ground_y := frost.global_position.y
    frost.jump_requested = true
    var apex := ground_y
    for i in range(70):
        await physics_frame
        apex = maxf(apex, frost.global_position.y)
    print("M1 sol pieds=%.3f apex pieds=%.3f hauteur=%.3f theorique=%.3f" % [ground_y, apex, apex - ground_y, frost.jump_speed * frost.jump_speed / (2.0 * frost.gravity)])
    print("M1 sommets: Main=%.2f Left/Right=%.2f Upper=%.2f" % [0.5, 1.8 + 0.2, 3.0 + 0.25])

    # 2. Saut vertical depuis le sol sous UpperPlatform : atteint-il le dessus ?
    place(Vector3(0, 0.5, 0))
    await frames(10)
    frost.jump_requested = true
    await frames(90)
    print("M2 saut sous Upper depuis sol: y final=%.3f on_floor=%s (Upper top 3.25)" % [frost.global_position.y, frost.is_on_floor()])

    # 3. Saut depuis LeftPlatform vers UpperPlatform en allant a droite.
    place(Vector3(-4.6, 2.05, 0))
    await frames(10)
    frost.jump_requested = true
    frost.move_input = 1.0
    var landed_upper := false
    for i in range(90):
        await physics_frame
        if frost.global_position.x > -2.2:
            frost.move_input = 0.0
        if frost.is_on_floor() and absf(frost.global_position.y - 3.25) < 0.1:
            landed_upper = true
    print("M3 Left->Upper: atterri sur Upper=%s pos=%s" % [landed_upper, frost.global_position])

    # 4. Chutes rapides sur une plateforme one-way (LeftPlatform top 2.0).
    for speed in [-10.0, -20.0, -24.0, -30.0, -40.0, -60.0]:
        place(Vector3(-5.5, 3.0, 0), Vector3(0, speed, 0))
        await frames(40)
        print("M4 chute v0=%.0f (%.2f u/frame) -> y=%.3f on_floor=%s (%s)" % [speed, -speed / 60.0, frost.global_position.y, frost.is_on_floor(), "ATTERRI" if absf(frost.global_position.y - 2.0) < 0.1 else "TRAVERSE"])

    # 5. Pieds legerement sous le sommet (fenetre top-0.08..top) a vitesse nulle.
    for depth in [0.02, 0.06, 0.1, 0.2]:
        place(Vector3(-5.5, 2.0 - depth, 0))
        await frames(30)
        print("M5 pieds a top-%.2f v=0 -> y=%.3f on_floor=%s" % [depth, frost.global_position.y, frost.is_on_floor()])

    # 6. Bords : capsule a moitie dans le vide, sans input.
    for overhang in [0.1, 0.3, 0.45]:
        place(Vector3(9.0 + overhang, 0.52, 0))
        await frames(60)
        print("M6 MainPlatform bord+%.2f -> x=%.3f y=%.3f on_floor=%s" % [overhang, frost.global_position.x, frost.global_position.y, frost.is_on_floor()])
        place(Vector3(-4.0 + overhang, 2.02, 0))
        await frames(60)
        print("M6 LeftPlatform bord+%.2f -> x=%.3f y=%.3f on_floor=%s" % [overhang, frost.global_position.x, frost.global_position.y, frost.is_on_floor()])

    # 7. Jump buffer : saut demande 3 frames avant l'atterrissage.
    place(Vector3(0, 1.5, 0))
    var buffered := false
    var asked := false
    for i in range(60):
        await physics_frame
        if not asked and frost.velocity.y < 0.0 and frost.global_position.y < 0.5 + 0.25:
            frost.jump_requested = true
            asked = true
        if asked and frost.velocity.y > 5.0:
            buffered = true
    print("M7 jump buffer (appui ~3 frames avant sol): saut execute=%s" % buffered)

    # 8. Coyote time : appui 3 frames apres avoir quitte le bord de LeftPlatform.
    place(Vector3(-4.5, 2.02, 0))
    await frames(10)
    frost.move_input = 1.0
    var left_floor_frame := -1
    var coyote := false
    for i in range(60):
        await physics_frame
        if left_floor_frame < 0 and not frost.is_on_floor():
            left_floor_frame = i
        if left_floor_frame >= 0 and i == left_floor_frame + 3:
            frost.jump_requested = true
        if left_floor_frame >= 0 and frost.velocity.y > 5.0:
            coyote = true
    frost.move_input = 0.0
    print("M8 coyote (appui 3 frames apres le bord): saut execute=%s" % coyote)

    # 9. Double saut : second appui en l'air.
    place(Vector3(0, 0.5, 0))
    await frames(10)
    frost.jump_requested = true
    await frames(15)
    var vy_before := frost.velocity.y
    frost.jump_requested = true
    await frames(1)
    print("M9 double saut: vy avant=%.2f apres=%.2f (double saut=%s)" % [vy_before, frost.velocity.y, frost.velocity.y > vy_before + 1.0])

    # 10. Descente volontaire : aucune entree ne permet de traverser vers le bas.
    print("M10 descente volontaire: aucune action 'drop' dans fighter_3d.gd / one_way_platform.gd")

    # 11. Echelle globale des collisions.
    for name in ["MainPlatform", "UpperPlatform", "LeftPlatform", "RightPlatform"]:
        var shape: CollisionShape3D = arena.get_node(name + "/CollisionShape3D")
        print("M11 %s scale globale collision=%s" % [name, shape.global_transform.basis.get_scale()])

    # 12. Champignon : chute depuis differentes hauteurs.
    var mushroom = arena.get_node("Forest/MushroomLeft")
    for h in [0.5, 2.0, 4.0, 8.0]:
        mushroom.last_bounce.clear()
        mushroom.occupants.clear()
        var before: int = mushroom.bounce_count
        place(Vector3(-9.8, -0.2 + h, 0))
        var max_up := 0.0
        for i in range(90):
            await physics_frame
            max_up = maxf(max_up, frost.velocity.y)
        print("M12 champignon chute h=%.1f -> rebonds=%d vy max=%.2f" % [h, mushroom.bounce_count - before, max_up])
    # Bord du chapeau (x decale).
    for dx in [0.5, 0.8, 1.0]:
        mushroom.last_bounce.clear()
        mushroom.occupants.clear()
        var before2: int = mushroom.bounce_count
        place(Vector3(-9.8 + dx, 2.0, 0))
        await frames(60)
        print("M12 champignon decale dx=%.1f -> rebonds=%d y=%.2f" % [dx, mushroom.bounce_count - before2, frost.global_position.y])

    # 13. Marche volontaire vers le champignon gauche depuis le sol.
    mushroom.last_bounce.clear()
    mushroom.occupants.clear()
    var before3: int = mushroom.bounce_count
    place(Vector3(-7.5, 0.52, 0))
    await frames(5)
    frost.move_input = -1.0
    var min_x := 0.0
    for i in range(50):
        await physics_frame
        min_x = minf(min_x, frost.global_position.x)
        if frost.global_position.x < -9.8:
            frost.move_input = 0.0
    frost.move_input = 0.0
    print("M13 marche vers champignon: rebonds=%d x min=%.2f y=%.2f" % [mushroom.bounce_count - before3, min_x, frost.global_position.y])

    arena.free()
    print("Mesures S0 terminees")
    quit(0)
