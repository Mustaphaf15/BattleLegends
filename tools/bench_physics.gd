extends SceneTree
## BENCHMARK physique headless (QA, issues #5 #20). HORS SUITE : ce n'est pas un
## `test_*.gd`, `tools/run_tests.sh` ne le lance pas et il n'a pas de seuil PASS/FAIL.
##
## Ce qu'il mesure : le temps CPU (horloge murale du thread principal) passé dans
## chaque tick physique de `scenes/arena_3d.tscn`, avec les DEUX combattants pilotés
## par l'IA (Frost passe en IA pour le benchmark), sur l'hôte qui l'exécute.
## Ce qu'il NE mesure PAS : le GPU, le rendu (le mode headless utilise un rendu factice),
## ni les performances sur téléphone. Un chiffre de ce script ne vaut jamais
## validation sur appareil Android réel.
##
## Usage (depuis la racine du projet, une seule instance Godot à la fois) :
##   timeout 300 $GODOT_BIN --headless --fixed-fps 60 --path . -s tools/bench_physics.gd -- --seconds=60
## `--fixed-fps 60` est requis : un tick physique exactement par image, delta fixe.
## Options : --seconds=N (temps de jeu simulé, 30 par défaut), --warmup=N (ticks ignorés, 120).
##
## Charge simulée : l'IA de chaque combattant poursuit et attaque l'autre. Comme elle ne saute
## que si sa cible est plus haute, le benchmark ajoute des sauts et doubles sauts périodiques
## par la source d'entrée `&"bench"` (API du contrat, comme les tests), afin d'exercer aussi
## la gravité et les plateformes traversables.

const FighterInput = preload("res://scripts/input/fighter_input.gd")

var seconds := 30.0
var warmup_ticks := 120
var arena: Node3D
var frost: CharacterBody3D
var bot: CharacterBody3D

var _measuring := false
var _tick_start := 0
var _frame_start := 0
var _physics_in_frame := 0
var _multi_step_frames := 0
var tick_us := PackedFloat64Array()
var frame_us := PackedFloat64Array()

func _initialize() -> void:
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--seconds="):
            seconds = maxf(arg.get_slice("=", 1).to_float(), 1.0)
        elif arg.begins_with("--warmup="):
            warmup_ticks = maxi(arg.get_slice("=", 1).to_int(), 0)
    call_deferred("run")

## physics_frame est émis juste avant les _physics_process des nœuds, process_frame
## juste avant les _process : l'écart couvre les scripts physiques + le pas du
## PhysicsServer3D. Avec --fixed-fps 60, il y a exactement un tick par image.
func _on_physics_frame() -> void:
    _tick_start = Time.get_ticks_usec()
    _physics_in_frame += 1

func _on_process_frame() -> void:
    var now := Time.get_ticks_usec()
    if _measuring:
        if _physics_in_frame == 1:
            tick_us.append(float(now - _tick_start))
        elif _physics_in_frame > 1:
            _multi_step_frames += 1
        if _frame_start > 0:
            frame_us.append(float(now - _frame_start))
    _frame_start = now
    _physics_in_frame = 0

## Temps CPU du processus (tous threads, utime + stime) lu dans /proc, en secondes.
## Retourne -1 hors Linux.
func _process_cpu_seconds() -> float:
    # Fichier procfs de taille nulle : lire ligne par ligne, pas get_file_as_string.
    var file := FileAccess.open("/proc/self/stat", FileAccess.READ)
    if file == null:
        return -1.0
    var stat := file.get_line()
    if stat.is_empty():
        return -1.0
    # Les champs après le nom de commande (entre parenthèses) : utime = 14, stime = 15.
    var fields := stat.substr(stat.rfind(")") + 2).split(" ")
    if fields.size() < 13:
        return -1.0
    return (fields[11].to_float() + fields[12].to_float()) / 100.0  # USER_HZ = 100 sur Linux.

static func _stats(values: PackedFloat64Array) -> Dictionary:
    var sorted := values.duplicate()
    sorted.sort()
    var total := 0.0
    for v in sorted:
        total += v
    var n := sorted.size()
    if n == 0:
        return {"n": 0, "mean": 0.0, "p50": 0.0, "p95": 0.0, "p99": 0.0, "max": 0.0, "total": 0.0}
    return {
        "n": n,
        "mean": total / n,
        "p50": sorted[int(ceil(0.50 * n)) - 1],
        "p95": sorted[int(ceil(0.95 * n)) - 1],
        "p99": sorted[int(ceil(0.99 * n)) - 1],
        "max": sorted[n - 1],
        "total": total,
    }

