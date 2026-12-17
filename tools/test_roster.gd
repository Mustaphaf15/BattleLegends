extends SceneTree
## Issue #16 — les quatre personnages (Frost, Cinder Warden, Zephyr, Terra).
## 1. Kit complet et valide : FighterStats, 6 coups (X1-X2-X3, haut, bas, aérien) et
##    4 spéciaux Y par personnage ; modèle, élément et couleur de HUD distincts.
## 2. Les 4 spéciaux de chaque personnage fonctionnent dans l'arène (projectile, dash,
##    élan vertical, onde, mur, armure).
## 3. Poses de Zephyr et Terra synchronisées sur les frames actives (comme #12/#45).
## 4. Sélection : écran (8 boutons ≥ 48 dp, TouchUiBridge), persistance dans GameSettings,
##    passage à l'arène (données, modèle, HUD).
## 5. Chaque personnage affronte chacun des autres (16 paires, IA Normal) sans erreur.

const TestHelpers = preload("res://tools/lib/test_helpers.gd")
const RosterScript = preload("res://scripts/modes/roster.gd")
const ModeCatalogScript = preload("res://scripts/modes/mode_catalog.gd")
const FighterInput = preload("res://scripts/input/fighter_input.gd")
const CombatTypes = preload("res://scripts/combat/combat_types.gd")
const HitInfo = preload("res://scripts/combat/hit_info.gd")
const SpecialData = preload("res://scripts/combat/special_data.gd")
const AttackData = preload("res://scripts/combat/attack_data.gd")
const FighterCombat = preload("res://scripts/fighter/fighter_combat.gd")
const SETTINGS_PATH := "user://test_roster_settings.cfg"
const TOUCH_PATH := "user://test_roster_touch.cfg"
const SRC := &"test"
const SLOTS: Array[StringName] = [&"neutral", &"side", &"up", &"down"]
const STICKS := {&"neutral": Vector2.ZERO, &"side": Vector2(1, 0), &"up": Vector2(0, 1), &"down": Vector2(0, -1)}

var t: TestHelpers

func _initialize() -> void:
    call_deferred("run_tests")

func _remove(path: String) -> void:
    if FileAccess.file_exists(path):
        DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func run_tests() -> void:
    t = TestHelpers.new(self, "Roster")
    _remove(SETTINGS_PATH)
    _remove(TOUCH_PATH)
    test_kits()
    await test_specials_in_arena()
    await test_pose_sync()
    await test_selection()
    await test_every_matchup()
    _remove(SETTINGS_PATH)
    _remove(TOUCH_PATH)
    t.finish()

# --- 1. Kits -------------------------------------------------------------------------------

