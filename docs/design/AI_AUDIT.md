# Audit de l'IA — Battle Legends (issue #15)

> Rédigé le 2026-12-13, base `main` d5785ec, avant toute modification.
> Suite : [AI_LEVELS.md](AI_LEVELS.md) (niveaux et métriques) et [AI_TRAINING.md](AI_TRAINING.md) (mode entraînement).
> Toutes les valeurs proposées sont des **PROPOSITIONS** réglables dans `data/ai/*.tres`.

## 1. Ce que fait l'IA aujourd'hui (d5785ec)

L'IA tient en une fonction, `_ai_axis()` (`scripts/fighter_3d.gd`, l. 233-284), plus cinq champs `ai_*` sur le combattant. Elle s'exécute à chaque tick, après `combat.tick_timers()` et avant `input.consume()`. Elle écrit sous la source `&"ai"` du `FighterInput` du Bot (contrat de combat §4).

| Étape | Comportement | Source |
|---|---|---|
| Activation | `ai_enabled` (export, vrai par défaut) et `player_controlled = false`. Sinon, l'axe vaut 0. | `_physics_process` |
| Cible | `opponent.global_position`, lue **au tick même**. | l. 236 |
| Marche-pied | Si la cible est plus haute qu'un saut, choisit la `StaticBody3D` sœur la plus proche et atteignable, et la vise d'abord. | l. 238-255 |
| Orientation | **Écrit `facing` directement** vers la cible. | l. 257-258 |
| Saut | Au sol, cible plus haute de 0,6 m : contourne une plateforme qui bloque le saut (raycast de plafond), puis `tap(JUMP)`. Délai de 0,9 s, en **secondes flottantes**. | l. 259-276 |
| Attaque | Si \|dx\| ≤ 1,5 et \|dy\| ≤ 0,9, incrémente `ai_range_ticks`. Après `ai_reaction_ticks` (12, #41) ticks **consécutifs** à portée, `tap(ATTACK)` à chaque tick. Le compteur repart de 0 hors de portée. | l. 277-283 |
| Déplacement | `signf(gap.x)` tant que \|gap.x\| > 0,4 m. Sinon 0. | l. 284 |

Elle n'utilise que X neutre (qui s'enchaîne en X1→X2→X3 grâce au tampon), A et le stick horizontal. Elle n'utilise ni B (garde, parade), ni Y (spéciaux), ni Haut/Bas+X, ni X aérien volontaire.

## 2. Écarts avec l'issue #15

