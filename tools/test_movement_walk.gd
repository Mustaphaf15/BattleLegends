extends "res://tools/movement_test_base.gd"
## S1 #5: no unjustified fall while walking back and forth on every support (MOV-13).
## 400 ticks per support (>= 3 round trips on the widest one-way platform) keep the
## suite under run_tests.sh's 60 s budget (physics runs in real time headless).

func _init() -> void:
    suite_name = "Movement walk"

func run_suite() -> void:
    await test_walk_no_unjustified_fall()

# 1. MOV-13: 400 ticks of walking back and forth without A.
func test_walk_no_unjustified_fall() -> void:
    for platform_name in LAYOUT:
        var expected: Array = LAYOUT[platform_name]
        var top: float = expected[2]
        var center: float = expected[0].x
        var half: float = expected[1].x * 0.5
        await place(Vector3(center, top, 0))
        var direction := 1.0
        var ok := true
        for i in range(400):
            var x: float = frost.global_position.x
            if (x - center) * direction > half + 0.05:
                direction = -direction
            frost.input.set_axis(SRC, Vector2(direction, 0))
            await step()
            if absf(frost.global_position.x - center) <= half + 0.25:
                ok = ok and frost.global_position.y >= top - 0.02
        frost.input.set_axis(SRC, Vector2.ZERO)
        check(ok, "MOV-13 walking on %s must never drop under its top" % platform_name)
