extends SceneTree
## #12 — Animations procédurales, VFX et SFX de combat.
## 1. Synchronisation pose / frames : pour chaque coup (X1, X2, X3, Haut, Bas, aérien)
##    de Frost et de Cinder, et pour un spécial, la pose « frappe » est affichée
##    EXACTEMENT pendant les ticks actifs (ni avant, ni après), l'anticipation pendant la
##    startup, le retour pendant la recovery ; le coup touche sur un tick « frappe » et
##    la pose reste figée pendant le hitstop.
## 2. VFX et SFX par résultat : HIT (étincelle couleur de l'attaquant, taille selon les
##    dégâts, son léger/lourd, recul, tremblement pendant le hitstop), BLOCKED (bouclier,
##    son de garde), PARRIED (anneau, flash, son de parade, tremblement de caméra),
##    ARMORED/IGNORED, KO ; tremblement caméra sur X3, borné et désactivable.
## 3. Budget : jamais plus de 3 émetteurs actifs (2 en effets réduits, avec moitié moins
##    de particules) ; aucun effet visible au repos ; material_overlay non utilisé.
## 4. Saut / atterrissage : sons, poussière, squash & stretch. Banque de sons et bus SFX.

const TestHelpers = preload("res://tools/lib/test_helpers.gd")
const FighterInput = preload("res://scripts/input/fighter_input.gd")
const CombatTypes = preload("res://scripts/combat/combat_types.gd")
const AttackData = preload("res://scripts/combat/attack_data.gd")
const HitInfo = preload("res://scripts/combat/hit_info.gd")
const CombatVfxScript = preload("res://scripts/vfx/combat_vfx.gd")
const CameraShake = preload("res://scripts/vfx/camera_shake.gd")
const SfxBank = preload("res://scripts/audio/sfx_bank.gd")
const FighterCombat = preload("res://scripts/fighter/fighter_combat.gd")
const R := CombatTypes.Result
const SRC := &"test_vfx"

var t: TestHelpers
var stage: Node3D
var camera: Camera3D
var a: CharacterBody3D
var b: CharacterBody3D

func _initialize() -> void:
    call_deferred("run_tests")

func run_tests() -> void:
    t = TestHelpers.new(self, "Combat VFX")
    CombatVfxScript.set_reduced_effects(false)
    test_sfx_bank()
    build_stage()
    t.check(await t.settle(a) and await t.settle(b), "Both fighters must land")
    await t.ticks(40)  # la poussière de l'atterrissage initial retombe
    test_rest_state()
    for id in [&"frost", &"cinder_warden"]:
        await test_pose_sync(id)
    await test_special_sync()
    await test_strike_on_contact()
    await test_hit_effects()
    await test_block_effects()
    await test_parry_effects()
    await test_x3_shake()
    await test_emitter_budget()
    await test_reduced_effects()
    await test_jump_and_landing()
    await test_ko()
    t.free_node(stage)
    await test_arena_cost()
    CombatVfxScript.set_reduced_effects(false)
    t.finish()

# --- Scène ------------------------------------------------------------------------------

func build_stage() -> void:
    stage = Node3D.new()
    var floor_body := StaticBody3D.new()
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(80, 1, 4)
    shape.shape = box
    floor_body.add_child(shape)
    floor_body.position = Vector3(0, -0.5, 0)
    stage.add_child(floor_body)
    camera = Camera3D.new()
    camera.position = Vector3(0, 4, 20)
    stage.add_child(camera)
    a = spawn(Vector3(0, 0.3, 0), true)
    b = spawn(Vector3(1.2, 0.3, 0), false)
    a.opponent = b
    b.opponent = a
    root.add_child(stage)
    camera.current = true

func spawn(at: Vector3, player: bool) -> CharacterBody3D:
    var f: CharacterBody3D = load("res://scenes/fighter_3d.tscn").instantiate()
    f.player_controlled = player
    f.ai_enabled = false
    if not player:
        f.stats = load("res://data/fighters/cinder_warden.tres")
    f.position = at
    f.spawn_position = at
    stage.add_child(f)
    return f

