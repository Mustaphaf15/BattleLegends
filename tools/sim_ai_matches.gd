extends SceneTree
## Métriques de l'IA (issue #15) — outil HORS SUITE (nom hors motif tools/test_*.gd).
## Joue N combats complets par niveau sur scenes/arena_3d.tscn et affiche, du point de vue
## de l'IA (Cinder Warden) : taux de victoire, dégâts infligés et reçus, durée, et les
## décisions défensives (gardes, parades, spéciaux). Résultats : docs/design/AI_LEVELS.md.
##
## Usage (depuis la racine du projet, toujours avec --fixed-fps 60) :
##   timeout 1800 $GODOT_BIN --headless --fixed-fps 60 --path . -s tools/sim_ai_matches.gd \
##       -- --matches=10 --mode=scripted --levels=easy,normal,hard --max-seconds=90 --seed=1
## Modes :
##   scripted  Frost est un « joueur scripté simple » : il avance, martèle X dès qu'il est à
##             portée (probabilité 0,2 par tick, soit une pression tous les 5 ticks en
##             moyenne, à rythme irrégulier), saute si l'IA est au-dessus. Il ne garde
##             jamais ; à distance (2,5 à 7 m), il lance parfois son projectile (Y neutre).
##             Perception sans retard (avantage au joueur).
##   Niveau « classic » : aucun profil (IA historique S3, défaut d'un Bot sans ai_profile).
##   mirror    Frost est aussi une IA, du niveau --opponent (défaut : normal).
## Chaque combat a sa graine (--seed + index) : la série est reproductible.

const FighterInput = preload("res://scripts/input/fighter_input.gd")
const CombatTypes = preload("res://scripts/combat/combat_types.gd")
const ARENA := "res://scenes/arena_3d.tscn"
const SRC := &"script"

var matches := 10
var mode := "scripted"
var levels: PackedStringArray = ["easy", "normal", "hard"]
var opponent_level := "normal"
var max_seconds := 90
var base_seed := 1

func _initialize() -> void:
    for arg in OS.get_cmdline_user_args():
        var parts := arg.trim_prefix("--").split("=", true, 1)
        if parts.size() != 2:
            continue
        match parts[0]:
            "matches": matches = int(parts[1])
            "mode": mode = parts[1]
            "levels": levels = parts[1].split(",")
            "opponent": opponent_level = parts[1]
            "max-seconds": max_seconds = int(parts[1])
            "seed": base_seed = int(parts[1])
    call_deferred("run")

func run() -> void:
    print("sim_ai_matches : mode=%s, %d combats par niveau, %d s max, graine %d" % [mode, matches, max_seconds, base_seed])
    print("| Niveau | Victoires IA | Défaites IA | Nuls | Dégâts infligés (moy.) | Dégâts reçus (moy.) | Durée moy. (s) | Coups gardés | Parades réussies | Spéciaux lancés | Gardes décidées | Parades tentées | Ripostes | Erreurs |")
    print("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
    for level in levels:
        var total := {&"win": 0, &"loss": 0, &"draw": 0, &"dealt": 0, &"taken": 0, &"ticks": 0, &"blocked": 0, &"parried": 0, &"specials": 0,
                &"guards": 0, &"parries": 0, &"counters": 0, &"mistakes": 0}
        for index in matches:
            var result: Dictionary = await _play(level, base_seed + index)
            for key in result:
                total[key] += result[key]
        var n := float(maxi(matches, 1))
        print("| %s | %d | %d | %d | %.1f | %.1f | %.1f | %d | %d | %d | %d | %d | %d | %d |" % [level, total[&"win"], total[&"loss"], total[&"draw"],
                total[&"dealt"] / n, total[&"taken"] / n, total[&"ticks"] / n / CombatTypes.TICK_RATE,
                total[&"blocked"], total[&"parried"], total[&"specials"],
                total[&"guards"], total[&"parries"], total[&"counters"], total[&"mistakes"]])
    quit(0)

func _play(level: String, match_seed: int) -> Dictionary:
    var arena: Node3D = load(ARENA).instantiate()
    arena.persist_touch_config = false
    arena.pause_on_focus_loss = false
    var bot: CharacterBody3D = arena.get_node("Bot")
    var frost: CharacterBody3D = arena.get_node("Frost")
    # « classic » : aucun profil, IA historique (S3).
    bot.ai_profile = null if level == "classic" else load("res://data/ai/%s.tres" % level)
    bot.ai_enabled = true
    if mode == "mirror":
        frost.player_controlled = false
        frost.ai_profile = load("res://data/ai/%s.tres" % opponent_level)
    root.add_child(arena)
    bot.ai.reseed(match_seed * 7919)
    if mode == "mirror":
        frost.ai.reseed(match_seed * 104729)
    var result := {&"win": 0, &"loss": 0, &"draw": 0, &"dealt": 0, &"taken": 0, &"ticks": 0, &"blocked": 0, &"parried": 0, &"specials": 0}
    bot.combat.hit_resolved.connect(func(_f, hit) -> void:
        if hit.result == CombatTypes.Result.BLOCKED:
            result[&"blocked"] += 1
        elif hit.result == CombatTypes.Result.PARRIED:
            result[&"parried"] += 1)
    bot.special_started.connect(func(_f) -> void: result[&"specials"] += 1)
    var rng := RandomNumberGenerator.new()
    rng.seed = match_seed
    var limit := max_seconds * CombatTypes.TICK_RATE
    var tick := 0
    while tick < limit and not arena.match_finished:
        if mode == "scripted":
            _drive_player(frost, bot, tick, rng)
        await physics_frame
        tick += 1
    result[&"ticks"] = tick
    for key in [&"guards", &"parries", &"counters", &"mistakes"]:
        result[key] = bot.ai.counters[key]
    result[&"dealt"] = frost.stats.max_health - frost.health
    result[&"taken"] = bot.stats.max_health - bot.health
    if frost.defeated_state:
        result[&"win"] = 1
    elif bot.defeated_state:
        result[&"loss"] = 1
    else:
        result[&"draw"] = 1
    arena.free()
    await process_frame
    return result

## Joueur scripté simple : avance, martèle X à portée, saute vers une IA en hauteur.
func _drive_player(frost: CharacterBody3D, bot: CharacterBody3D, tick: int, rng: RandomNumberGenerator) -> void:
    var gap: Vector3 = bot.global_position - frost.global_position
    var axis := 0.0
    if absf(gap.x) > 1.1:
        axis = signf(gap.x)
    if absf(gap.x) <= 1.4 and absf(gap.y) <= 0.9 and rng.randf() < 0.2:
        # Pousse vers l'IA en frappant (se retourne si besoin), comme un joueur.
        axis = signf(gap.x) if signf(gap.x) != frost.facing else 0.0
        frost.input.tap(SRC, FighterInput.ATTACK)
    elif absf(gap.x) > 2.5 and absf(gap.x) < 7.0 and absf(gap.y) < 0.9 and signf(gap.x) == frost.facing \
            and frost.combat.specials.cooldown_left(&"neutral") <= 0 and rng.randf() < 0.04:
        # Y neutre (projectile) à distance, stick au neutre.
        axis = 0.0
        frost.input.tap(SRC, FighterInput.SPECIAL)
    elif gap.y > 1.0 and frost.is_on_floor() and rng.randf() < 0.05:
        frost.input.tap(SRC, FighterInput.JUMP)
    frost.input.set_axis(SRC, Vector2(axis, 0.0))
