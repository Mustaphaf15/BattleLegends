extends SceneTree
## IA et mode entraînement (issue #15). Prouve :
## 1. l'IA n'écrit que dans FighterInput, sous la source &"ai", et ne touche ni au
##    combattant ni à l'adversaire (analyse du source + empreinte d'état avant/après) ;
## 2. le temps de réaction de chaque niveau (attaque et garde) ;
## 3. Difficile utilise ses spéciaux, sa garde et sa parade face au joueur scripté ;
## 4. le déterminisme à graine égale (et une graine différente change les décisions) ;
## 5. les comportements du mannequin (immobile, saute, garde, attaque en boucle), les PV
##    infinis et le retour en place.

const TestHelpers = preload("res://tools/lib/test_helpers.gd")
const FighterInput = preload("res://scripts/input/fighter_input.gd")
const CombatTypes = preload("res://scripts/combat/combat_types.gd")
const SRC := &"test_player"
const LEVELS := ["easy", "normal", "hard"]

## FighterInput espion : journalise chaque écriture (tick, source, opération, valeur).
class SpyInput extends FighterInput:
    var calls: Array = []

    func set_axis(source: StringName, axis: Vector2) -> void:
        calls.append([Engine.get_physics_frames(), source, &"axis", axis])
        super.set_axis(source, axis)

    func press(source: StringName, action: StringName) -> void:
        calls.append([Engine.get_physics_frames(), source, &"press", action])
        super.press(source, action)

    func release(source: StringName, action: StringName) -> void:
        calls.append([Engine.get_physics_frames(), source, &"release", action])
        super.release(source, action)

    func presses(source: StringName, action := &"") -> Array:
        return calls.filter(func(c) -> bool: return c[1] == source and c[2] == &"press" and (action == &"" or c[3] == action))

var t: TestHelpers

func _initialize() -> void:
    call_deferred("run_tests")

func run_tests() -> void:
    t = TestHelpers.new(self, "AI")
    _test_source_only_writes_input()
    await _test_only_input_at_runtime()
    for level in LEVELS:
        await _test_reaction(level)
    await _test_hard_uses_kit()
    await _test_determinism()
    await _test_dummies()
    t.finish()

# --- Helpers -------------------------------------------------------------------------

func _profile(level: String) -> Resource:
    return load("res://data/ai/%s.tres" % level)

func _arena() -> Array:
    var arena := t.instance_arena(false)
    arena.persist_touch_config = false
    arena.pause_on_focus_loss = false
    var frost: CharacterBody3D = arena.get_node("Frost")
    var bot: CharacterBody3D = arena.get_node("Bot")
    await t.settle(frost)
    await t.settle(bot)
    return [arena, frost, bot]

func _place(frost: CharacterBody3D, bot: CharacterBody3D, frost_x: float, bot_x: float) -> void:
    var y: float = frost.global_position.y
    frost.global_position = Vector3(frost_x, y, 0)
    bot.global_position = Vector3(bot_x, y, 0)
    frost.velocity = Vector3.ZERO
    bot.velocity = Vector3.ZERO

## Joueur scripté simple (même logique que tools/sim_ai_matches.gd).
func _drive_player(frost: CharacterBody3D, bot: CharacterBody3D, rng: RandomNumberGenerator) -> void:
    var gap: Vector3 = bot.global_position - frost.global_position
    var axis := signf(gap.x) if absf(gap.x) > 1.1 else 0.0
    if absf(gap.x) <= 1.4 and absf(gap.y) <= 0.9 and rng.randf() < 0.2:
        axis = signf(gap.x) if signf(gap.x) != frost.facing else 0.0
        frost.input.tap(SRC, FighterInput.ATTACK)
    elif absf(gap.x) > 2.5 and absf(gap.x) < 7.0 and absf(gap.y) < 0.9 and signf(gap.x) == frost.facing \
            and frost.combat.specials.cooldown_left(&"neutral") <= 0 and rng.randf() < 0.04:
        axis = 0.0
        frost.input.tap(SRC, FighterInput.SPECIAL)
    frost.input.set_axis(SRC, Vector2(axis, 0.0))

## État observable d'un combattant (tout ce que l'IA ne doit jamais modifier).
func _fingerprint(f: CharacterBody3D) -> Array:
    var combat: Node = f.combat
    return [f.global_position, f.velocity, f.facing, combat.health, combat.defeated_state, combat.stun_ticks,
            combat.action_state, combat.action_ticks, combat.current_attack, combat.attack_tick,
            combat.hitstop_ticks, combat.guard.state, combat.guard.blockstun_ticks, combat.specials.active,
            combat.specials.elapsed, f.motor.recoil, f.motor.launch_lock_ticks, f.match_active]

# --- 1. Seulement FighterInput -----------------------------------------------------

