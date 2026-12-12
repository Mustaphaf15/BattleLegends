extends SceneTree

## Contract checks between docs/design/COMBAT_SPEC.md and the active 3D arena.
## Only structural invariants that hold on main are asserted; tuning values
## (speeds, damage, cooldowns) are intentionally not frozen here.

const SAFETY_MARGIN := 0.1
var failures := 0

func check(condition: bool, description: String) -> void:
    if not condition:
        failures += 1
        push_error(description)

func _initialize() -> void:
    call_deferred("run_tests")

func platform_bounds(platform: StaticBody3D) -> Dictionary:
    var shape_node := platform.get_node("CollisionShape3D") as CollisionShape3D
    var box := shape_node.shape as BoxShape3D
    var scale := platform.global_transform.basis.get_scale()
    var half := box.size * scale * 0.5
    var center := platform.global_position
    return {"top": center.y + half.y, "bottom": center.y - half.y, "left": center.x - half.x, "right": center.x + half.x}

func run_tests() -> void:
    check(Engine.physics_ticks_per_second == 60, "Spec frames assume 60 physics ticks per second")
    var arena = load("res://scenes/arena_3d.tscn").instantiate()
    arena.get_node("Bot").ai_enabled = false
    root.add_child(arena)
    var frost = arena.get_node("Frost")
    var shape_node: CollisionShape3D = frost.get_node("CollisionShape3D")
    var capsule := shape_node.shape as CapsuleShape3D
    check(capsule != null and is_equal_approx(shape_node.position.y - capsule.height * 0.5, 0.0), "Fighter origin must be at the feet (spec convention)")
    var jump_height: float = frost.jump_speed * frost.jump_speed / (2.0 * frost.gravity)
    var rise_time: float = frost.jump_speed / frost.gravity
    # Reachability: breadth-first search from the solid main floor using one jump.
    var main := platform_bounds(arena.get_node("MainPlatform"))
    var one_way: Array = []
    for node in arena.get_children():
        if node is StaticBody3D and node.get_script() == preload("res://scripts/one_way_platform.gd"):
            one_way.append(node)
    check(one_way.size() >= 3, "Arena must expose the three one-way platforms described in the spec")
    var reached: Array = [main]
    var pending: Array = one_way.duplicate()
    var progress := true
    while progress:
        progress = false
        for platform in pending.duplicate():
            var target := platform_bounds(platform)
            for source in reached:
                var rise: float = target["top"] - source["top"]
                if rise <= 0.0 or rise >= jump_height - SAFETY_MARGIN:
                    continue
                var fall_time := sqrt(2.0 * (jump_height - rise) / frost.gravity)
                var reach: float = frost.move_speed * (rise_time + fall_time)
                var gap := maxf(0.0, maxf(target["left"] - source["right"], source["left"] - target["right"]))
                if gap <= reach:
                    reached.append(target)
                    pending.erase(platform)
                    progress = true
                    break
    for platform in pending:
        check(false, "One-way platform unreachable with a single jump chain: " + platform.name)
    # Spring mushrooms must send a fighter back above the main floor.
    for mushroom in arena.get_node("Forest").get_children():
        if mushroom.get_script() == preload("res://scripts/mushroom.gd"):
            var spring_top: float = mushroom.global_position.y + 0.6 + 0.09
            check(spring_top + mushroom.bounce_speed * mushroom.bounce_speed / (2.0 * frost.gravity) > main["top"] + 1.0, "Mushroom bounce must clear the main floor")
    # Dynamic check: jump from the floor through the left platform and land on it.
    for frame in range(30):
        await physics_frame
    var left := platform_bounds(arena.get_node("LeftPlatform"))
    frost.global_position = Vector3((left["left"] + left["right"]) * 0.5, main["top"] + 0.05, 0.0)
    frost.velocity = Vector3.ZERO
    for frame in range(10):
        await physics_frame
    check(frost.is_on_floor(), "Fighter must stand on the main floor under the left platform")
    frost.jump_requested = true
    var peak: float = frost.global_position.y
    for frame in range(90):
        await physics_frame
        peak = maxf(peak, frost.global_position.y)
    check(peak > left["top"], "Jump must pass through the one-way platform from below")
    check(frost.is_on_floor() and absf(frost.global_position.y - left["top"]) < 0.1, "Fighter must land on the one-way platform after rising through it")
    print("Spec contract: jump_height=%.3f m, platforms reached=%d/%d, measured peak=%.3f" % [jump_height, reached.size() - 1, one_way.size(), peak])
    arena.free()
    print("Spec contract tests: ", "PASS" if failures == 0 else "FAIL", " (", failures, " failures)")
    quit(0 if failures == 0 else 1)
