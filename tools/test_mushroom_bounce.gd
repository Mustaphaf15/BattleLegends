extends SceneTree

## Issue #13 : rebond des champignons (scripts/mushroom.gd), sur la vraie scène 3D.
## 1. Hauteur fixe : le sommet du rebond ne dépend pas de la hauteur de chute ni de
##    l'arrivée (posé sur le chapeau ou en descente), et vaut `predicted_apex()`.
## 2. Symétrie : Frost et Cinder Warden, sur le champignon gauche comme sur le droit,
##    atteignent exactement le même sommet.
## 3. Aucun aléa : deux séries identiques donnent les mêmes valeurs au bit près.
## 4. Retour : écrasement visuel du chapeau qui revient au repos, son demandé à SfxBank.

const SfxBank = preload("res://scripts/audio/sfx_bank.gd")
const DROPS := [0.4, 2.0, 5.0]

var failures := 0
var arena: Node3D

func check(condition: bool, description: String) -> void:
    if not condition:
        failures += 1
        push_error(description)

func _initialize() -> void:
    call_deferred("run_tests")

func run_tests() -> void:
    arena = load("res://scenes/arena_3d.tscn").instantiate()
    arena.persist_touch_config = false
    arena.pause_on_focus_loss = false
    arena.get_node("Bot").ai_enabled = false
    root.add_child(arena)
    await physics_frame
    await physics_frame
    var frost = arena.get_node("Frost")
    var bot = arena.get_node("Bot")
    var left = arena.get_node("Forest/MushroomLeft")
    var right = arena.get_node("Forest/MushroomRight")
    var expected: float = left.predicted_apex(frost.stats.gravity)
    check(is_equal_approx(expected, right.predicted_apex(bot.stats.gravity)), "Both mushrooms predict the same apex")
    check(expected > 0.5 + 3.0, "The bounce clears the main floor by more than 3 m (apex %.2f)" % expected)
    var series := []
    for run in 2:
        var values := []
        for fighter in [frost, bot]:
            for mushroom in [left, right]:
                for drop in DROPS:
                    values.append(await _bounce_apex(fighter, mushroom, drop))
        series.append(values)
    var first: Array = series[0]
    for index in first.size():
        # Same apex for every case (fixed height); the tick-by-tick prediction matches it
        # within the physics safe margin.
        check(absf(first[index] - first[0]) < 0.0001, "Apex %d = %.5f differs from %.5f (fixed height, both fighters, both sides)" % [index, first[index], first[0]])
        check(absf(first[index] - expected) < 0.01, "Apex %d = %.4f, predicted %.4f" % [index, first[index], expected])
    check(series[0] == series[1], "Two identical series must give bit-identical apexes (no randomness)")
    # Landing first, then a fresh bounce from rest on the cap (floor contact case).
    frost.global_position = Vector3(left.global_position.x, left.cap_top() + 0.05, 0.0)
    frost.velocity = Vector3.ZERO
    left.last_bounce.clear()
    left.occupants.clear()
    # Squash and sound on a real bounce.
    var count: int = left.bounce_count
    var squashed := false
    var rest_after := false
    left.last_sfx = &""
    for tick in 40:
        await physics_frame
        if left.bounce_count > count and left.get_node("Cap").scale.y < 0.9:
            squashed = true
        if squashed and left.get_node("Cap").scale.is_equal_approx(Vector3.ONE):
            rest_after = true
    check(squashed, "The cap squashes on a bounce")
    check(rest_after, "The cap returns to rest after the squash")
    check(left.last_sfx == left.bounce_sfx and SfxBank.stream(left.bounce_sfx) != null, "The bounce asks SfxBank for its sound")
    arena.free()
    print("Mushroom bounce apex: measured %.4f, predicted %.4f" % [first[0], expected])
    print("Mushroom bounce tests: ", "PASS" if failures == 0 else "FAIL", " (", failures, " failures)")
    quit(0 if failures == 0 else 1)

## Drops `fighter` from `drop` m above the cap of `mushroom`, returns the bounce apex.
func _bounce_apex(fighter, mushroom, drop: float) -> float:
    var other = arena.get_node("Bot") if fighter == arena.get_node("Frost") else arena.get_node("Frost")
    other.global_position = Vector3(0.0, 0.6, 0.0)
    other.velocity = Vector3.ZERO
    mushroom.last_bounce.clear()
    mushroom.occupants.clear()
    fighter.global_position = Vector3(mushroom.global_position.x, mushroom.cap_top() + drop, 0.0)
    fighter.velocity = Vector3.ZERO
    var count: int = mushroom.bounce_count
    var apex := -100.0
    for tick in 150:
        await physics_frame
        if mushroom.bounce_count > count:
            apex = maxf(apex, fighter.global_position.y)
            if fighter.velocity.y < 0.0:
                break
    check(mushroom.bounce_count == count + 1, "%s must bounce once on %s (drop %.1f)" % [fighter.name, mushroom.name, drop])
    fighter.global_position = fighter.spawn_position
    fighter.velocity = Vector3.ZERO
    for tick in 4:
        await physics_frame
    return apex