func test_kits() -> void:
    t.check(RosterScript.IDS.size() == 4, "Four fighters in the roster")
    t.check(RosterScript.DEFAULT_PLAYER == &"frost" and RosterScript.DEFAULT_OPPONENT == &"cinder_warden", "Frost vs Cinder Warden by default")
    var elements := {}
    var colours := []
    for id in RosterScript.IDS:
        var stats: Resource = RosterScript.load_stats(id)
        t.check(stats != null and stats.id == id, "%s: data/fighters/%s.tres loads with its id" % [id, id])
        if stats == null:
            continue
        t.check(stats.max_health > 0 and stats.move_speed > 0.0 and stats.jump_speed > 0.0 and stats.double_jump_speed > 0.0, "%s: movement and health set" % id)
        var attacks := {&"x1": stats.attack_x1, &"x2": stats.attack_x2, &"x3": stats.attack_x3, &"up": stats.attack_up, &"down": stats.attack_down, &"air": stats.attack_air}
        for slot in attacks:
            var attack: Resource = attacks[slot]
            var valid: bool = attack is AttackData and attack.id == slot and attack.startup > 0 and attack.active > 0 \
                    and attack.recovery > 0 and attack.damage > 0 and attack.hitstun > 0 and attack.hitbox_size.x > 0.0 \
                    and attack.hitbox_size.y > 0.0 and not attack.is_special
            t.check(valid, "%s: attack %s is a valid AttackData" % [id, slot])
        t.check(stats.attack_x1.cancel_into == [&"x2"] and stats.attack_x2.cancel_into == [&"x3"] and stats.attack_x3.cancel_into.is_empty(), "%s: X1 > X2 > X3 chain" % id)
        t.check(stats.attack_air.landing_lag > 0, "%s: aerial has landing lag" % id)
        for slot in SLOTS:
            var special: Resource = stats.get("special_%s" % slot)
            var valid: bool = special is SpecialData and special.is_special and special.startup > 0 and special.active > 0 \
                    and special.cooldown_ticks >= 0 and special.display_name != ""
            t.check(valid, "%s: special %s is a valid SpecialData" % [id, slot])
        # Décision du propriétaire : la plateforme haute (2,75 m au-dessus du sol) est
        # accessible depuis le sol au double saut, pour chaque personnage (marge 0,3 m).
        var height: float = (stats.jump_speed * stats.jump_speed + stats.double_jump_speed * stats.double_jump_speed) / (2.0 * stats.gravity)
        t.check(height >= 2.75 + 0.3, "%s: double jump reaches the upper platform (%.2f m)" % [id, height])
        t.check(stats.special_up.kind == SpecialData.Kind.RISE and stats.special_up.once_per_air, "%s: up special is a once-per-air recovery" % id)
        t.check(ResourceLoader.exists(RosterScript.visual_path(id)), "%s: visual script exists" % id)
        colours.append(RosterScript.hud_color(id))
    # Distinct HUD colours; Zephyr and Terra are neither cyan nor orange.
    for i in colours.size():
        for j in range(i + 1, colours.size()):
            t.check(_colour_distance(colours[i], colours[j]) > 0.25, "HUD colours %d and %d are distinct" % [i, j])
    for id in [&"zephyr", &"terra"]:
        var hue := RosterScript.hud_color(id).h * 360.0
        t.check(not (hue > 170.0 and hue < 210.0) and not (hue > 15.0 and hue < 38.0), "%s HUD colour is neither cyan nor orange (hue %.0f)" % [id, hue])
    # Archetypes (issue #16): Zephyr light and aerial with long, weak normals; Terra heavy.
    var zephyr: Resource = RosterScript.load_stats(&"zephyr")
    var terra: Resource = RosterScript.load_stats(&"terra")
    var frost: Resource = RosterScript.load_stats(&"frost")
    var rules: Resource = ModeCatalogScript.load_rules(&"smash")
    t.check(rules.weight_of(&"zephyr") < rules.weight_of(&"frost") and rules.weight_of(&"terra") > rules.weight_of(&"cinder_warden"), "Smash weights: Zephyr lightest, Terra heaviest")
    t.check(zephyr.double_jump_speed > frost.double_jump_speed and zephyr.move_speed > frost.move_speed, "Zephyr: fast, strong double jump")
    t.check(_reach(zephyr.attack_x1) > _reach(frost.attack_x1) and _chain(zephyr) < _chain(frost), "Zephyr: longer reach, weaker X1-X2-X3 chain")
    t.check(terra.move_speed < frost.move_speed and terra.double_jump_speed < frost.double_jump_speed, "Terra: slow, weak air mobility")
    t.check(terra.attack_x3.damage > frost.attack_x3.damage and terra.attack_x3.startup > frost.attack_x3.startup, "Terra: slow, powerful X3")
    var armored := 0
    for slot in SLOTS:
        armored += 1 if terra.get("special_%s" % slot).armor_hits > 0 else 0
    t.check(armored >= 2, "Terra: armor on some moves (%d specials)" % armored)

func _chain(stats: Resource) -> int:
    return stats.attack_x1.damage + stats.attack_x2.damage + stats.attack_x3.damage

func _reach(attack: Resource) -> float:
    return attack.hitbox_center.x + attack.hitbox_size.x * 0.5

func _colour_distance(a: Color, b: Color) -> float:
    return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()

# --- 2. Spéciaux ----------------------------------------------------------------------------

func _arena(player_id: StringName, opponent_id: StringName) -> Node3D:
    ModeCatalogScript.request(&"survival", &"normal", player_id, opponent_id)
    var arena: Node3D = load("res://scenes/arena_3d.tscn").instantiate()
    arena.persist_touch_config = false
    arena.pause_on_focus_loss = false
    arena.get_node("Bot").ai_enabled = false
    root.add_child(arena)
    return arena

## Attaquant en x = 0 tourné vers +x, cible à `gap` (y = sol), sans action en cours.
func _place(a: CharacterBody3D, b: CharacterBody3D, gap: float) -> void:
    for f in [a, b]:
        f.reset_fighter()
        f.input.release_all()
    a.global_position = Vector3(0.0, 0.6, 0.0)
    b.global_position = Vector3(gap, 0.6, 0.0)
    a.facing = 1.0 if gap >= 0.0 else -1.0
    b.facing = -a.facing
    await t.settle(a)
    await t.settle(b)
    a.facing = 1.0 if gap >= 0.0 else -1.0

