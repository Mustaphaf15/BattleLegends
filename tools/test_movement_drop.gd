extends "res://tools/movement_test_base.gd"
## S1 #5: down+A drop-through (MOV-09..11) and floor -> UpperPlatform with the
## double jump (MOV-06, owner decision).

func _init() -> void:
    suite_name = "Movement drop and reach"

func run_suite() -> void:
    await test_drop_through()
    await test_upper_from_ground()

# 5. MOV-09/10/11: down + A drops through one-way platforms only.
func test_drop_through() -> void:
    for platform_name in ["LeftPlatform", "RightPlatform", "UpperPlatform"]:
        var expected: Array = LAYOUT[platform_name]
        var top: float = expected[2]
        var bottom: float = top - expected[1].y
        await place(Vector3(expected[0].x, top, 0))
        frost.input.set_axis(SRC, Vector2(0, -1))
        await step()
        check(frost.is_on_floor() and absf(frost.global_position.y - top) < 0.02, "Down alone must not drop through %s" % platform_name)
        frost.input.tap(SRC, FighterInput.JUMP)
        var under_at := -1
        var rose := false
        for i in range(1, 30):
            await step()
            rose = rose or frost.velocity.y > 0.0
            if under_at < 0 and frost.global_position.y < bottom:
                under_at = i
        check(under_at > 0 and under_at <= frost.drop_through_ticks, "MOV-09 down+A must pass under %s within %d ticks (got %d)" % [platform_name, frost.drop_through_ticks, under_at])
        check(not rose and frost.air_jumps_left == 1, "MOV-09 drop must not jump and must keep the air jump")
        frost.input.set_axis(SRC, Vector2.ZERO)
        await until_landed()
        check(frost.is_on_floor() and absf(frost.global_position.y - 0.5) < 0.02, "Drop from %s must reach the floor below" % platform_name)
    # MOV-10: down + A on the solid floor is a normal jump.
    await place(Vector3(-3.0, 0.5, 0))
    frost.input.set_axis(SRC, Vector2(0, -1))
    frost.input.tap(SRC, FighterInput.JUMP)
    await step()
    check(frost.velocity.y > 9.0, "MOV-10 down+A on Main must jump")
    frost.input.set_axis(SRC, Vector2.ZERO)
    # MOV-11: shallow down (above the threshold) + A on a one-way is a normal jump.
    await place(Vector3(-5.5, 2.0, 0))
    frost.input.set_axis(SRC, Vector2(0, -0.4))
    frost.input.tap(SRC, FighterInput.JUMP)
    await step()
    check(frost.velocity.y > 9.0, "MOV-11 y=-0.4 + A must jump, not drop")
    frost.input.set_axis(SRC, Vector2.ZERO)
    await until_landed()
    check(frost.is_on_floor() and absf(frost.global_position.y - 2.0) < 0.02, "MOV-11 jump must land back on LeftPlatform")

# 6. MOV-06: UpperPlatform reachable from the floor with the double jump only.
func test_upper_from_ground() -> void:
    var single: float = frost.jump_speed * frost.jump_speed / (2.0 * frost.gravity)
    var double: float = frost.double_jump_speed * frost.double_jump_speed / (2.0 * frost.gravity)
    var rise: float = LAYOUT["UpperPlatform"][2] - LAYOUT["MainPlatform"][2]
    check(single < rise and single + double > rise + 0.5, "Design invariant: floor->Upper needs the double jump, with margin")
    await place(Vector3(0, 0.5, 0))
    frost.input.tap(SRC, FighterInput.JUMP)
    await until_landed()
    check(frost.is_on_floor() and absf(frost.global_position.y - 0.5) < 0.02, "A single jump must not reach UpperPlatform")
    for x in [-1.5, 0.0, 1.5]:
        await place(Vector3(x, 0.5, 0))
        frost.input.tap(SRC, FighterInput.JUMP)
        await step(2)
        while frost.velocity.y > 0.0:
            await step()
        frost.input.tap(SRC, FighterInput.JUMP)
        await until_landed()
        check(frost.is_on_floor() and absf(frost.global_position.y - 3.25) <= 0.02, "MOV-06 floor -> Upper with double jump from x=%.1f" % x)