| Attendu (#15 et consignes S4) | Constat d5785ec |
|---|---|
| IA de plusieurs niveaux | Un seul comportement. Le seul réglage est `ai_reaction_ticks`. |
| Le bot ne triche pas | Pas de lecture de l'entrée du joueur. En revanche : écriture directe de `facing` (§3, T1), et perception instantanée des positions (T2, T3). |
| Passer par le même `FighterInput` qu'un joueur | Oui pour l'axe, A et X. Non pour l'orientation (T1). |
| Mode entraînement (mannequins, paramètres) | Absent. |
| Enchaînement Arcade | Absent. Il dépend de la sélection de mode (#14), donc hors du périmètre de cette PR. |
| Métriques et tests | `test_bot.gd` (poursuite, saut, marche-pied, victoire autonome) et `test_fairness.gd` (temps de réaction). Pas de simulation de combats ni de taux de victoire (TEST_MATRIX GRD-08, COMBAT_SPEC BAL-01/BAL-07). |
| Architecture (MODULAR_PLAN M4) | L'IA est mêlée à la façade : cinq champs `ai_*`, la logique dans `fighter_3d.gd`, un timer en secondes (C6). |
| Spécification (COMBAT_SPEC) | Distance de déclenchement fixée en dur (1,5 / 0,9), sans `.tres`. |

## 3. Ce que l'IA « sait » qu'un humain ne saurait pas

| # | Connaissance ou action | Avant (d5785ec) | Après (#15) |
|---|---|---|---|
| T1 | **Se retourne sans passer par l'entrée** : elle écrit `facing`. | Triche de contrat : elle peut faire face instantanément, même immobile. | Supprimé. Pour se retourner, elle pousse le stick vers la cible au moment de X, comme un joueur. Le combat oriente alors le coup. |
| T2 | **Position exacte de l'adversaire à chaque tick** pour la poursuite. | Aucun retard. | Elle voit l'adversaire tel qu'il était il y a `reaction_ticks` ticks (`AiPerception`). |
| T3 | **Sortie de portée connue instantanément** : le compteur repart à 0 dès que le joueur recule, donc elle ne frappe jamais dans le vide. | Avantage net. | Elle frappe sur ce qu'elle a vu : si le joueur esquive pendant sa réaction, elle frappe dans le vide, comme un humain. |
| T4 | Réaction **après 12 ticks**, mais **X à chaque tick ensuite**, donc des annulations X1→X2→X3 au premier tick possible. | Comparable au tampon X de 6 ticks d'un joueur qui martèle. Conservé pour le profil historique. | Facile et Normal espacent leurs X (`attack_interval_ticks` 30 et 20) ; Difficile martèle comme avant. |
| T5 | Connaît le décor : plateformes sœurs, raycast de plafond. | Équivaut à voir l'arène. Accepté. | Inchangé (lecture seule). |
| T6 | Ne lit **pas** l'entrée du joueur, son tampon ni son RNG. | Conforme. | Conforme, et vérifié par `test_ai.gd` : analyse du source, et un espion d'entrée qui prouve qu'elle n'écrit jamais dans celle du joueur. |

**Connaissance assumée après #15** (documentée dans `scripts/ai/ai_perception.gd`) :
- Les **données de frame publiques** des coups adverses VUS : startup restante, vitesse et point d'apparition d'un projectile. Un joueur les apprend en jouant. Seuls les niveaux qui parent les utilisent, pour estimer l'instant de l'impact.
- Son **propre état** sans délai : blockstun, parade réussie, recharges. Un joueur sent aussi ce qui arrive à son personnage.

## 4. Ce qui change dans le code

```
Fighter (fighter_3d.gd, façade)
├── Motor, Combat (inchangés)
└── AI                      scripts/ai/fighter_ai.gd        FighterAI : source &"ai"
    └── TrainingRules       scripts/ai/training_rules.gd    règles de mode (mannequin seulement)
scripts/ai/ai_profile.gd       AiProfile (Resource)       data/ai/easy|normal|hard.tres
scripts/ai/ai_perception.gd    perception retardée (lecture seule)
scripts/ai/training_config.gd  TrainingConfig (Resource)  data/ai/training_*.tres
```

- **Branchement dans `fighter_3d.gd`** : exports `ai_profile` et `training`, propriété `ai` (création paresseuse du nœud « AI »), appel `ai.think(can_act)` au même endroit du tick que l'ancien `_ai_axis()`, et `ai.reset()` dans `reset_fighter()`.
  - `ai_enabled` reste un export.
  - `ai_reaction_ticks` devient un proxy vers `ai.profile.reaction_ticks`. `test_fairness.gd` le lit.
  - `_ai_axis()` et les champs `ai_jump_cooldown`, `ai_range_ticks`, `ai_takeoff_x` et `ai_step_platform` sont supprimés. Aucun test ni outil ne les utilisait.
- **L'IA n'écrit que dans `body.input`**, sous `&"ai"` : `set_axis`, `press`, `release`, `tap`. Elle lit son combattant, son adversaire et le décor. `TrainingRules` écrit la vie et la position, mais c'est une règle de mode, comme la fin de manche de l'arène, et elle n'existe que pour un mannequin.
- **Aucun fichier de `scripts/combat`, `scripts/fighter`, `scripts/input` ni `scenes/` n'est modifié.** La scène `arena_3d.tscn` n'est pas touchée : le Bot n'a pas de profil, donc il garde l'IA historique (§5).

## 5. Comportement par défaut et tests existants

Un combattant **sans profil** (`ai_profile` vide, cas du Bot de `arena_3d.tscn`) utilise les valeurs par défaut d'`AiProfile`, appelées « classique ». Elles reproduisent l'IA d5785ec : réaction de 12 ticks, poursuite jusqu'à 0,4 m, X à chaque tick à portée, mêmes sauts et marche-pieds, ni garde ni spécial. Différences voulues, toutes liées à l'équité (§3) :

1. Elle ne fixe plus `facing` (T1).
2. Elle poursuit et frappe sur la position **vue** (T2, T3). En début de manche, elle ne voit rien pendant 12 ticks et reste donc immobile 0,2 s.
3. Le délai entre deux sauts passe en ticks entiers (54, soit 0,9 s), conformément à la règle des timers en ticks.

**Aucun test existant n'est modifié.** `test_bot.gd` et `test_fairness.gd` passent tels quels, ainsi que toute la suite (voir la PR). En simulation contre le joueur scripté, le profil classique gagne 10 combats sur 10 ([AI_LEVELS.md](AI_LEVELS.md)) : il est plus fort que le niveau Normal proposé.