func _press_special(f: CharacterBody3D, slot: StringName) -> void:
    f.input.set_axis(SRC, STICKS[slot])
    f.input.tap(SRC, FighterInput.SPECIAL)
    await t.ticks(1)
    f.input.set_axis(SRC, Vector2.ZERO)

func test_specials_in_arena() -> void:
    for id in RosterScript.IDS:
        var arena := _arena(id, &"frost")
        await t.ticks(2)
        var a: CharacterBody3D = arena.get_node("Frost")
        var b: CharacterBody3D = arena.get_node("Bot")
        t.check(a.stats.id == id, "%s is the player fighter" % id)
        for slot in SLOTS:
            await _check_special(a, b, id, slot)
        t.free_node(arena)
        await process_frame

func _check_special(a: CharacterBody3D, b: CharacterBody3D, id: StringName, slot: StringName) -> void:
    var data: Resource = a.stats.get("special_%s" % slot)
    var label := "%s %s (%s)" % [id, slot, data.display_name]
    match data.kind:
        SpecialData.Kind.PROJECTILE:
            await _place(a, b, data.spawn_offset.x + 0.3)
            var spawned := [0]
            var count := func(_p) -> void: spawned[0] += 1
            a.combat.specials.projectile_spawned.connect(count)
            await _press_special(a, slot)
            t.check(a.combat.specials.is_busy(), "%s starts" % label)
            var hit := await t.wait_until(func() -> bool: return b.health < b.stats.max_health, data.startup + data.projectile_lifetime + 4)
            t.check(spawned[0] == 1 and hit, "%s: projectile fired and hits (%d, hp %d)" % [label, spawned[0], b.health])
            a.combat.specials.projectile_spawned.disconnect(count)
        SpecialData.Kind.DASH:
            await _place(a, b, 9.0)
            var start := a.global_position.x
            await _press_special(a, slot)
            t.check(a.combat.specials.is_busy(), "%s starts" % label)
            await t.ticks(data.startup + data.active)
            t.check(a.global_position.x - start > 1.5, "%s: dash moves forward (%.2f m)" % [label, a.global_position.x - start])
            await _place(a, b, 1.6)
            await _press_special(a, slot)
            var hit := await t.wait_until(func() -> bool: return b.health < b.stats.max_health, data.startup + data.active + 2)
            t.check(hit, "%s: dash hits" % label)
        SpecialData.Kind.RISE:
            await _place(a, b, 9.0)
            var floor_y := a.global_position.y
            await _press_special(a, slot)
            t.check(a.combat.specials.is_busy(), "%s starts" % label)
            var peak := floor_y
            for i in data.startup + data.active + 10:
                peak = maxf(peak, a.global_position.y)
                await t.ticks(1)
            t.check(peak - floor_y > 1.5, "%s: rises (%.2f m)" % [label, peak - floor_y])
            await t.wait_until(func() -> bool: return not a.combat.specials.is_busy(), 60)
            if not a.is_on_floor():
                t.check(not a.combat.specials.try_start(_frame(STICKS[slot])), "%s: once per air" % label)
        SpecialData.Kind.WAVE:
            # Onde symétrique : touche aussi derrière, et repousse vers l'extérieur.
            await _place(a, b, -1.0)
            a.facing = 1.0
            await _press_special(a, slot)
            t.check(a.combat.specials.is_busy(), "%s starts" % label)
            var hit := await t.wait_until(func() -> bool: return b.health < b.stats.max_health, data.startup + data.active + 2)
            t.check(hit, "%s: wave hits behind the caster" % label)
            await t.ticks(data.hitstop + 6)
            t.check(b.global_position.x < -1.05, "%s: wave pushes away (x %.2f)" % [label, b.global_position.x])
        SpecialData.Kind.BARRIER:
            await _place(a, b, 3.0)
            var spawned := []
            var keep := func(p) -> void: spawned.append(p)
            a.combat.specials.projectile_spawned.connect(keep)
            await _press_special(a, slot)
            t.check(a.combat.specials.is_busy(), "%s starts" % label)
            await t.ticks(data.startup)
            t.check(spawned.size() == 1 and spawned[0].is_barrier, "%s: barrier raised" % label)
            a.combat.specials.projectile_spawned.disconnect(keep)
    if data.armor_hits > 0:
        await _place(a, b, 1.0)
        await _press_special(a, slot)
        await t.ticks(maxi(data.armor_from - 1, 0))
        t.check(a.combat.specials.has_armor(), "%s: armor active" % label)
        var hit: RefCounted = HitInfo.from_attack(b.stats.attack_x1, b, -1.0, b)
        var result: int = b.combat.deliver_hit(a, hit)
        t.check(result == CombatTypes.Result.ARMORED and a.combat.specials.is_busy(), "%s: armored hit keeps the special" % label)
    await t.wait_until(func() -> bool: return not a.combat.specials.is_busy(), 120)