func _test_source_only_writes_input() -> void:
    # Écriture d'un champ d'un combattant (le sien ou l'adversaire), même par un composant.
    var write := RegEx.create_from_string("\\b(body|fighter|opponent|target|combat|guard|specials|motor)\\b[\\w.]*\\.(facing|velocity|global_position|position|health|stun_ticks|match_active|ai_enabled|defeated_state|recoil)\\s*[-+*/]?=[^=]")
    var forbidden := [
        ["request_attack", "l'API d'attaque directe"],
        ["request_special", "l'API de spécial directe"], ["receive_hit", "infliger un coup"],
        ["deliver_hit", "livrer un coup"], ["apply_stun", "étourdir"], ["launch(", "lancer le Motor"],
        ["apply_recoil", "reculer"], ["combat.apply(", "appliquer une Frame"], ["motor.tick", "piloter le Motor"],
        ["opponent.input", "toucher l'entrée adverse"], ["consume(", "consommer une entrée"],
        ["match_active =", "changer l'état de manche"]]
    for path in ["res://scripts/ai/fighter_ai.gd", "res://scripts/ai/ai_perception.gd"]:
        var code := ""
        for line in FileAccess.get_file_as_string(path).split("\n"):
            var hash := line.find("#")
            code += (line.substr(0, hash) if hash >= 0 else line) + "\n"
        for rule in forbidden:
            t.check(code.find(rule[0]) < 0, "%s must not %s (%s)" % [path.get_file(), rule[1], rule[0]])
        var found := write.search(code)
        t.check(found == null, "%s must not write a fighter field: %s" % [path.get_file(), found.get_string() if found != null else ""])
        # Toute écriture d'intention passe par la source &"ai".
        for call in ["set_axis(", "press(", "release(", "tap("]:
            var at := code.find("input." + call)
            while at >= 0:
                t.check(code.substr(at, 40).contains("(SOURCE,"), "%s: input.%s must use SOURCE (&\"ai\")" % [path.get_file(), call])
                at = code.find("input." + call, at + 1)
    var ai_code := FileAccess.get_file_as_string("res://scripts/ai/fighter_ai.gd")
    t.check(ai_code.contains("const SOURCE := &\"ai\""), "The AI source id must be &\"ai\"")

func _test_only_input_at_runtime() -> void:
    var nodes: Array = await _arena()
    var arena: Node3D = nodes[0]
    var frost: CharacterBody3D = nodes[1]
    var bot: CharacterBody3D = nodes[2]
    var bot_spy := SpyInput.new()
    var frost_spy := SpyInput.new()
    bot.input = bot_spy
    frost.input = frost_spy
    bot.ai_profile = _profile("hard")
    bot.ai_enabled = true
    _place(frost, bot, -3.0, 3.0)
    var rng := RandomNumberGenerator.new()
    rng.seed = 5
    var unchanged := true
    var probes := 0
    for i in 600:
        _drive_player(frost, bot, rng)
        if i % 7 == 0 and bot.combat.can_act():
            # Un tick de réflexion hors du tick physique : seul l'input peut changer.
            var before := [_fingerprint(bot), _fingerprint(frost)]
            var writes: int = bot_spy.calls.size()
            bot.ai.think(true)
            probes += 1
            if [_fingerprint(bot), _fingerprint(frost)] != before:
                unchanged = false
            for c in bot_spy.calls.slice(writes):
                t.check(c[1] == &"ai", "A thinking AI writes only under the &\"ai\" source")
        await physics_frame
        if arena.match_finished:
            break
    t.check(probes >= 20, "Enough state probes (%d)" % probes)
    t.check(unchanged, "AI thinking must never change either fighter's state")
    var sources := {}
    for c in bot_spy.calls:
        sources[c[1]] = true
    t.check(sources.has(&"ai") and sources.keys().all(func(s) -> bool: return s == &"ai"), "Bot input is written by the &\"ai\" source only: %s" % [sources.keys()])
    t.check(not frost_spy.calls.any(func(c) -> bool: return c[1] == &"ai"), "The AI must never write the player's input")
    t.check(not bot_spy.presses(&"ai").is_empty(), "The AI must act through presses")
    t.free_node(arena)

# --- 2. Temps de réaction par niveau ---------------------------------------------------

