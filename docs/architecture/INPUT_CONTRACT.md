# Contrat commun S1 — Commandes ↔ Combattant ↔ Physique

> Issues : #5 (physique et sauts), #6 (commandes Android), #7 (architecture). Rédigé le 2026-12-12 par l'orchestrateur, **avant** le lancement des agents A (#5) et B (#6).
> Implémentation de référence :
> - `scripts/input/fighter_input.gd`
> - `scripts/input/keyboard_input_source.gd`
> - le point d'entrée de `scripts/fighter_3d.gd`
>
> Tests : `tools/test_input_contract.gd`.
> Décisions de référence :
> - A = saut / double saut ;
> - X = attaque ;
> - **Y = attaque spéciale** ;
> - **B = garde maintenue + parade au timing** ;
> - joystick analogique.
>
> Spécification de gameplay : `docs/design/COMBAT_SPEC.md` (PR #23).

## 1. Problème résolu

Avant S1, chaque source écrivait directement dans des champs du combattant :
- `move_input` et `jump_requested` depuis l'UI ;
- le clavier était lu directement dans `fighter_3d.gd` ;
- l'IA écrivait `jump_requested` et appelait `request_attack()`.

Conséquences :
- un saut demandé hors d'un tick au sol est perdu ;
- les sources s'écrasent mutuellement, par exemple deux boutons qui écrivent `move_input` ;
- B et Y ne sont que des poses ;
- le tactile se déclenche au relâchement.

Aucune séparation ne permet de travailler en parallèle sur la physique et sur les commandes.

## 2. Couches et responsabilités

| Couche | Rôle | Fichiers (S1) | Propriétaire S1 |
|---|---|---|---|
| **Input** | Traduire les périphériques en *intentions*, sans connaître la physique. | `scripts/input/fighter_input.gd` (contrat, figé), `scripts/input/keyboard_input_source.gd`, nouvelles sources tactiles `scripts/input/touch_*.gd` | Contrat : orchestrateur. Sources tactiles : agent B (#6) |
| **UI** | Afficher le HUD et les commandes tactiles ; les commandes tactiles sont des *sources* Input. | `scenes/ui/*.tscn` (nouveaux), nœud `Interface` de `scenes/arena_3d.tscn`, câblage dans `scripts/arena_3d.gd` | Agent B (#6) |
| **Fighter Controller** | Lire **une** `Frame` par tick, appliquer l'état (stun, KO, match) et répartir vers Combat et Physique. | `scripts/fighter_3d.gd` : `_physics_process` | Orchestrateur (gelé pendant S1) |
| **Physics / Movement** | Gravité, course, saut, coyote time, tampon de saut, double saut, descente volontaire, plateformes one-way, bords. | `fighter_3d.gd` : `_apply_movement()` et ses fonctions/variables de mouvement ; `scripts/one_way_platform.gd`, `scenes/platform_3d.tscn`, plateformes de `scenes/arena_3d.tscn`, `scripts/mushroom.gd` | Agent A (#5) |
| **Combat** | Attaque, spécial, garde, parade, hitbox. | `fighter_3d.gd` : `_apply_actions()`, `request_attack()`, `request_special()`, `receive_hit()`, `_resolve_attack()` | S1 : branchement minimal (orchestrateur / agent B pour l'appui de B et Y). Implémentation réelle : S2 (#8, #9, #10) |
| **IA** | Le bot est une **source Input** comme une autre (`&"ai"`). | `fighter_3d.gd` : `_ai_axis()` | Inchangé en S1 (refonte : #15) |

## 3. API du contrat (`FighterInput`)

Chaque combattant possède une instance `fighter.input`. Chaque source écrit sous **son propre identifiant**, par exemple `&"keyboard"`, `&"touch_joystick"`, `&"touch_jump"`, `&"ai"` ou `&"test"`.

| Méthode | Usage |
|---|---|
| `set_axis(source, Vector2)` | Axe analogique : x de −1 (gauche) à +1 (droite), y de −1 (bas) à +1 (haut). Borné au cercle unité. `Vector2.ZERO` retire la source. |
| `press(source, action)` / `release(source, action)` | Appui maintenu, puis relâchement. |
| `tap(source, action)` | Appui suivi d'un relâchement immédiat, pour l'IA, les tests et l'ancien code. |
| `release_source(source)` | Doigt levé ou périphérique perdu : relâche tout ce que tient cette source. |
| `release_all()` | Pause, perte de focus, reset de manche : plus rien ne reste tenu. |
| `consume() -> Frame` | Appelé **une seule fois par tick**, uniquement par le Fighter Controller. |

Actions : `FighterInput.JUMP`, `ATTACK`, `SPECIAL`, `GUARD`.

`Frame` expose :
- `move: Vector2` ;
- `is_pressed(a)` : front d'appui de ce tick ;
- `is_held(a)` : maintenu ;
- `is_released(a)` : front de relâchement de ce tick.

Correspondance avec la proposition du propriétaire :

| Nom proposé | Équivalent dans le contrat |
|---|---|
| `move_axis` | `move` |
| `jump_pressed` | `is_pressed(JUMP)` |
| `jump_released` | `is_released(JUMP)` |
| `attack_pressed` | `is_pressed(ATTACK)` |
| `guard_pressed` | `is_pressed(GUARD)` ; `is_held(GUARD)` pour la garde maintenue |
| `special_pressed` | `is_pressed(SPECIAL)` |

### Garanties (testées dans `tools/test_input_contract.gd`)

1. **Simultanéité** : des sources différentes agissent dans le même tick sans s'écraser, par exemple joystick, saut et attaque.
2. **Aucun appui perdu** : un appui plus court qu'un tick produit à la fois `pressed` et `released` dans la `Frame` suivante.
3. Un front n'est livré **qu'une fois**.
4. **Plusieurs sources sur la même action** :
   - un seul front d'appui (premier détenteur) ;
   - un seul front de relâchement (dernier détenteur).
5. **Fusion d'axe** : pour chaque composante, la source de plus forte amplitude gagne. Le résultat est borné.
6. `release_all()` ne laisse ni action tenue, ni axe, ni front en attente. Le combattant l'appelle au reset ; l'arène l'appelle à la perte de focus ou à la pause.
7. Quand le combattant ne peut pas agir (stun, KO, fin de match), la `Frame` du tick est vidée : aucune action n'est mise en file pendant un stun.

## 4. Règles pour les agents

### Agent A (#5, physique)

- Travaille **uniquement** dans `_apply_movement()` et ses fonctions et variables de mouvement. Il peut ajouter des fonctions privées `_movement_*` et des `@export` de mouvement.
- Il modifie aussi :
  - `one_way_platform.gd` ;
  - `platform_3d.tscn` ;
  - les nœuds de plateformes et la position des champignons de `arena_3d.tscn`.
- Il lit uniquement la `Frame` :
  - `move.x` pour courir ;
  - `move.y < -0.5` combiné à `is_pressed(JUMP)` pour la descente volontaire (cible : bas + A, proposition de la spec §3.4) ;
  - `is_pressed(JUMP)` et `is_held(JUMP)` / `is_released(JUMP)` pour le saut variable.
- Le **tampon de saut** et le **coyote time** sont gérés par la physique (timers en ticks), pas par l'Input.
- Il ne touche pas au nœud `Interface` ni aux sources Input.

### Agent B (#6, commandes)

- Crée des sources tactiles qui écrivent **uniquement** via `fighter.input` : joystick (`set_axis`), boutons A/X/Y/B (`press`/`release` **à l'appui**), multitouch par index de doigt.
- Il modifie :
  - le nœud `Interface` de `arena_3d.tscn` ;
  - le câblage dans `arena_3d.gd` ;
  - `project.godot` (réglages d'entrée tactile) ;
  - de nouvelles scènes et scripts sous `scenes/ui/` et `scripts/input/`.
- Il modifie `_apply_actions()` seulement si c'est nécessaire, par exemple pour le retour visuel de B et Y.
- À chaque doigt levé : `release`. À la pause ou au masquage de l'UI : `release_source` ou `release_all`.
- Il ne touche pas à `_apply_movement()` ni aux plateformes.

### Agent C (#7, architecture)

- **Aucune refonte de `fighter_3d.gd` tant que #5 et #6 ne sont pas intégrés.**
- Pendant S1, il produit une proposition de découpage. Cible :
  - `FighterController` ;
  - `FighterMotor` (= `_apply_movement`) ;
  - `FighterCombat` (= `_apply_actions`) ;
  - `AIController` en source Input ;
  - données dans des `Resource` (`FighterStats`).
- Il exécute ce découpage après l'intégration de #5 et #6.

### Règles communes

- Le contrat est **figé pendant S1**. Toute évolution (nouvelle action, nouvelle méthode) se demande à l'orchestrateur et passe par une PR du contrat.
- **Adaptateurs historiques** : `move_input` et `jump_requested` restent des adaptateurs vers la source `&"legacy"`, pour les tests et `tools/measure_s0_physics.gd`. Le nouveau code ne les utilise pas.
- **Référence 2D** : `scripts/arena.gd` et `scenes/arena.tscn` ne sont **pas** concernés par ce contrat et ne doivent pas être modifiés.
- **Style** : indentation de 4 espaces, comme tout le code existant. `AGENTS.md` mentionne des tabulations, mais ce n'est pas l'usage réel du dépôt.
