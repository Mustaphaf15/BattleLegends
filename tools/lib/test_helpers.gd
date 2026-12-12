extends RefCounted

## Mini-harnais commun des suites headless (issue #7, PROPOSITION de la phase 1).
## Voir docs/architecture/MODULAR_PLAN.md §4.2. Auto-test : tools/test_harness.gd.
##
## Volontairement hors de tools/test_*.gd : run_tests.sh exécute chaque fichier de ce
## motif comme suite SceneTree, et ce RefCounted y ferait échouer la suite.
##
## Usage depuis une suite (extends SceneTree) :
##     const TestHelpers = preload("res://tools/lib/test_helpers.gd")
##     var t := TestHelpers.new(self, "Motor")
##     var arena := t.instance_arena()          # IA du bot coupée avant add_child
##     t.check(await t.settle(arena.get_node("Frost")), "Frost must land")
##     t.free_node(arena)
##     t.finish()                               # "Motor tests: PASS (...)", puis quit()

const ARENA_3D := "res://scenes/arena_3d.tscn"

var tree: SceneTree
var suite_name: String
var failures := 0
var checks := 0
## false : un échec est compté sans push_error (réservé à l'auto-test du harnais).
var report_failures := true

func _init(scene_tree: SceneTree, name: String) -> void:
    tree = scene_tree
    suite_name = name

## Compte la vérification ; en cas d'échec, push_error (détecté par run_tests.sh).
func check(condition: bool, description: String) -> bool:
    checks += 1
    if not condition:
        failures += 1
        if report_failures:
            push_error(description)
    return condition

## Attend exactement `count` ticks physiques.
func ticks(count: int) -> void:
    for _i in count:
        await tree.physics_frame

## Attend qu'une condition soit vraie, au plus `max_ticks` ticks physiques.
## Préférer à un nombre fixe de ticks : le test ne dépend plus du calibrage.
func wait_until(condition: Callable, max_ticks: int) -> bool:
    for _i in max_ticks:
        if condition.call():
            return true
        await tree.physics_frame
    return bool(condition.call())

## Attend qu'un combattant repose sur un support (borné).
func settle(fighter: CharacterBody3D, max_ticks := 180) -> bool:
    return await wait_until(func() -> bool: return fighter.is_on_floor(), max_ticks)

## Instancie l'arène 3D active. L'IA du bot est réglée AVANT l'entrée dans l'arbre,
## donc aucun tick d'IA ne s'exécute si ai_enabled est false.
func instance_arena(ai_enabled := false) -> Node3D:
    var arena: Node3D = load(ARENA_3D).instantiate()
    var bot := arena.get_node_or_null("Bot")
    if bot != null:
        bot.ai_enabled = ai_enabled
    tree.root.add_child(arena)
    return arena

func free_node(node: Node) -> void:
    if is_instance_valid(node):
        node.free()

## Imprime la ligne attendue par run_tests.sh ("<suite> tests: PASS|FAIL") et quitte.
func finish() -> void:
    print("%s tests: %s (%d failures / %d checks)" % [suite_name, "PASS" if failures == 0 else "FAIL", failures, checks])
    tree.quit(0 if failures == 0 else 1)