func run() -> void:
    if Engine.get_physics_ticks_per_second() != 60:
        push_warning("physics_ticks_per_second = %d (60 attendu)" % Engine.get_physics_ticks_per_second())
    arena = load("res://scenes/arena_3d.tscn").instantiate()
    arena.persist_touch_config = false
    arena.pause_on_focus_loss = false
    root.add_child(arena)
    frost = arena.get_node("Frost")
    bot = arena.get_node("Bot")
    # Frost devient une source IA comme le Bot (visuel conservé : choisi dans _ready).
    frost.player_controlled = false
    frost.ai_enabled = true
    bot.ai_enabled = true

    physics_frame.connect(_on_physics_frame)
    process_frame.connect(_on_process_frame)
    for i in range(warmup_ticks):
        await physics_frame

    var ticks := int(round(seconds * Engine.get_physics_ticks_per_second()))
    var rounds := 0
    var jumps := 0
    var airborne_ticks := 0
    var prev_vy := {frost: 0.0, bot: 0.0}
    var start_hp: int = frost.health + bot.health
    var damage := 0
    var cpu_start := _process_cpu_seconds()
    var wall_start := Time.get_ticks_usec()
    _measuring = true
    for i in range(ticks):
        # Sauts scriptés : Frost toutes les 90 ticks, le Bot toutes les 110, double saut 20 ticks après.
        for pair in [[frost, 90, 0], [bot, 110, 45]]:
            var phase: int = (i + pair[2]) % pair[1]
            if phase == 0 or phase == 20:
                pair[0].input.tap(&"bench", FighterInput.JUMP)
        await physics_frame
        var hp: int = frost.health + bot.health
        damage += maxi(start_hp - hp, 0)
        start_hp = hp
        for fighter in [frost, bot]:
            if not fighter.is_on_floor():
                airborne_ticks += 1
            # Impulsion de saut (sol ou aérien) : vy remonte brusquement au-delà de 8 m/s.
            if fighter.velocity.y > 8.0 and fighter.velocity.y > prev_vy[fighter] + 5.0:
                jumps += 1
            prev_vy[fighter] = fighter.velocity.y
        # Fin de manche : on relance pour garder deux combattants actifs.
        if arena.match_finished:
            rounds += 1
            arena.restart_match()
            start_hp = frost.health + bot.health
    await process_frame
    _measuring = false
    var wall_s := (Time.get_ticks_usec() - wall_start) / 1e6
    var cpu_end := _process_cpu_seconds()

    var t := _stats(tick_us)
    var f := _stats(frame_us)
    print("=== bench_physics (CPU hôte, headless : PAS une mesure GPU ni téléphone) ===")
    # OS.get_processor_name() échoue sur aarch64 Linux : on n'affiche que l'architecture.
    print("Godot %s | %s %s | %d threads logiques" % [Engine.get_version_info().string, OS.get_name(), Engine.get_architecture_name(), OS.get_processor_count()])
    print("Durée simulée : %.0f s = %d ticks à %d Hz (warmup %d ticks ignorés)" % [seconds, ticks, Engine.get_physics_ticks_per_second(), warmup_ticks])
    print("Activité : %d manches terminées, %d PV infligés, %d ticks-combattant en l'air, %d impulsions de saut" % [rounds, damage, airborne_ticks, jumps])
    print("Tick physique (µs) : n=%d moyenne=%.1f p50=%.1f p95=%.1f p99=%.1f max=%.1f" % [t.n, t.mean, t.p50, t.p95, t.p99, t.max])
    print("Image complète (µs) : n=%d moyenne=%.1f p95=%.1f max=%.1f" % [f.n, f.mean, f.p95, f.max])
    print("Budget à 60 Hz : 16667 µs/tick ; tick moyen = %.2f %% du budget" % (100.0 * t.mean / 16667.0))
    print("Temps total tick physique : %.3f s ; temps mural de la boucle : %.3f s (%.1fx temps réel)" % [t.total / 1e6, wall_s, seconds / maxf(wall_s, 0.001)])
    if cpu_start >= 0.0 and cpu_end >= 0.0:
        print("Temps CPU processus (utime+stime, tous threads, résolution 10 ms) : %.2f s, soit %.0f µs par tick" % [cpu_end - cpu_start, (cpu_end - cpu_start) * 1e6 / ticks])
    var load_file := FileAccess.open("/proc/loadavg", FileAccess.READ)
    if load_file != null:
        var load1 := load_file.get_line().get_slice(" ", 0).to_float()
        print("Charge système (loadavg 1 min) : %.2f pour %d threads logiques" % [load1, OS.get_processor_count()])
        if load1 > OS.get_processor_count():
            print("ATTENTION : hôte surchargé ; moyenne, p95, p99 et max incluent la préemption. Se fier à p50 et au temps CPU processus.")
    if _multi_step_frames > 0:
        print("ATTENTION : %d images avec plusieurs ticks (lancer avec --fixed-fps 60)" % _multi_step_frames)
    if rounds == 0 and damage == 0:
        print("ATTENTION : aucun coup porté, les IA ne se sont pas affrontées")
    print("bench: DONE")
    quit(0)