func _frame(stick: Vector2) -> FighterInput.Frame:
    var frame := FighterInput.Frame.new()
    frame.move = stick
    return frame

# --- 3. Poses synchronisées ----------------------------------------------------------------

func test_pose_sync() -> void:
    for id in [&"zephyr", &"terra"]:
        var arena := _arena(id, id)
        await t.ticks(2)
        var a: CharacterBody3D = arena.get_node("Frost")
        var b: CharacterBody3D = arena.get_node("Bot")
        t.check(a.frost_visual.get_script().resource_path == RosterScript.visual_path(id) and b.frost_visual.get_script().resource_path == RosterScript.visual_path(id), "%s model on both sides" % id)
        t.check(a.frost_visual.element == (&"wind" if id == &"zephyr" else &"earth"), "%s element" % id)
        t.check(a.frost_visual.find_children("Crown*").is_empty() and a.frost_visual.find_children("BackCrystal*").is_empty(), "%s: no Frost crystals in the silhouette" % id)
        await _place(a, b, 12.0)
        for attack in [a.stats.attack_x1, a.stats.attack_x2, a.stats.attack_x3, a.stats.attack_up, a.stats.attack_down]:
            var strike := 0
            var mismatch := 0
            var expected := {FighterCombat.Phase.STARTUP: "windup", FighterCombat.Phase.ACTIVE: "strike", FighterCombat.Phase.RECOVERY: "recover"}
            a.combat._start_attack(attack, false, Vector2.ZERO)
            a.update_visual(0.0)
            for i in attack.total_ticks() + 4:
                var phase: int = a.combat.attack_phase()
                if phase == FighterCombat.Phase.NONE:
                    break
                if a.frost_visual.pose_phase != expected.get(phase, "?"):
                    mismatch += 1
                if a.frost_visual.pose_phase == "strike":
                    strike += 1
                await t.ticks(1)
            t.check(mismatch == 0 and strike == attack.active, "%s %s: strike pose on exactly the %d active ticks (%d, %d mismatches)" % [id, attack.id, attack.active, strike, mismatch])
            await t.ticks(2)
        # Spécial : VFX d'élément au lancement.
        var fx: Node = a.get_node("CombatVfx")
        t.check(a.combat.specials.try_start(_frame(Vector2.ZERO)), "%s neutral special starts" % id)
        t.check(fx.count("vfx:special_%s" % ("wind" if id == &"zephyr" else "earth")) == 1, "%s special emits its element VFX" % id)
        await t.ticks(a.stats.special_neutral.startup + 1)
        t.check(fx.count("vfx:projectile_%s" % a.stats.special_neutral.projectile_style) == 1, "%s projectile is dressed by CombatVfx" % id)
        t.free_node(arena)
        await process_frame

# --- 4. Sélection et persistance ----------------------------------------------------------

func _screen() -> Control:
    var screen: Control = load(ModeCatalogScript.MODE_SELECT_SCENE).instantiate()
    screen.settings_path = SETTINGS_PATH
    screen.touch_settings_path = TOUCH_PATH
    screen.auto_launch = false
    root.add_child(screen)
    await process_frame
    await process_frame
    return screen