func _test_reaction(level: String) -> void:
    var nodes: Array = await _arena()
    var arena: Node3D = nodes[0]
    var frost: CharacterBody3D = nodes[1]
    var bot: CharacterBody3D = nodes[2]
    var spy := SpyInput.new()
    bot.input = spy
    bot.ai_profile = _profile(level)
    var profile: Resource = bot.ai.profile
    var reaction: int = profile.reaction_ticks
    t.check(bot.ai_reaction_ticks == reaction, "%s: ai_reaction_ticks proxies the profile" % level)
    # Isoler la réaction : pas de spécial ni d'erreur ; elle tient sa distance (garde).
    profile.special_chance = 0.0
    profile.mistake_chance = 0.0
    # a) Attaque : l'adversaire entre à portée au tick E.
    _place(frost, bot, -6.0, 4.0)
    await t.ticks(reaction + 5)
    frost.global_position.x = bot.global_position.x - 1.2
    bot.ai_enabled = true
    var entered := Engine.get_physics_frames()
    var attacked := await t.wait_until(func() -> bool: return not spy.presses(&"ai", FighterInput.ATTACK).is_empty(), reaction + 90)
    var first: Array = spy.presses(&"ai")
    t.check(attacked, "%s: the AI must attack an opponent in range" % level)
    if not first.is_empty():
        t.check(first[0][0] - entered >= reaction, "%s: first action %d ticks after the opponent arrived, reaction is %d" % [level, first[0][0] - entered, reaction])
    # b) Garde : l'adversaire, à 2 m, lance un X au tick T. L'IA reste active (ses
    # décisions d'agressivité sont prises), elle tient sa distance de 2 m.
    profile.guard_chance = 1.0
    profile.parry_chance = 0.0
    profile.aggression = 0.0
    profile.preferred_distance = 2.0
    await t.ticks(45)
    _place(frost, bot, -2.0, 0.0)
    frost.facing = 1.0
    # Le temps de finir sa chaîne en cours et de voir la nouvelle position.
    await t.wait_until(func() -> bool: return not bot.combat.is_attacking(), 90)
    await t.ticks(reaction + 5)
    spy.calls.clear()
    frost.input.tap(SRC, FighterInput.ATTACK)
    var swung := Engine.get_physics_frames()
    var guarded := await t.wait_until(func() -> bool: return not spy.presses(&"ai", FighterInput.GUARD).is_empty(), reaction + 30)
    t.check(guarded, "%s: with guard_chance 1 the AI must guard a visible attack" % level)
    var guards: Array = spy.presses(&"ai", FighterInput.GUARD)
    if not guards.is_empty():
        t.check(guards[0][0] - swung >= reaction, "%s: guard %d ticks after the swing, reaction is %d" % [level, guards[0][0] - swung, reaction])
    t.free_node(arena)

# --- 3. Difficile : spéciaux, garde, parade ------------------------------------------

func _play_scripted(level: String, ai_seed: int, player_seed: int, ticks: int) -> Dictionary:
    var nodes: Array = await _arena()
    var arena: Node3D = nodes[0]
    var frost: CharacterBody3D = nodes[1]
    var bot: CharacterBody3D = nodes[2]
    var spy := SpyInput.new()
    bot.input = spy
    bot.ai_profile = _profile(level)
    bot.ai.reseed(ai_seed)
    bot.ai_enabled = true
    var out := {&"specials": 0, &"blocked": 0, &"parried": 0}
    bot.special_started.connect(func(_f) -> void: out[&"specials"] += 1)
    bot.combat.hit_resolved.connect(func(_f, hit) -> void:
        if hit.result == CombatTypes.Result.BLOCKED:
            out[&"blocked"] += 1
        elif hit.result == CombatTypes.Result.PARRIED:
            out[&"parried"] += 1)
    var rng := RandomNumberGenerator.new()
    rng.seed = player_seed
    for i in ticks:
        if arena.match_finished:
            break
        _drive_player(frost, bot, rng)
        await physics_frame
    out[&"log"] = spy.calls.filter(func(c) -> bool: return c[1] == &"ai").map(func(c) -> Array: return [c[0] - spy.calls[0][0], c[2], c[3]])
    out[&"end"] = [bot.global_position.snapped(Vector3.ONE * 0.001), frost.global_position.snapped(Vector3.ONE * 0.001), bot.health, frost.health]
    out[&"counters"] = bot.ai.counters.duplicate()
    t.free_node(arena)
    return out

func _test_hard_uses_kit() -> void:
    var specials := 0
    var defended := 0
    var parried := 0
    # Combats à graines fixes, jusqu'à ce que les trois usages soient constatés (borné).
    for game in 6:
        var result: Dictionary = await _play_scripted("hard", 7919 * (game + 1), game + 1, 1800)
        specials += result[&"specials"]
        defended += result[&"blocked"] + result[&"parried"]
        parried += result[&"parried"]
        if specials >= 1 and defended >= 1 and parried >= 1:
            break
    t.check(specials >= 1, "Hard must use its Y specials (%d)" % specials)
    t.check(defended >= 1, "Hard must guard or parry the scripted player (%d)" % defended)
    t.check(parried >= 1, "Hard must land at least one parry (%d)" % parried)

# --- 4. Déterminisme -------------------------------------------------------------------

