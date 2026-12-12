extends "res://tools/movement_test_base.gd"
## S1 #5: platform geometry, edges, landings, one-way rules (MOV-07, 08, 12, 13).

func _init() -> void:
    suite_name = "Movement platforms"

func run_suite() -> void:
    test_geometry()
    await test_edges()
    await test_landing_stability()
    await test_rise_through()
    await test_late_fighter()

# 7. Native sizes, no non-uniform scale, unchanged visual layout.
func test_geometry() -> void:
    for platform_name in LAYOUT:
        var platform: StaticBody3D = arena.get_node(platform_name)
        var expected: Array = LAYOUT[platform_name]
        var mesh_node: MeshInstance3D = platform.get_node("Mesh")
        var shape_node: CollisionShape3D = platform.get_node("CollisionShape3D")
        check(platform.global_transform.basis.is_equal_approx(Basis.IDENTITY), platform_name + " must not be scaled")
        check(mesh_node.transform.is_equal_approx(Transform3D.IDENTITY) and shape_node.transform.is_equal_approx(Transform3D.IDENTITY), platform_name + " children must not be scaled")
        check(platform.global_position.is_equal_approx(expected[0]), platform_name + " must keep its position")
        check((mesh_node.mesh as BoxMesh).size.is_equal_approx(expected[1]), platform_name + " mesh must keep its apparent size")
        check((shape_node.shape as BoxShape3D).size.is_equal_approx(expected[1]), platform_name + " collision must match the mesh")
        check(is_equal_approx(OneWayPlatform.box_top(platform), expected[2]), platform_name + " top must come from the native box size")
    for one_way in ["UpperPlatform", "LeftPlatform", "RightPlatform"]:
        check(arena.get_node(one_way).is_in_group(OneWayPlatform.GROUP), one_way + " must be one-way")
    check(not arena.get_node("MainPlatform").is_in_group(OneWayPlatform.GROUP), "Main floor must stay solid")
    for path in ["res://scripts/fighter_3d.gd", "res://scripts/one_way_platform.gd"]:
        check(not FileAccess.get_file_as_string(path).contains("basis.y.length()"), path + " must not derive tops from node scale")
    for shape_name in ["CollisionShape3D", "FootShape"]:
        check(frost.get_node(shape_name).transform.basis.is_equal_approx(Basis.IDENTITY), "Fighter " + shape_name + " must not be scaled")

# 1. MOV-12: edge tolerance on every support, both sides.
func test_edges() -> void:
    for platform_name in LAYOUT:
        var expected: Array = LAYOUT[platform_name]
        var top: float = expected[2]
        var half: float = expected[1].x * 0.5
        for side in [-1.0, 1.0]:
            var edge: float = expected[0].x + side * half
            for d in [-0.2, 0.0, 0.1, 0.2, 0.25]:
                await place(Vector3(edge + side * d, top, 0), 1)
                var worst := 0.0
                var grounded := true
                for i in range(15):
                    await step()
                    worst = maxf(worst, absf(frost.global_position.y - top))
                    grounded = grounded and (i < 2 or frost.is_on_floor())
                check(grounded and worst <= 0.025, "MOV-12 %s edge %+.0f d=%.2f must stay supported (sink %.3f)" % [platform_name, side, d, worst])
            await place(Vector3(edge + side * 0.4, top, 0), 1)
            var lowest := INF
            for i in range(30):
                await step()
                lowest = minf(lowest, frost.global_position.y)
            check(lowest < top - 0.3, "MOV-12 %s edge %+.0f d=0.40 must fall cleanly" % [platform_name, side])

# 2. MOV-08: landing from high and at high fall speed, no tunnelling, jitter or bounce.
func test_landing_stability() -> void:
    for platform_name in LAYOUT:
        var expected: Array = LAYOUT[platform_name]
        var top: float = expected[2]
        var x: float = expected[0].x + (3.0 if platform_name == "MainPlatform" else 0.0)
        for start_speed in [0.0, -16.0, -40.0]:
            clear_input()
            frost.global_position = Vector3(x, top + 8.0, 0)
            frost.velocity = Vector3(0, start_speed, 0)
            var landed := -1
            var lowest := INF
            var min_vy := 0.0
            for i in range(120):
                await step()
                lowest = minf(lowest, frost.global_position.y)
                min_vy = minf(min_vy, frost.velocity.y)
                if landed < 0 and frost.is_on_floor():
                    landed = i
                if landed >= 0 and i >= landed + 5:
                    break
            check(landed >= 0 and lowest >= top - 0.03, "MOV-08 %s v0=%.0f must land without passing through (lowest %.3f)" % [platform_name, start_speed, lowest])
            check(min_vy >= -frost.max_fall_speed - 0.01 or start_speed < -frost.max_fall_speed, "Fall speed must be capped")
            var y_min := INF
            var y_max := -INF
            var stable := true
            for i in range(30):
                await step()
                y_min = minf(y_min, frost.global_position.y)
                y_max = maxf(y_max, frost.global_position.y)
                stable = stable and frost.is_on_floor() and absf(frost.velocity.y) < 0.01
            check(stable and y_max - y_min < 0.001 and absf(y_min - top) <= 0.02, "%s v0=%.0f rest must not jitter or bounce (spread %.4f)" % [platform_name, start_speed, y_max - y_min])
    # The fall speed cap itself.
    await place_air(Vector3(-3.0, 30.0, 0))
    await step(40)
    check(absf(frost.velocity.y + frost.max_fall_speed) < 0.01, "Long fall must reach exactly max_fall_speed")

# 2. MOV-07: rising through every one-way platform never stops the ascent.
func test_rise_through() -> void:
    for platform_name in ["LeftPlatform", "RightPlatform"]:
        var expected: Array = LAYOUT[platform_name]
        var top: float = expected[2]
        await place(Vector3(expected[0].x, 0.5, 0))
        frost.input.tap(SRC, FighterInput.JUMP)
        var previous_vy := INF
        var smooth := true
        var passed := false
        for i in range(70):
            await step()
            var vy: float = frost.velocity.y
            if previous_vy != INF and previous_vy > 0.0:
                smooth = smooth and absf(previous_vy - frost.gravity * DT - vy) < 0.01
            previous_vy = vy
            passed = passed or frost.global_position.y > top + 0.05
        check(smooth and passed, "MOV-07 rising through %s must not be blocked" % platform_name)
        check(frost.is_on_floor() and absf(frost.global_position.y - top) <= 0.02, "MOV-07 must then land on %s" % platform_name)

# PH9/PH10: a fighter added after the platforms' _ready still uses one-way rules.
func test_late_fighter() -> void:
    var late: CharacterBody3D = load("res://scenes/fighter_3d.tscn").instantiate()
    late.ai_enabled = false
    late.position = Vector3(5.5, 0.6, 0)
    late.spawn_position = late.position
    arena.add_child(late)
    await step(20)
    late.input.tap(SRC, FighterInput.JUMP)
    await step(80)
    check(late.is_on_floor() and absf(late.global_position.y - 2.0) <= 0.02, "Late fighter must jump through and land on RightPlatform")
    late.queue_free()
    await step()
