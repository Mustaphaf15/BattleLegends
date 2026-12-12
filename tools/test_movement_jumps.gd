extends "res://tools/movement_test_base.gd"
## S1 #5: jump, double jump, coyote, buffer, short hop (MOV-01..05, 15).

func _init() -> void:
    suite_name = "Movement jumps"

func run_suite() -> void:
    await test_jump_height()
    await test_double_jump()
    await test_air_jump_reset()
    await test_coyote()
    await test_buffer()
    await test_variable_jump()

# MOV-01: single jump height.
func test_jump_height() -> void:
    await place(Vector3(-3.0, 0.5, 0))
    var ground: float = frost.global_position.y
    var apex := ground
    frost.input.tap(SRC, FighterInput.JUMP)
    for i in range(70):
        await step()
        apex = maxf(apex, frost.global_position.y)
    var theory: float = frost.jump_speed * frost.jump_speed / (2.0 * frost.gravity)
    print("MOV-01 jump height %.3f (theory %.3f)" % [apex - ground, theory])
    check(absf(apex - ground - theory) <= 0.12, "MOV-01 single jump height must match v²/2g")

# 3. MOV-04: exactly one air jump with double_jump_speed.
func test_double_jump() -> void:
    await place(Vector3(-3.0, 0.5, 0))
    frost.input.tap(SRC, FighterInput.JUMP)
    await step(25)
    check(not frost.is_on_floor() and frost.air_jumps_left == 1, "Air jump must be available after a ground jump")
    frost.input.tap(SRC, FighterInput.JUMP)
    await step()
    check(absf(frost.velocity.y - (frost.double_jump_speed - frost.gravity * DT)) < 0.01, "MOV-04 air jump must set vy = double_jump_speed")
    check(frost.air_jumps_left == 0, "Air jump must be spent")
    await step(5)
    var vy_before: float = frost.velocity.y
    frost.input.tap(SRC, FighterInput.JUMP)
    await step(2)
    check(frost.velocity.y < vy_before, "MOV-04 third press must be ignored")

# 3. MOV-05: air jump given back by landing and by a mushroom bounce.
func test_air_jump_reset() -> void:
    await place(Vector3(-3.0, 0.5, 0))
    for attempt in range(2):
        frost.input.tap(SRC, FighterInput.JUMP)
        await step(20)
        frost.input.tap(SRC, FighterInput.JUMP)
        await step()
        check(frost.air_jumps_left == 0 and frost.velocity.y > 8.0, "Double jump %d must fire (vy %.2f, air %d)" % [attempt, frost.velocity.y, frost.air_jumps_left])
        await until_landed()
        check(frost.is_on_floor() and frost.air_jumps_left == 1, "MOV-05 landing must restore the air jump")
    var mushroom = arena.get_node("Forest/MushroomLeft")
    await place_air(Vector3(-9.8, 4.5, 0))
    frost.input.tap(SRC, FighterInput.JUMP)
    await step(2)
    check(frost.air_jumps_left == 0, "Air jump spent before the mushroom")
    var bounces: int = mushroom.bounce_count
    var restored := false
    for i in range(120):
        await step()
        if mushroom.bounce_count > bounces:
            restored = frost.air_jumps_left == 1
            break
    check(restored, "MOV-05 mushroom bounce must restore the air jump")
    await step(5)
    frost.input.tap(SRC, FighterInput.JUMP)
    await step()
    check(frost.air_jumps_left == 0 and absf(frost.velocity.y - (frost.double_jump_speed - frost.gravity * DT)) < 0.01, "Restored air jump must be usable after a bounce")
    await place(Vector3(-3.0, 0.5, 0))