func vfx(f: Node) -> Node:
    return f.get_node("CombatVfx")

func place(gap := 1.2) -> void:
    for f in [a, b]:
        f.input.release_all()
        f.velocity = Vector3.ZERO
        f.recoil = 0.0
        f.combat.hitstop_ticks = 0
    a.global_position = Vector3(0, 0.0, 0)
    b.global_position = Vector3(gap, 0.0, 0)
    a.facing = 1.0
    b.facing = -1.0
    await t.ticks(2)

func reset_both() -> void:
    for f in [a, b]:
        f.reset_fighter()
        vfx(f).history.clear()
    await place()
    # Laisse s'éteindre étincelles, anneaux et émetteurs.
    await t.ticks(40)

func make_attack(damage: int, hitstop := 4, id := &"test") -> AttackData:
    var data := AttackData.new()
    data.id = id
    data.damage = damage
    data.hitstun = 16
    data.blockstun = 10
    data.hitstop = hitstop
    data.knockback = Vector2(2.0, 0.0)
    return data

func a_hits_b(data: AttackData) -> RefCounted:
    var hit: RefCounted = HitInfo.from_attack(data, a, 1.0)
    a.combat.deliver_hit(b, hit)
    return hit

## Émetteurs CPUParticles3D visibles en émission dans tout l'arbre.
func emitting_count() -> int:
    var count := 0
    for node in root.find_children("*", "CPUParticles3D", true, false):
        if node.visible and node.emitting and node.is_inside_tree() and String(node.name).begins_with("Emitter"):
            count += 1
    return count

# --- 0. Banque de sons --------------------------------------------------------------------

func test_sfx_bank() -> void:
    for id in [&"hit_light", &"hit_heavy", &"guard", &"parry", &"jump", &"land", &"ko"]:
        var wav: AudioStreamWAV = SfxBank.stream(id)
        t.check(wav != null and wav.format == AudioStreamWAV.FORMAT_16_BITS and not wav.stereo, "SFX %s must be a generated mono 16-bit stream" % id)
        if wav == null:
            continue
        var seconds := SfxBank.length(id)
        t.check(seconds >= 0.05 and seconds <= 1.0, "SFX %s must stay short (%.2f s)" % [id, seconds])
        var peak := 0
        for index in range(0, wav.data.size(), 2):
            peak = maxi(peak, absi(wav.data.decode_s16(index)))
        t.check(peak > 3000 and peak <= 16500, "SFX %s must have a moderate peak (%d)" % [id, peak])
    t.check(SfxBank.stream(&"hit_light") == SfxBank.stream(&"hit_light"), "SFX streams must be cached")
    t.check(AudioServer.get_bus_index(&"SFX") >= 0, "default_bus_layout.tres must declare an SFX bus")

func test_rest_state() -> void:
    for f in [a, b]:
        var fx := vfx(f)
        t.check(fx.players.size() > 0 and fx.players.all(func(p): return p.bus == &"SFX"), "SFX players must use the SFX bus")
        for node in fx.find_children("*", "GeometryInstance3D", true, false):
            t.check(not node.visible, "VFX node %s must be hidden at rest (0 draw call)" % node.name)
            t.check(node.material_overlay == null, "VFX must not use material_overlay (outline): %s" % node.name)
    t.check(vfx(a).fighter.frost_visual.element == &"ice" and vfx(b).fighter.frost_visual.element == &"ember", "Frost is ice, Cinder is ember")

# --- 1. Synchronisation pose / frames ------------------------------------------------------