func _test_determinism() -> void:
    var first: Dictionary = await _play_scripted("hard", 1234, 9, 600)
    var second: Dictionary = await _play_scripted("hard", 1234, 9, 600)
    t.check(first[&"log"].size() > 100, "The determinism run must record AI decisions")
    t.check(first[&"log"] == second[&"log"], "Same seed, same inputs: identical AI intents")
    t.check(first[&"end"] == second[&"end"] and first[&"counters"] == second[&"counters"], "Same seed: identical outcome %s / %s" % [first[&"end"], second[&"end"]])
    var other: Dictionary = await _play_scripted("hard", 4321, 9, 600)
    t.check(other[&"log"] != first[&"log"], "Another seed must change the AI decisions")

# --- 5. Mannequin ----------------------------------------------------------------------

func _training(behavior: String) -> Resource:
    return load("res://data/ai/training_%s.tres" % behavior)

func _test_dummies() -> void:
    var nodes: Array = await _arena()
    var arena: Node3D = nodes[0]
    var frost: CharacterBody3D = nodes[1]
    var bot: CharacterBody3D = nodes[2]
    var spy := SpyInput.new()
    bot.input = spy
    var attacks := []
    bot.attack_started.connect(func(_f) -> void: attacks.append(Engine.get_physics_frames()))
    var results := []
    bot.combat.hit_resolved.connect(func(_f, hit) -> void: results.append(hit.result))
    bot.training = _training("idle")
    bot.ai_enabled = true
    # Immobile : aucune action, aucune dérive.
    var home: float = bot.spawn_position.x
    _place(frost, bot, home - 5.0, home)
    await t.ticks(5)
    var x0: float = bot.global_position.x
    spy.calls.clear()
    await t.ticks(120)
    t.check(spy.presses(&"ai").is_empty() and attacks.is_empty(), "Idle dummy must not act")
    t.check(absf(bot.global_position.x - x0) < 0.05, "Idle dummy must not move")
    # Saute : sauts réguliers, sans attaque.
    bot.training = _training("jump")
    var jumps := 0
    var was_rising := false
    for i in 180:
        await physics_frame
        var rising: bool = bot.velocity.y > 1.0
        if rising and not was_rising:
            jumps += 1
        was_rising = rising
    t.check(jumps >= 2 and attacks.is_empty(), "Jump dummy must jump repeatedly without attacking (%d jumps)" % jumps)
    # Garde : les X du joueur sont gardés.
    bot.training = _training("guard")
    await t.settle(bot)
    _place(frost, bot, home - 1.1, home)
    frost.facing = 1.0
    await t.ticks(10)
    t.check(bot.combat.guard.is_guarding(), "Guard dummy must hold its guard")
    results.clear()
    for i in 60:
        if i % 20 == 0:
            frost.input.tap(SRC, FighterInput.ATTACK)
        await physics_frame
    t.check(results.has(CombatTypes.Result.BLOCKED) and not results.has(CombatTypes.Result.HIT), "Guard dummy must block the player's attacks: %s" % [results])
    # Attaque en boucle : X réguliers, tourné vers le joueur, sans se déplacer.
    bot.training = _training("attack")
    _place(frost, bot, home + 1.0, home)  # joueur derrière le mannequin (qui regarde à gauche)
    frost.health = 100
    attacks.clear()
    var bx: float = bot.global_position.x
    await t.ticks(150)
    t.check(attacks.size() >= 3, "Attack-loop dummy must attack repeatedly (%d)" % attacks.size())
    t.check(frost.health < 100, "Attack-loop dummy must turn towards the player and hit")
    t.check(absf(bot.global_position.x - bx) < 0.6, "Attack-loop dummy must stay in place")
    # PV infinis (mannequin et joueur) et remplissage.
    bot.training = _training("idle")
    await t.ticks(5)
    bot.receive_hit(500, 0.0)
    frost.receive_hit(500, 0.0)
    await t.ticks(2)
    t.check(not bot.defeated_state and bot.health >= 1 and not frost.defeated_state and frost.health >= 1, "Infinite health: no KO for dummy nor player")
    t.check(not arena.match_finished, "Infinite health: the round goes on")
    var config: Resource = bot.ai.training
    await t.ticks(config.refill_delay_ticks + 30)
    t.check(bot.health == bot.stats.max_health and frost.health == frost.stats.max_health, "Health refills after the refill delay")
    # Retour en place.
    await t.settle(bot)
    bot.global_position.x = bot.spawn_position.x - 3.0
    var back := await t.wait_until(func() -> bool: return absf(bot.global_position.x - bot.spawn_position.x) < 0.1, config.reset_delay_ticks + 60)
    t.check(back, "Dummy must return to its spawn position")
    # Sans configuration : plus de mannequin, IA de combat.
    bot.training = null
    t.check(bot.ai.training == null, "Clearing training restores the fighting AI")
    t.free_node(arena)