func test_selection() -> void:
    var defaults := GameSettings.new()
    t.check(defaults.player_fighter == &"frost" and defaults.opponent_fighter == &"cinder_warden", "GameSettings defaults: Frost vs Cinder Warden")
    var screen := await _screen()
    t.check(screen.selected_player == &"frost" and screen.selected_opponent == &"cinder_warden", "Selection screen preselects Frost vs Cinder Warden")
    var view := screen.get_viewport_rect()
    var target: float = maxf(48.0, minf(screen.touch_target_units(), screen.MAX_TARGET))
    for side in [&"player", &"opponent"]:
        t.check(screen.fighter_buttons[side].size() == 4, "4 fighter buttons for %s" % side)
        for id in RosterScript.IDS:
            var button: Button = screen.fighter_buttons[side][id]
            var rect := button.get_global_rect()
            t.check(rect.size.y >= target - 0.01 and rect.size.x >= 48.0 and view.encloses(rect), "%s %s button: touch target, on screen (%s)" % [side, id, rect])
            t.check(button in screen.interactive_controls() and button.get_children(true).any(func(c): return c is TouchUiBridge), "%s %s button answers any finger" % [side, id])
    for control in screen.interactive_controls():
        t.check(view.encloses(control.get_global_rect()), "%s stays on screen with the fighter rows" % control.name)
    _tap(screen.fighter_buttons[&"player"][&"zephyr"])
    _tap(screen.fighter_buttons[&"opponent"][&"terra"])
    t.check(screen.selected_player == &"zephyr" and screen.selected_opponent == &"terra", "Tapping selects Zephyr vs Terra")
    t.check(screen.fighter_buttons[&"player"][&"zephyr"].text.begins_with("◆"), "Selected fighter is marked")
    screen.choose_mode(&"survival")
    t.check(ModeCatalogScript.pending_player == &"zephyr" and ModeCatalogScript.pending_opponent == &"terra", "Choice handed to the arena")
    var file := ConfigFile.new()
    t.check(file.load(SETTINGS_PATH) == OK and file.get_value("match", "player", "") == "zephyr" and file.get_value("match", "opponent", "") == "terra", "Fighters saved in settings.cfg (section match)")
    t.free_node(screen)
    var again := await _screen()
    t.check(again.selected_player == &"zephyr" and again.selected_opponent == &"terra", "Saved fighters read back at the next launch")
    t.free_node(again)
    var loaded := GameSettings.new()
    loaded.load_from_disk(SETTINGS_PATH, TOUCH_PATH)
    t.check(loaded.player_fighter == &"zephyr" and loaded.opponent_fighter == &"terra", "GameSettings.load_from_disk reads the fighters")
    # The arena consumes the request.
    var arena: Node3D = load("res://scenes/arena_3d.tscn").instantiate()
    arena.persist_touch_config = false
    arena.pause_on_focus_loss = false
    arena.get_node("Bot").ai_enabled = false
    root.add_child(arena)
    await t.ticks(2)
    var player: CharacterBody3D = arena.get_node("Frost")
    var bot: CharacterBody3D = arena.get_node("Bot")
    t.check(player.stats.id == &"zephyr" and bot.stats.id == &"terra", "Arena plays Zephyr vs Terra")
    t.check(player.health == player.stats.max_health and bot.health == bot.stats.max_health, "Fresh health for the chosen fighters")
    t.check(player.frost_visual.element == &"wind" and bot.frost_visual.element == &"earth", "Arena swaps the models")
    t.check(arena.get_node("Interface/MatchMessage").text == "ZEPHYR VS TERRA", "Versus text names both fighters")
    var fill: StyleBoxFlat = arena.get_node("Interface/PlayerHealth").get_theme_stylebox(&"fill")
    t.check(fill.bg_color.is_equal_approx(RosterScript.hud_color(&"zephyr")), "Player HUD uses Zephyr's colour")
    t.check(arena.get_node("Interface/BotHealth").max_value == bot.stats.max_health, "Bot bar uses Terra's max health")
    arena.restart_match()
    t.check(player.stats.id == &"zephyr" and arena.get_node("Interface/MatchMessage").text == "ZEPHYR VS TERRA", "REJOUER keeps the fighters")
    t.free_node(arena)
    await process_frame

func _tap(control: Control) -> void:
    var bridge: TouchUiBridge = null
    for child in control.get_children(true):
        if child is TouchUiBridge:
            bridge = child
    var center := control.get_global_rect().get_center()
    for pressed in [true, false]:
        var touch := InputEventScreenTouch.new()
        touch.index = 1
        touch.position = center
        touch.pressed = pressed
        bridge.handle_input_event(touch)

# --- 5. Toutes les paires --------------------------------------------------------------------

func test_every_matchup() -> void:
    var normal: Resource = ModeCatalogScript.load_ai_profile(&"normal")
    var total_damage := 0
    for first in RosterScript.IDS:
        for second in RosterScript.IDS:
            ModeCatalogScript.request(&"survival", &"normal", first, second)
            var arena: Node3D = load("res://scenes/arena_3d.tscn").instantiate()
            arena.persist_touch_config = false
            arena.pause_on_focus_loss = false
            var player: CharacterBody3D = arena.get_node("Frost")
            player.player_controlled = false
            player.ai_profile = normal
            root.add_child(arena)
            var bot: CharacterBody3D = arena.get_node("Bot")
            await t.ticks(240)
            var ok: bool = player.stats.id == first and bot.stats.id == second and player.health <= player.stats.max_health \
                    and bot.health <= bot.stats.max_health and player.health >= 0 and bot.health >= 0
            t.check(ok, "%s vs %s: fight runs" % [first, second])
            total_damage += player.stats.max_health - player.health + bot.stats.max_health - bot.health
            t.free_node(arena)
            await process_frame
    t.check(total_damage > 0, "Fighters deal damage across the 16 pairings (%d)" % total_damage)