## Joue `attack` et relève, tick par tick, la phase du combat et la pose affichée.
func run_attack(f: CharacterBody3D, attack: AttackData) -> Dictionary:
    var visual: Node = f.frost_visual
    var counts := {"strike": 0, "mismatch": 0, "arm_extended_outside": 0}
    var expected := {FighterCombat.Phase.STARTUP: "windup", FighterCombat.Phase.ACTIVE: "strike", FighterCombat.Phase.RECOVERY: "recover"}
    var pose: Dictionary = visual.ATTACK_POSES.get(attack.id, visual.ATTACK_POSES[&"x1"])
    var arm: String = "R" if pose.arm != "L" else "L"
    f.combat._start_attack(attack, false, Vector2.ZERO)
    f.update_visual(0.0)
    for i in attack.total_ticks() + 4:
        var phase: int = f.combat.attack_phase()
        if phase == FighterCombat.Phase.NONE:
            break
        if visual.pose_phase != expected.get(phase, "?"):
            counts.mismatch += 1
            push_warning("%s tick %d: phase %d, pose %s" % [attack.id, f.combat.attack_tick, phase, visual.pose_phase])
        if visual.pose_phase == "strike":
            counts.strike += 1
            t.check(is_equal_approx(visual.arm_override(arm), pose.strike), "%s: strike pose must fully extend the arm" % attack.id)
        elif absf(visual.arm_override(arm) - pose.strike) < 0.001:
            counts.arm_extended_outside += 1
        await t.ticks(1)
    return counts

func test_pose_sync(id: StringName) -> void:
    var f := a if id == &"frost" else b
    # Adversaire hors de portée : aucune touche, les phases se déroulent en entier.
    await place(12.0)
    var stats: Resource = f.stats
    for attack in [stats.attack_x1, stats.attack_x2, stats.attack_x3, stats.attack_up, stats.attack_down]:
        var counts := await run_attack(f, attack)
        t.check(counts.mismatch == 0, "%s %s: pose must follow startup/active/recovery (%d mismatches)" % [id, attack.id, counts.mismatch])
        t.check(counts.strike == attack.active, "%s %s: strike pose on exactly the %d active ticks (got %d)" % [id, attack.id, attack.active, counts.strike])
        t.check(counts.arm_extended_outside == 0, "%s %s: arm fully extended only on active ticks" % [id, attack.id])
        await t.ticks(2)
        t.check(f.frost_visual.pose_phase == "", "%s %s: no action pose after the attack" % [id, attack.id])
    # X aérien : en l'air, assez haut pour finir avant d'atterrir.
    f.global_position.y = 6.0
    f.velocity = Vector3(0, 6.0, 0)
    await t.ticks(1)
    var air: AttackData = stats.attack_air
    var counts := await run_attack(f, air)
    t.check(counts.mismatch == 0 and counts.strike == air.active, "%s air: strike pose on exactly the active ticks (%d / %d)" % [id, counts.strike, air.active])
    t.check(await t.settle(f), "%s must land after the aerial test" % id)
    await place()

func test_special_sync() -> void:
    await place(12.0)
    var specials: Node = a.combat.specials
    t.check(specials.try_start(FighterInput.Frame.new()), "Frost neutral special must start")
    var data: Resource = specials.active
    a.update_visual(0.0)
    var strike := 0
    var mismatch := 0
    while specials.active != null:
        var elapsed: int = specials.elapsed
        var want := "windup" if elapsed < data.startup else ("strike" if elapsed < data.startup + data.active else "recover")
        if a.frost_visual.pose_phase != want:
            mismatch += 1
        if a.frost_visual.pose_phase == "strike":
            strike += 1
        await t.ticks(1)
    t.check(mismatch == 0 and strike == data.active, "Special pose must follow its frames (strike %d / %d, %d mismatches)" % [strike, data.active, mismatch])
    t.check(vfx(a).count("vfx:special_ice") == 1, "Frost special must emit ice")
    specials.reset()
    await reset_both()