## Walks off LeftPlatform's inner edge and presses A at air tick k.
## Returns true when the press was a coyote (ground) jump.
func coyote_attempt(k: int) -> bool:
    await place(Vector3(-4.6, 2.0, 0))
    frost.input.set_axis(SRC, Vector2(1, 0))
    var air_tick := 0
    var result := false
    for i in range(60):
        await step()
        if air_tick == 0 and not frost.is_on_floor():
            air_tick = 1
        elif air_tick > 0:
            air_tick += 1
        if air_tick == k:
            frost.input.tap(SRC, FighterInput.JUMP)
            await step()
            result = frost.air_jumps_left == 1 and frost.velocity.y > frost.jump_speed - frost.gravity * DT - 0.01
            break
    frost.input.set_axis(SRC, Vector2.ZERO)
    await step(2)
    return result

# 4. MOV-02: coyote time.
func test_coyote() -> void:
    for k in range(1, frost.coyote_ticks + 2):
        var accepted: bool = await coyote_attempt(k)
        check(accepted == (k <= frost.coyote_ticks), "MOV-02 coyote at air tick %d must be %s" % [k, "accepted" if k <= frost.coyote_ticks else "refused"])

## Falls on Main with no air jump left; presses A k ticks before the landing tick.
## k < 0: reference run, returns the landing tick. Otherwise returns 1 if it jumped.
func buffer_attempt(k: int, landing_tick: int) -> int:
    await place_air(Vector3(-3.0, 3.5, 0))
    frost.input.tap(SRC, FighterInput.JUMP)
    await step()
    check(frost.air_jumps_left == 0, "Buffer fixture must spend the air jump first")
    for i in range(1, 120):
        await step()
        if k < 0:
            if frost.is_on_floor():
                return i
        else:
            if i == landing_tick - k:
                frost.input.tap(SRC, FighterInput.JUMP)
            if i == landing_tick + 1:
                var jumped := frost.velocity.y > 5.0
                await step(2)
                return 1 if jumped else 0
    return -1

# 4. MOV-03: jump buffer.
func test_buffer() -> void:
    var landing: int = await buffer_attempt(-1, 0)
    check(landing > 0, "Buffer reference fall must land")
    for k in range(1, frost.jump_buffer_ticks + 2):
        var jumped: int = await buffer_attempt(k, landing)
        check((jumped == 1) == (k <= frost.jump_buffer_ticks), "MOV-03 buffer %d ticks before landing must be %s" % [k, "kept" if k <= frost.jump_buffer_ticks else "dropped"])

func jump_peak(hold_ticks: int) -> float:
    await place(Vector3(-3.0, 0.5, 0))
    var ground: float = frost.global_position.y
    var apex := ground
    if hold_ticks == 0:
        frost.input.tap(SRC, FighterInput.JUMP)
    else:
        frost.input.press(SRC, FighterInput.JUMP)
    for i in range(80):
        await step()
        if i == hold_ticks:
            frost.input.release(SRC, FighterInput.JUMP)
        apex = maxf(apex, frost.global_position.y)
        if i > hold_ticks and frost.velocity.y < 0.0:
            break
    return apex - ground

# 8. MOV-15: short hop on early release; held or tapped jumps stay full.
func test_variable_jump() -> void:
    var full: float = await jump_peak(45)
    var tapped: float = await jump_peak(0)
    var short: float = await jump_peak(1)
    print("MOV-15 jump peak held=%.3f tap=%.3f released-at-tick-1=%.3f" % [full, tapped, short])
    check(absf(full - tapped) < 0.01, "Same-tick tap (AI/legacy) must keep the full jump")
    check(absf(short - 0.6) <= 0.1, "MOV-15 early release must give a short hop of about 0.6 m (got %.3f)" % short)
    # A stun during the ascent ends variable-jump control (no stale armed cut).
    await place(Vector3(-3.0, 0.5, 0))
    frost.input.press(SRC, FighterInput.JUMP)
    await step()
    frost.stun_time = 0.1
    await step()
    frost.input.release(SRC, FighterInput.JUMP)
    await step()
    check(not frost._movement_jump_cut_armed, "A stun must disarm the short-hop cut")
    frost.stun_time = 0.0
    var medium: float = await jump_peak(12)
    check(medium > short + 0.2 and medium < full - 0.2, "Release time must modulate the jump height")