## Le coup touche sur un tick « frappe » et la pose reste figée pendant le hitstop.
func test_strike_on_contact() -> void:
    await place(1.2)
    var phases := []
    var on_hit := func(_fighter, hit) -> void:
        phases.append(a.frost_visual.pose_phase if a.combat.attack_phase() == FighterCombat.Phase.ACTIVE else "not-active")
    b.combat.hit_resolved.connect(on_hit)
    a.request_attack()
    await t.wait_until(func() -> bool: return not phases.is_empty(), 30)
    b.combat.hit_resolved.disconnect(on_hit)
    t.check(phases.size() == 1 and phases[0] in ["windup", "strike"], "The hit must land during the active frames (got %s)" % [phases])
    # Pendant le hitstop, la pose de frappe est affichée et figée.
    t.check(a.combat.hitstop_ticks > 0 and a.frost_visual.pose_phase == "strike", "Attacker must show the strike pose during hitstop (%s)" % a.frost_visual.pose_phase)
    var tick_before: int = a.combat.attack_tick
    await t.ticks(2)
    t.check(a.combat.attack_tick == tick_before and a.frost_visual.pose_phase == "strike", "Strike pose must hold during hitstop")
    await reset_both()

# --- 2. VFX / SFX par résultat ------------------------------------------------------------------

func test_hit_effects() -> void:
    await place()
    var fx := vfx(b)
    var hit := a_hits_b(make_attack(5, 6))
    t.check(hit.result == R.HIT, "Plain hit expected")
    t.check(fx.count("vfx:spark") == 1 and fx.count("vfx:impact") == 1 and fx.count("sfx:hit_light") == 1, "HIT: spark, impact burst and light hit sound (%s)" % [fx.history])
    t.check(fx.spark.visible and fx.spark.global_position.x < b.global_position.x, "Impact spark must appear on the attacker's side of the defender")
    var spark_color: Color = fx._spark_material.albedo_color
    t.check(spark_color.b > spark_color.r, "Frost hit spark must be icy (attacker colour), got %s" % spark_color)
    t.check(absf(fx.spark.global_rotation.z) < 0.5, "Spark must point along the hit direction (+x)")
    var light_scale: float = fx.last_spark_scale
    t.check(vfx(a).history.is_empty(), "Only the defender's component reacts to a hit")
    # Tremblement du défenseur pendant le hitstop, puis retour au repos.
    var offsets := []
    for i in 4:
        await t.ticks(1)
        offsets.append(b.frost_visual.position.x)
    t.check(b.combat.hitstop_ticks > 0 and offsets.any(func(x): return x > 0.0) and offsets.any(func(x): return x < 0.0), "Defender must tremble during hitstop (%s)" % [offsets])
    t.check(a.frost_visual.position.x == 0.0, "Attacker must not tremble")
    await t.ticks(4)
    t.check(b.combat.hitstop_ticks == 0 and b.frost_visual.position.x == 0.0, "Tremble must stop with the hitstop")
    t.check(b.frost_visual._flinch > 0.0, "HIT must make the defender recoil visually")
    t.check(vfx(b).last_shake == 0.0, "A light hit must not shake the camera")
    await reset_both()
    # Coup lourd : son lourd, étincelle plus grande. Cinder frappe : braise.
    var heavy: RefCounted = HitInfo.from_attack(make_attack(12), b, -1.0)
    b.combat.deliver_hit(a, heavy)
    var afx := vfx(a)
    t.check(afx.count("sfx:hit_heavy") == 1, "Heavy HIT must play the heavy sound (%s)" % [afx.history])
    t.check(afx.last_spark_scale > light_scale, "Spark size must grow with damage (%.2f > %.2f)" % [afx.last_spark_scale, light_scale])
    var ember: Color = afx._spark_material.albedo_color
    t.check(ember.r > ember.b, "Cinder hit spark must be ember-coloured, got %s" % ember)
    t.check(absf(absf(afx.spark.global_rotation.z) - PI) < 0.5, "Spark must point along -x for a hit towards -x")
    await reset_both()

func test_block_effects() -> void:
    await place()
    b.input.press(SRC, FighterInput.GUARD)
    await t.ticks(12)  # au-delà de la fenêtre de parade
    t.check(vfx(b).shield.visible, "Guard shield must show while guarding")
    t.check(vfx(b).shield.position.x < 0.0, "Guard shield must face the attacker")
    var hit := a_hits_b(make_attack(6))
    t.check(hit.result == R.BLOCKED, "Held guard must block")
    var fx := vfx(b)
    t.check(fx.count("sfx:guard") == 1 and fx.count("vfx:shield_flash") == 1 and fx.count("vfx:spark") == 1, "BLOCKED: guard sound, shield flash, small spark (%s)" % [fx.history])
    t.check(fx.count("sfx:hit_light") == 0 and fx.count("sfx:hit_heavy") == 0, "BLOCKED must not play a hit sound")
    var steel: Color = fx._spark_material.albedo_color
    t.check(steel.is_equal_approx(CombatVfxScript.BLOCK_COLOR), "Blocked spark must be neutral steel")
    b.input.release(SRC, FighterInput.GUARD)
    await reset_both()
    t.check(not vfx(b).shield.visible, "Shield hidden out of guard")

func test_parry_effects() -> void:
    await place()
    b.input.press(SRC, FighterInput.GUARD)
    await t.ticks(3)
    var hit := a_hits_b(make_attack(6))
    t.check(hit.result == R.PARRIED, "Guard press on frame 3 must parry")
    var fx := vfx(b)
    t.check(fx.count("sfx:parry") == 1 and fx.count("vfx:parry_ring") == 1 and fx.count("vfx:parry") == 1, "PARRIED: parry sound, ring, burst (%s)" % [fx.history])
    t.check(fx.count("vfx:spark") == 0 and fx.count("sfx:guard") == 0, "PARRIED: no impact spark nor guard sound")
    t.check(b.frost_visual.is_flashing(), "Parry must flash the parrier")
    t.check(fx.last_shake > 0.0 and fx.last_shake <= CameraShake.MAX_AMPLITUDE, "Parry must shake the camera within bounds (%.3f)" % fx.last_shake)
    var shaker: Node = camera.get_node_or_null("CameraShake")
    t.check(shaker != null and shaker.ticks_left > 0, "Camera shake must run")
    await t.ticks(2)
    t.check(absf(camera.h_offset) <= CameraShake.MAX_AMPLITUDE and absf(camera.v_offset) <= CameraShake.MAX_AMPLITUDE, "Shake offsets bounded")
    await t.ticks(CameraShake.MAX_TICKS + 2)
    t.check(camera.h_offset == 0.0 and camera.v_offset == 0.0, "Camera offsets must be restored after the shake")
    b.input.release(SRC, FighterInput.GUARD)
    await reset_both()

func test_x3_shake() -> void:
    await place()
    a_hits_b(make_attack(5, 4, &"x3"))
    t.check(vfx(b).count("vfx:camera_shake") == 1, "X3 HIT must shake the camera")
    t.check(vfx(b).count("sfx:hit_heavy") == 1, "X3 HIT is heavy")
    await reset_both()
    vfx(b).effects_shake = false
    vfx(b).last_shake = 0.0
    a_hits_b(make_attack(5, 4, &"x3"))
    t.check(vfx(b).count("vfx:camera_shake") == 0 and vfx(b).last_shake == 0.0, "effects_shake = false must disable the camera shake")
    vfx(b).effects_shake = true
    await reset_both()
    # IGNORED (KO / manche finie) : aucun effet.
    b.match_active = false
    a_hits_b(make_attack(5))
    t.check(vfx(b).history.is_empty(), "IGNORED hit must trigger no effect (%s)" % [vfx(b).history])
    b.match_active = true
    await reset_both()

# --- 3. Budget ------------------------------------------------------------------------------

func test_emitter_budget() -> void:
    await place()
    var peak := 0
    for i in 8:
        a_hits_b(make_attack(3, 0))
        b.combat.deliver_hit(a, HitInfo.from_attack(make_attack(3, 0), b, -1.0))
        a.combat.specials.reset()
        vfx(a)._on_special_started(a)
        vfx(b)._on_special_started(b)
        vfx(a)._on_landing(1.0)
        peak = maxi(peak, maxi(CombatVfxScript.active_emitter_count(), emitting_count()))
        t.check(CombatVfxScript.active_emitter_count() <= CombatVfxScript.MAX_ACTIVE_EMITTERS, "Never more than 3 active emitters (%d)" % CombatVfxScript.active_emitter_count())
        t.check(emitting_count() <= CombatVfxScript.MAX_ACTIVE_EMITTERS, "Never more than 3 emitting particle nodes (%d)" % emitting_count())
        await t.ticks(1)
    print("VFX emitters: peak %d active (budget %d)" % [peak, CombatVfxScript.MAX_ACTIVE_EMITTERS])
    t.check(peak == CombatVfxScript.MAX_ACTIVE_EMITTERS, "Stress must reach (not exceed) the budget")
    await t.ticks(60)
    t.check(CombatVfxScript.active_emitter_count() == 0 and emitting_count() == 0, "Emitters must stop after their lifetime")
    await reset_both()

func test_reduced_effects() -> void:
    await place()
    CombatVfxScript.set_reduced_effects(true)
    t.check(CombatVfxScript.is_reduced_effects() and vfx(a).reduced_effects, "Reduced effects flag must be global")
    for i in 6:
        a_hits_b(make_attack(10, 0))
        vfx(a)._on_landing(1.0)
        vfx(b)._on_special_started(b)
        t.check(emitting_count() <= CombatVfxScript.REDUCED_ACTIVE_EMITTERS, "Reduced effects: at most 2 emitters (%d)" % emitting_count())
    var burst: CPUParticles3D = vfx(a).emit_burst(&"probe", Vector3.ZERO, Vector3.UP, Color.WHITE, 12, 30.0, 2.0, 0.2)
    t.check(burst.amount == 6, "Reduced effects must halve the particles (%d)" % burst.amount)
    await reset_both()
    await place()
    b.input.press(SRC, FighterInput.GUARD)
    await t.ticks(3)
    vfx(b).last_shake = 0.0
    a_hits_b(make_attack(6))
    t.check(vfx(b).count("sfx:parry") == 1 and vfx(b).last_shake == 0.0, "Reduced effects: parry keeps its sound, no camera shake")
    b.input.release(SRC, FighterInput.GUARD)
    CombatVfxScript.set_reduced_effects(false)
    await reset_both()

# --- 4. Saut, atterrissage, KO -------------------------------------------------------------------

func test_jump_and_landing() -> void:
    await place(6.0)
    vfx(a).history.clear()
    a.input.tap(SRC, FighterInput.JUMP)
    var stretched := false
    for i in 6:
        await t.ticks(1)
        stretched = stretched or a.frost_visual._rig.scale.y > 1.05
    t.check(vfx(a).count("sfx:jump") == 1, "Jump must play the jump sound (%s)" % [vfx(a).history])
    t.check(stretched, "Take-off must stretch the model")
    var squashed := false
    var landed := await t.wait_until(func() -> bool:
        squashed = squashed or a.frost_visual._rig.scale.y < 0.95
        return vfx(a).count("sfx:land") == 1, 120)
    await t.ticks(1)
    squashed = squashed or a.frost_visual._rig.scale.y < 0.95
    t.check(landed and vfx(a).count("vfx:dust") == 1, "Landing must play the land sound and raise dust (%s)" % [vfx(a).history])
    t.check(squashed, "Landing must squash the model")
    await t.ticks(30)
    t.check(is_equal_approx(a.frost_visual._rig.scale.y, 1.0), "Squash must settle back")
    await reset_both()

func test_ko() -> void:
    await place()
    a_hits_b(make_attack(500, 0))
    t.check(b.defeated_state and vfx(b).count("sfx:ko") == 1 and vfx(b).count("vfx:ko_dust") == 1, "KO must play its sound and dust (%s)" % [vfx(b).history])
    await t.ticks(3)
    t.check(b.animation_state == "KO", "KO pose")
    await reset_both()

# --- 5. Coût de rendu dans l'arène -------------------------------------------------------------

## Appels de dessin ajoutés par les VFX : 0 au repos, pic borné en plein combat.
func test_arena_cost() -> void:
    var arena: Node3D = load(TestHelpers.ARENA_3D).instantiate()
    arena.persist_touch_config = false
    arena.get_node("Bot").ai_enabled = false
    root.add_child(arena)
    await t.ticks(30)
    var frost: Node = arena.get_node("Frost")
    var bot: Node = arena.get_node("Bot")
    var rest := vfx_draws(arena)
    t.check(rest == 0, "No VFX draw call at rest (%d)" % rest)
    var outlined := 0
    for part in frost.frost_visual.find_children("*", "MeshInstance3D", true, false):
        if part.material_overlay != null:
            outlined += 1
    t.check(outlined > 10, "Fighter outline (material_overlay) must stay in place (%d)" % outlined)
    # Pire cas : étincelles, anneaux, boucliers et 3 émetteurs visibles en même temps.
    for f in [frost, bot]:
        var fx := vfx(f)
        fx._show_spark(f.global_position, 1.0, 12, Color.WHITE)
        fx._show_ring(f.global_position)
        fx._shield_flash = 8
        fx._update_shield(f.combat)
        fx._on_special_started(f)
        fx._on_landing(1.0)
    var peak := vfx_draws(arena)
    print("VFX draw calls: rest %d, peak %d (spark + ring + shield per fighter, %d emitters)" % [rest, peak, CombatVfxScript.active_emitter_count()])
    t.check(peak <= 9, "VFX peak draw calls must stay bounded (%d)" % peak)
    await test_settings_wiring(arena)
    t.free_node(arena)

## Branchement des réglages joueur (#11) dans arena_3d._apply_settings().
func test_settings_wiring(arena: Node) -> void:
    var settings: Resource = arena.settings
    var fxs := [vfx(arena.get_node("Frost")), vfx(arena.get_node("Bot"))]
    t.check(not CombatVfxScript.is_reduced_effects() and fxs.all(func(fx): return fx.effects_shake), "Default settings: full VFX and camera shake")
    settings.reduced_effects = true
    settings.notify_changed()
    t.check(CombatVfxScript.is_reduced_effects(), "settings.reduced_effects must reach CombatVfx.set_reduced_effects")
    await t.ticks(2)
    # Le liseré est reposé quand on revient aux effets complets : un VFX visible à cet
    # instant ne doit pas le garder.
    fxs[0]._show_spark(arena.get_node("Frost").global_position, 1.0, 8, Color.WHITE)
    settings.reduced_effects = false
    settings.notify_changed()
    t.check(not CombatVfxScript.is_reduced_effects(), "Reduced effects off again")
    await t.ticks(1)
    t.check(fxs[0].spark.material_overlay == null, "A VFX visible when the outline is re-applied must not keep it")
    settings.screen_shake = false
    settings.notify_changed()
    t.check(fxs.all(func(fx): return not fx.effects_shake), "settings.screen_shake = false must disable the camera shake")
    fxs[1].last_shake = 0.0
    fxs[1]._shake(0.1)
    t.check(fxs[1].last_shake == 0.0, "No shake when screen_shake is off")
    settings.screen_shake = true
    settings.notify_changed()
    t.check(fxs.all(func(fx): return fx.effects_shake), "screen_shake back on")

func vfx_draws(arena: Node) -> int:
    var draws := 0
    for f in [arena.get_node("Frost"), arena.get_node("Bot")]:
        for node in vfx(f).find_children("*", "GeometryInstance3D", true, false):
            if node.visible:
                draws += 1
    return draws
