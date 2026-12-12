# Plan d'architecture modulaire — Battle Legends (issue #7, phase 1)

> Rédigé le 2026-12-12 par l'agent C (architecture). Base analysée : branche `codex/s1-issue-7-input-contract` @ `cc7ba24`.
> **Phase 1 : analyse et proposition seulement.** Aucun fichier de `scripts/`, `scenes/` ni aucun test existant n'est modifié par cette PR.
> Tout ce qui suit est une **PROPOSITION** à valider par l'orchestrateur. Le découpage ne commence qu'**après la fusion de #5 (physique) et #6 (commandes)**.
>
> Contrat de référence : `docs/architecture/INPUT_CONTRACT.md` (figé pendant S1).
> Spécification de gameplay : `docs/design/COMBAT_SPEC.md` (PR #23).
> Audit : `docs/production/AUDIT_S0.md`.
> Moteur : **Godot 4.4.1** (vérifications de compatibilité en §6).

---

## 1. Carte des responsabilités actuelles

Les numéros de ligne renvoient à `cc7ba24`. #5 et #6 les décaleront : la carte est donc donnée **par fonction**, avec les lignes à titre indicatif.

### 1.1 `scripts/fighter_3d.gd` (235 lignes, `CharacterBody3D`)

Ce script mélange **sept** responsabilités : contrôleur, données, mouvement, combat, IA, animation et sélection du visuel.

| Lignes | Élément | Responsabilité réelle | Domaine cible |
|---|---|---|---|
| 3 | `const FighterInput = preload(...)` | Dépendance au contrat Input | Controller |
| 5-7 | `signal attack_started`, `special_started`, `defeated` | Événements publics (arène, tests) | Combat (relayés par le Controller) |
| 10-11 | `@export player_controlled`, `ai_enabled` | Choix de la source d'entrée **et** du visuel (l. 51) | Controller / AIController / Stats |
| 12-14 | `@export move_speed`, `jump_speed`, `gravity` | Données de personnage | **FighterStats** |
| 15 | `@export spawn_position` | Donnée de **placement dans l'arène** (et non du personnage) | Match/Arena |
| 16-17 | `@export attack_interval`, `attack_damage` | Données de personnage (le Bot les surcharge dans `arena_3d.tscn` : 4,4 / 0,9 / 9) | **FighterStats** |
| 20 | `var input := FighterInput.new()` | Boîte aux lettres des intentions | Controller |
| 22-29 | `move_input`, `jump_requested` (setters) | **Adaptateurs historiques** vers la source `&"legacy"` | Controller (façade, conservée) |
| 30 | `frost_visual` | Référence au visuel, quel que soit le personnage | Visual |
| 31-34 | `animation_state`, `action_state`, `action_time`, `facing` | État d'animation et d'orientation | Combat (action) / Visual (anim) |
| 35 | `opponent` | Ciblage, câblé par l'arène | Match → Combat/AI |
| 36-39 | `health`, `defeated_state`, `match_active`, `stun_time` | État de manche et de vie | Combat (vie/stun), Match (`match_active`) |
| 40-42 | `attack_cooldown`, `attack_windup`, `attack_pending` | Machine d'attaque (timers flottants) | Combat |
| 43-45 | `ai_jump_cooldown`, `ai_takeoff_x`, `ai_step_platform` | Mémoire de l'IA | **AIController** |
| 46 | `recoil` | Recul horizontal après un coup (écrit par le combat, lu par le mouvement) | Motor (impulsion), écrit via Combat |
| 48-55 | `_ready()` | Cache `Body`, **construit le visuel par `set_script`** selon `player_controlled`, oriente le bot | Controller + Stats (`visual_script`) |
| 57-64 | `request_attack()` | Garde-fous, pose, cooldown, windup, signal | Combat |
| 66-71 | `request_special()` | Pose provisoire « Parry », signal | Combat |
| 73-76 | `request_pose()` | Liste blanche de poses d'action | Combat (état d'action) |
| 78-90 | `receive_hit()` | Dégâts, recul, KO, stun, signal `defeated` | Combat (Hurtbox en S2) |
| 92-98 | `_resolve_attack()` | Test de distance (pas de hitbox) | Combat → Hitbox `Area3D` en S2 |
| 100-119 | `reset_fighter()` | Remise à zéro **de tous les domaines** (position, input, vie, IA, pose) | Controller (orchestration) + `reset()` par composant |
| 121-139 | `update_visual()` | Expiration des poses, choix de l'état d'animation, orientation, pilotage du visuel | Controller (état) → Visual (rendu) |
| 141-189 | `_ai_axis()` | IA complète : choix de cible, marche-pied, raycast de plafond, saut, attaque, orientation (**écrit `facing`**) | **AIController** |
| 191-209 | `_physics_process()` | Timers, résolution différée de l'attaque, `can_act`, échantillonnage de l'IA, `consume()`, répartition | **FighterController** |
| 211-219 | `_apply_actions()` | Combat : X, Y, B maintenu | **FighterCombat** (propriété #6 en S1) |
| 221-235 | `_apply_movement()` | Saut, course, recul, gravité, `move_and_slide`, plan Z, respawn sous y<-8 | **FighterMotor** (propriété #5 en S1) ; le respawn ira au **MatchController** |

Couplages relevés :

- **C1. `facing` a trois écrivains** : `_ai_axis` (l. 166), `update_visual` (l. 136) et `reset_fighter` (l. 118). `_resolve_attack` le lit. Il faut un seul propriétaire, le Controller, et des lecteurs.
- **C2. `recoil`** est écrit par `receive_hit` (combat) et consommé par `_apply_movement` (mouvement). Il faut une API explicite : `motor.add_impulse()`.
- **C3. L'IA lit la physique** : `jump_speed`, `gravity`, `basis.y.length()` des `StaticBody3D` frères et un raycast de plafond. Elle dépend donc de la géométrie des plateformes (PH7), que #5 va modifier.
- **C4. Le choix du visuel** passe par `player_controlled` : un humain jouant Cinder Warden est impossible. Le visuel doit venir des Stats.
- **C5. Ordre du tick implicite** (l. 192-209) : timers → coup différé → IA → `consume()` → actions → mouvement → visuel. Les tests de bot en dépendent, par exemple « un coup unique après 20 ticks ».
- **C6. Timers en secondes flottantes** (`maxf(x - delta, 0)`), alors que la spec (§4) exige des **ticks entiers**.
- **C7. API publique implicite** utilisée par l'arène, le champignon, les tests et l'outil de mesure (voir §3.3) : elle doit survivre à la migration.

### 1.2 `scripts/arena_3d.gd` (63 lignes, `Node3D`)

| Fonction | Responsabilité | Domaine cible |
|---|---|---|
| `_ready` (l. 9-31) | Câblage des adversaires, connexion de `defeated`, bouton Référence 2D, création de la source clavier, boutons tactiles provisoires | MatchController (câblage), HUD/TouchControls (UI) — **#6 réécrit la partie tactile** |
| `_process` (l. 33-35) | Barres de vie par sondage à chaque frame | HUD (piloté par signal `health_changed`) |
| `_on_defeated` (l. 37-46) | Règle de fin de manche, gel des combattants, **écriture directe de `attack_pending`**, message, Rejouer | **MatchController** (règles) + HUD (message) |
| `restart_match` (l. 48-53) | Reset de manche | MatchController |
| `_notification` (l. 55-59) | Perte de focus → `release_all()` | MatchController (pause) / TouchControls |
| `_open_reference` (l. 61-62) | Navigation vers la 2D | Menu/HUD (à garder tel quel) |

### 1.3 `scripts/one_way_platform.gd` (19 lignes, `StaticBody3D`)

- `_ready` : liste les `CharacterBody3D` **frères** présents au démarrage (PH10).
- `_physics_process` : exception de collision par combattant selon la position des pieds et `velocity.y` (PH1, PH9).
- Le sommet est calculé par `basis.y.length() * 0.5` (PH7).
- Propriété #5 en S1. La migration #7 n'y touche que pour l'inscription par **groupe** (`&"fighters"`), si #5 ne l'a pas déjà fait.

### 1.4 `scripts/mushroom.gd` (94 lignes, `Node3D`)

- `_ready` : construit maillages, `StaticBody3D` « SpringSurface » et `Area3D` « BounceTrigger » en code.
- `try_bounce` : écrit **directement `body.velocity.y`** et lit `defeated_state` et `match_active` par `get()` (couplage faible, tolérant).
- `_physics_process` : sondage des corps qui chevauchent, purge des entrées.
- Cible : appeler `body.motor.launch(Vector3)`, ou garder l'écriture de `velocity` qui reste compatible. La spec demande que le rebond **restaure le saut aérien** : il faudra un point d'entrée Motor (`on_spring_bounce()`), décidé avec #5.

### 1.5 `scripts/frost_visual.gd` (165 l.) et `scripts/bot_visual.gd` (31 l., `extends frost_visual.gd`)

- Visuels procéduraux : squelette `Rig`, matériaux, `AnimationPlayer` avec 9 animations partagées, effet de glace.
- API consommée : `play_state(name)` et `scale.x = facing`.
- Cinder Warden **hérite** de Frost et supprime des nœuds (`free()`) : c'est fragile, mais hors périmètre (pas de refonte artistique).
- Ces scripts sont déjà bien isolés : **aucun changement requis**, sauf leur sélection via `FighterStats.visual_script`.

### 1.6 `scripts/forest_arena.gd` (136 lignes, `Node3D`)

- Décor pur : MultiMesh, particules, lumière. Il **instancie aussi les deux champignons** (gameplay) en code.
- Cible : rester un décor. Les champignons deviennent des nœuds de `arena_3d.tscn`, ou d'une future scène `forest_stage.tscn`, pour être placés par le level design (#13). Ce n'est pas prioritaire.

### 1.7 Hors périmètre, à ne pas toucher

`scripts/arena.gd` et `scenes/arena.tscn` (**référence 2D**), `scripts/legend_unlock.gd` et sa scène.

---

## 2. Découpage cible (Godot 4.4)

### 2.1 Principes

1. **Composition par nœuds enfants** avec un script par responsabilité, plutôt qu'un héritage profond (skill `godot-nodes-scenes`).
2. **Un seul `_physics_process` par combattant**, celui du Controller. Les composants exposent des méthodes `tick(...)` appelées **dans un ordre explicite**. Godot exécute `_physics_process` parent avant enfants (ordre de l'arbre). Laisser chaque composant tourner seul rendrait l'ordre C5 implicite et fragile.
3. **Données dans des `Resource`** (`FighterStats`), **état dans les nœuds**. Une `Resource` partagée ne doit jamais être modifiée à l'exécution (§6.2).
4. **Signaux vers le haut, appels vers le bas** : un composant n'appelle pas son parent et le Controller appelle ses enfants. L'arène écoute les signaux.
5. **La racine garde son chemin** (`scripts/fighter_3d.gd`, même `.uid`) et devient la **façade** `FighterController`. Les tests, l'arène, le champignon et `tools/measure_s0_physics.gd` continuent à fonctionner sans modification.

### 2.2 Scène combattant cible (`scenes/fighter_3d.tscn`)

```
Fighter (CharacterBody3D)            scripts/fighter_3d.gd  → FighterController (façade)
│   @export stats: FighterStats      (frost.tres / cinder_warden.tres)
├── CollisionShape3D                 (inchangé ; nom utilisé par test_frost)
├── Body (MeshInstance3D)            (placeholder caché ; nom utilisé par les tests)
├── Motor (Node)                     scripts/fighter/fighter_motor.gd     = _apply_movement
├── Combat (Node)                    scripts/fighter/fighter_combat.gd    = _apply_actions + vie/stun
│   ├── Hurtbox (Area3D)             [S2 #8] couche 3, capsule r 0,45 h 1,9
│   └── Hitbox (Area3D)              [S2 #8] couche 4, monitoring seulement en frames actives
└── FrostVisual | BotVisual (Node3D) frost_visual.gd / bot_visual.gd (créé selon stats.visual_script ;
                                     noms conservés, les tests y accèdent)
```

Le Motor et le Combat sont des `Node` simples, pas des `Node3D`, car ils n'ont pas de transformation. Hurtbox et Hitbox sont des `Area3D` enfants de Combat. Il faut alors un `Node3D` intermédiaire, ou les placer sous la racine, pour qu'elles suivent le corps : **PROPOSITION** `Combat` en `Node3D` dès S2.

### 2.3 Composants

| Composant | Fichier proposé | Type | Responsabilité | API (proposée) |
|---|---|---|---|---|
| **FighterController** | `scripts/fighter_3d.gd` (inchangé) | `CharacterBody3D` | Orchestration du tick, `can_act`, façade publique, adaptateurs historiques, `facing` (seul écrivain), choix de l'animation | `input`, `stats`, `reset_fighter()`, propriétés-proxys (§3.3), signaux relayés |
| **FighterMotor** | `scripts/fighter/fighter_motor.gd` | `Node` | Gravité, course, saut, coyote, tampon, double saut, descente, impulsions, `move_and_slide`, plan Z | `tick(frame, delta)`, `add_impulse(x)`, `launch(vy)`, `reset()`, `on_spring_bounce()` ; lit `body`, `stats` |
| **FighterCombat** | `scripts/fighter/fighter_combat.gd` | `Node` → `Node3D` en S2 | Attaque, spécial, garde, parade, windup, cooldown, vie, stun, KO, état d'action | `tick_timers(delta)`, `apply(frame)`, `request_attack()`, `request_special()`, `request_pose()`, `receive_hit()`, `reset()` ; signaux `attack_started`, `special_started`, `hit_received`, `health_changed`, `defeated` |
| **AIController** | `scripts/input/ai_input_source.gd` | `Node` | **Source Input `&"ai"`** : écrit `set_axis` et `tap` dans `fighter.input`, jamais la physique. Garde sa mémoire (cooldown, marche-pied). | `fighter`, `opponent`, `enabled` ; `sample(can_act)` appelé par le Controller **avant** `consume()` |
| **FighterStats** | `scripts/fighter/fighter_stats.gd` + `data/fighters/frost.tres`, `cinder_warden.tres` | `Resource` | Données par personnage | voir §2.4 |
| **HUD** | `scenes/ui/hud.tscn` + `scripts/ui/hud.gd` | `Control` | Barres de vie, message, Rejouer, Référence 2D | `bind(match)` ; écoute `health_changed`, `round_finished` |
| **TouchControls** | `scenes/ui/touch_controls.tscn` (**propriété #6**) | `Control` | Sources Input tactiles (joystick, A/X/Y/B multitouch) | `target: FighterInput` ; `release_all()` à la pause |
| **MatchController** | `scripts/match/match_controller.gd` + `MatchRules` (`Resource`) | `Node` | Câblage des adversaires, règles de manche, fin, reset, sortie de zone, pause/focus | signaux `round_started`, `round_finished(winner)`, `fighter_out_of_bounds(f)` |

Le Bot devient un `Fighter` avec `stats = cinder_warden.tres` et un enfant `AIController`. Frost reçoit `KeyboardInput` et TouchControls. **`player_controlled` est déprécié** : il reste lu pour la compatibilité pendant la migration (§3, PR M4).

### 2.4 `FighterStats` (`Resource`)

```gdscript
# scripts/fighter/fighter_stats.gd — PROPOSITION ; noms alignés sur COMBAT_SPEC §3.1
extends Resource
class_name FighterStats   # pour l'inspecteur ; le code charge par preload (§6.3)

@export var id: StringName = &"frost"
@export var display_name := "Frost"
@export var visual_script: Script            # frost_visual.gd / bot_visual.gd
@export_group("Movement")                     # valeurs : propriété de #5 après fusion
@export var move_speed := 7.0
@export var ground_accel := 0.0               # 0 = instantané (comportement actuel)
@export var ground_decel := 0.0
@export var air_control := 1.0
@export var jump_speed := 11.0
@export var double_jump_speed := 9.5
@export var air_jumps := 1
@export var gravity := 26.0
@export var fall_gravity_multiplier := 1.0
@export var max_fall_speed := 0.0             # 0 = pas de limite
@export var coyote_ticks := 6
@export var jump_buffer_ticks := 6
@export_group("Combat")
@export var max_health := 100
@export var attack_damage := 12
@export var attack_interval := 0.65
@export var attack_windup := 0.14
@export var hitstun := 0.35
@export var recoil_speed := 3.0
@export var weight := 100.0                   # Smash (#14)
```

| Champ | `frost.tres` (actuel) | `cinder_warden.tres` (actuel, surcharges de `arena_3d.tscn`) | Spec §3.1 (Cinder, PROPOSITION) |
|---|---|---|---|
| `move_speed` | 7,0 | **4,4** | 5,6 |
| `attack_interval` | 0,65 | **0,9** | — |
| `attack_damage` | 12 | **9** | — |
| `jump_speed` / `gravity` | 11,0 / 26,0 | 11,0 / 26,0 | 10,5 / 26,0 |

La migration reproduit **à l'identique** les valeurs actuelles, celles de la colonne du milieu. Passer aux valeurs de la spec est une décision d'équilibrage distincte (#8 ou #16), pas une refactorisation. Les nouveaux personnages ajoutent seulement un `.tres` et, si besoin, un script visuel.

`spawn_position` **n'est pas** une stat : c'est une donnée d'arène. Elle reste un `@export` du Fighter, puis passe à des `Marker3D` « SpawnP1 » et « SpawnP2 » lus par le MatchController (PR M6).

### 2.5 Dépendances et sens des signaux

```
                       ┌──────────────────────────────────────────────┐
                       │ Arena3D (arena_3d.tscn)                       │
                       │  ├─ MatchController ──(MatchRules .tres)      │
                       │  ├─ HUD ◄──────── signaux ────────┐           │
                       │  ├─ TouchControls ─┐ (#6)          │           │
                       │  ├─ KeyboardInput ─┤               │           │
                       │  ├─ Plateformes / Forest / Mushroom│           │
                       │  └─ Fighter ×2 ◄───┘ input.set_axis/press      │
                       └──────────────────────────────────────────────┘

  Sources Input ──écrivent──► FighterInput (contrat figé) ◄──consume() 1×/tick── FighterController
  (clavier, tactile, AIController, tests, &"legacy")

  FighterController (_physics_process, ordre fixe) :
     1. combat.tick_timers(delta)            (cooldowns, windup → résolution du coup)
     2. can_act = match_active ∧ ¬KO ∧ ¬stun
     3. ai.sample(can_act)                   (si présent : écrit dans input sous &"ai")
     4. frame = input.consume() ; vidée si ¬can_act
     5. combat.apply(frame)
     6. motor.tick(frame, delta)             (move_and_slide)
     7. _update_animation(delta) → visual.play_state(), visual.scale.x = facing

  Appels descendants (Controller → enfants) : tick, apply, reset, add_impulse.
  Lectures latérales autorisées : Combat lit body.global_position et facing ; Motor lit stats.
  AIController lit : fighter (position, is_on_floor, stats.jump_speed/gravity), opponent, plateformes (groupe).

  Signaux montants :
     Combat.attack_started(f) ─┐
     Combat.special_started(f) ┼─► relayés par FighterController (noms inchangés) ─► tests, futur audio/VFX (#12)
     Combat.health_changed(f, hp) ─────────────────────────────► HUD
     Combat.hit_received(f, dmg, dir) ──► Controller → motor.add_impulse(dir × recoil_speed)
     Combat.defeated(f) ─► Controller.defeated ─► MatchController ─► round_finished(winner) ─► HUD
     Motor.landed(f) / Motor.jumped(f, kind) ─────────────────► Visual/FX (#12), tests de contrat
     Motor.out_of_bounds(f) ───────────────────────────────────► MatchController (respawn Survival / KO Smash)
     Hurtbox.area_entered(Hitbox) [S2] ─► Combat (cible) : registre « une fois par activation »
```

Règles : le Motor ne connaît ni le Combat ni l'IA. Le Combat ne connaît pas le Motor : il émet `hit_received` et le Controller traduit. L'AIController ne connaît que le contrat Input et des lectures. Le MatchController ne modifie pas l'état interne d'un combattant : il appelle `set_match_active(false)` et `reset_fighter()`. Cela supprime l'écriture `attack_pending = false` de `arena_3d.gd`.

### 2.6 Hitbox et hurtbox (préparation S2, #8)

- Cela suit COMBAT_SPEC §5 : couches PROPOSÉES 1 monde, 2 corps, 3 hurtbox, 4 hitbox.
- `Hitbox.monitoring` est activé seulement pendant les frames actives. Un registre `hit_targets` est remis à zéro à chaque activation.
- **Piège Godot 4.4** : `get_overlapping_areas()` n'est mis à jour qu'après un tick physique. Une hitbox activée et lue dans le même tick ne voit rien. Deux options : utiliser le signal `area_entered`, ou faire une requête directe `PhysicsDirectSpaceState3D.intersect_shape()`, synchrone et déterministe. **PROPOSITION** : `intersect_shape()` dans `combat.tick_timers()`, car c'est plus simple à tester en headless et cela garde la résolution « le même tick » demandée par la spec.
- En S1, `_resolve_attack()` (test de distance) reste derrière la même méthode `combat.resolve_attack()`. #8 remplace l'implémentation sans changer l'appelant.

### 2.7 MatchController et règles (préparation #14)

```gdscript
# scripts/match/match_rules.gd — PROPOSITION
extends Resource
@export var mode: StringName = &"baseline"   # &"survival", &"smash"
@export var rounds_to_win := 1               # Survival : 2 (best of 3)
@export var round_time := 0.0                # 0 = illimité ; Survival 99, Smash 180
@export var out_of_bounds_min := Vector3(-14, -8, 0)   # actuel : y < -8 → respawn
@export var out_of_bounds_max := Vector3(14, 12, 0)
@export var out_of_bounds_damage := 0        # Survival : 15
@export var respawn_invulnerable_ticks := 0  # 90
@export var stocks := 0                      # Smash : 3
```

Le respawn sous y<-8, aujourd'hui dans `_apply_movement` et donc chez #5, passe au MatchController via `Motor.out_of_bounds`. Smash et Survival ne diffèrent alors que par un `.tres` et une stratégie de victoire. `baseline.tres` reproduit exactement le comportement actuel.

---

## 3. Plan de migration incrémental

### 3.1 Préalables (bloquants)

1. #5 et #6 sont **fusionnés** dans la branche d'intégration S1, ainsi que le contrat (#25).
2. La suite `run_tests.sh` est verte sur la branche d'intégration, en **trois exécutions consécutives** (stabilité, §4.1).
3. Un **gel court** de `fighter_3d.gd` est annoncé pendant chaque PR M1-M5 : une seule PR en vol à la fois sur ce fichier.

### 3.2 Séquence de PR

Chaque PR : moins de 300 lignes de diff hors `.tres`, `run_tests.sh` vert, **aucun test existant modifié**, sauf mention explicite et justification. Les tests de contrat sont ajoutés **avant ou avec** l'extraction (red/green).

| PR | Contenu | Fichiers | Tests ajoutés | Risque de conflit | Retour arrière |
|---|---|---|---|---|---|
| **M0** | Harnais de test + `run_tests.sh` non bloquant + récapitulatif ; `--fixed-fps 60` (si validé, §4.4) | `tools/lib/test_helpers.gd` (déjà livré ici), `tools/run_tests.sh` | auto-test du harnais | Nul (hors `scripts/`) | trivial |
| **M1** | `FighterStats` + `frost.tres` + `cinder_warden.tres`. La racine lit `stats` ; les `@export` deviennent des **proxys** vers une **copie locale** de la Resource. Les surcharges Bot de `arena_3d.tscn` passent dans `cinder_warden.tres`. | `scripts/fighter/fighter_stats.gd`, `data/fighters/*.tres`, `fighter_3d.gd` (en-tête), `arena_3d.tscn` (nœud Bot seulement) | `test_fighter_stats.gd` : chargement, valeurs identiques à l'existant, copie indépendante, deux combattants ne partagent pas l'état | Moyen : `arena_3d.tscn` touché par #6 (Interface) et #5 (plateformes). Ne modifier **que** le bloc `[node name="Bot"]`. | Revert d'un commit |
| **M2** | Extraction **FighterMotor** : déplacement de `_apply_movement` et de ses helpers `_movement_*` (#5) vers `fighter_motor.gd` ; la racine délègue | `scripts/fighter/fighter_motor.gd`, `fighter_3d.gd`, `fighter_3d.tscn` (nœud `Motor`) | `test_fighter_motor.gd` (§4.3) | **Élevé** avec toute PR #5 tardive. À faire seulement quand #5 est fermé. | Revert |
| **M3** | Extraction **FighterCombat** : `_apply_actions`, `request_*`, `receive_hit`, `_resolve_attack`, timers. Signaux relayés, `recoil` → `motor.add_impulse`. | `scripts/fighter/fighter_combat.gd`, `fighter_3d.gd`, `fighter_3d.tscn` | `test_fighter_combat.gd` | Moyen (B/Y de #6 dans `_apply_actions`) | Revert |
| **M4** | **AIController** comme source Input : déplacement de `_ai_axis` et des `ai_*`. `ai_enabled` devient un proxy. `player_controlled` ne pilote plus que la création de l'IA, pas le visuel (→ `stats.visual_script`). | `scripts/input/ai_input_source.gd`, `fighter_3d.gd`, `arena_3d.tscn` (Bot) | `test_ai_input_source.gd` : l'IA n'écrit que dans `input` ; `ai_enabled=false` → aucune intention ; IA coupée pendant un stun | Faible après M3. Sert de base à la refonte #15. | Revert |
| **M5** | **MatchController** + `MatchRules` (`baseline.tres`). Retrait de la logique de `arena_3d.gd` ; respawn hors zone via `Motor.out_of_bounds` ; `Marker3D` de spawn. | `scripts/match/*`, `data/rules/baseline.tres`, `arena_3d.gd`, `arena_3d.tscn` | `test_match_controller.gd` : fin de manche unique, gel, Rejouer, focus ; `arena.restart_match()` conservé en proxy | Moyen avec #6 (`arena_3d.gd`) | Revert |
| **M6** | **HUD** en scène séparée (barres par signal), en coordination avec TouchControls de #6 | `scenes/ui/hud.tscn`, `scripts/ui/hud.gd`, `arena_3d.tscn` | test HUD : barres mises à jour par signal, message et Rejouer | Moyen (`Interface`, propriété #6) : **à faire avec ou par l'agent #6** | Revert |
| **M7** (S2) | Hurtbox et Hitbox `Area3D` (§2.6), couches 3/4 | `fighter_3d.tscn`, `fighter_combat.gd` | `test_hitbox.gd` | Rattachée à #8 | — |
| **M8** (option) | Champignons en nœuds de scène ; inscription des combattants par groupe `&"fighters"` (PH10) | `forest_arena.gd`, `mushroom.gd`, `one_way_platform.gd` | tests forêt existants | Faible | Revert |

Ordre conseillé : **M0 → M1 → M2 → M3 → M4 → M5 → M6**. M2 et M3 ne sont pas parallélisables (même fichier). M0 peut partir **dès maintenant** : il ne touche ni `scripts/` ni `scenes/`, mais `run_tests.sh` est partagé. À l'orchestrateur de décider (§5).

### 3.3 Compatibilité : API publique à préserver (façade)

Relevé exhaustif des accès externes à un combattant, par grep sur `cc7ba24` :

| Membre | Utilisé par | Après migration |
|---|---|---|
| `input` | `arena_3d.gd`, `test_input_contract` | inchangé (racine) |
| `move_input`, `jump_requested` | `test_architecture`, `test_frost`, `test_forest`, `measure_s0_physics.gd`, `arena_3d.gd` (`_notification`) | **adaptateurs conservés** vers `&"legacy"`, sans échéance de retrait avant S6. Le nouveau code ne les utilise pas. |
| `health`, `defeated_state`, `stun_time`, `attack_pending`, `action_time`, `action_state`, `animation_state` | tests bot/frost, `arena_3d.gd`, `mushroom.gd` (`get`) | propriétés-proxys `get` (et `set` quand un test écrit, ex. `frost.health = 9`) vers Combat |
| `match_active` | `arena_3d.gd`, `mushroom.gd` | proxy ; M5 ajoute `set_match_active()` |
| `facing` | `test_bot` (écrit), Combat (lit) | racine, seul propriétaire |
| `move_speed`, `jump_speed`, `gravity`, `attack_damage`, `attack_interval` | `measure_s0_physics.gd`, `test_bot`, `arena_3d.tscn` (Bot) | proxys vers la **copie locale** des stats |
| `ai_enabled` | 5 tests (écrit avant et après `add_child`) | proxy vers `AIController.enabled`, à garder valide **avant `_ready`** (valeur mise en attente) |
| `opponent` | `arena_3d.gd`, tests | proxy qui propage à Combat et AIController |
| `request_attack`, `request_special`, `request_pose`, `receive_hit`, `_resolve_attack`, `reset_fighter`, `update_visual` | tests, `arena_3d.gd` | méthodes de façade qui délèguent (`_resolve_attack` est privée, mais `test_bot` l'appelle : garder un alias) |
| signaux `attack_started`, `special_started`, `defeated` | tests, `arena_3d.gd` | relayés, mêmes noms et arguments |
| nœuds `Body`, `CollisionShape3D`, `FrostVisual`, `BotVisual` | tests | mêmes noms et parents |
| `spawn_position` | `arena_3d.tscn` | conservé jusqu'à M5 |

Règle de dépréciation : un membre façade est marqué `## @deprecated (#7) : utiliser combat.health` dans un commentaire, mais **n'est retiré qu'avec ses derniers utilisateurs**, dans une PR dédiée validée par l'orchestrateur.

### 3.4 Référence 2D

- `scripts/arena.gd`, `scenes/arena.tscn`, `legend_unlock.*` et `tools/test_baseline.gd` restent **hors migration** : aucun import croisé et aucun composant partagé.
- La seule liaison est le bouton « RÉFÉRENCE 2D » (`arena_3d.gd:_open_reference`) : M5/M6 le déplace dans le HUD **à l'identique** (`change_scene_to_file`).
- Les nouveaux répertoires (`scripts/fighter/`, `scripts/match/`, `scripts/ui/`, `data/`) ne contiennent que du code 3D. Proposition de documentation : un en-tête `## Référence 2D historique — ne pas modifier` dans `arena.gd`, à faire **par l'orchestrateur** puisque le fichier est gelé.

---

## 4. Stratégie de non-régression

### 4.1 Inventaire des tests actuels et fragilités

| Suite | Instancie | Attentes en ticks fixes | Fragilités relevées |
|---|---|---|---|
| `test_architecture` | `arena_3d.tscn` complète (IA coupée avant `add_child`) | 120, 12, 6 | Atterrissage supposé en 120 ticks. Saut via l'adaptateur `jump_requested`. Hauteur > 0,2 après 6 ticks : sensible à `jump_speed`, `gravity` et au futur saut court (#5). |
| `test_baseline` | `arena.tscn` (2D) + `legend_unlock.tscn` | 2 `process_frame` | Physique coupée, donc déterministe. Le changement de scène dépend de 2 frames. Était faux jusqu'à #24 (constante périmée). |
| `test_bot` | `arena_3d.tscn` complète, **IA active au démarrage** | 45, 15, 20, 8, 100, 280, 9×42, 80, 70 | La plus fragile : poursuite en 45 ticks, montée en 280 ticks, combat de 9 coups calibré sur `attack_interval`/`windup`. L'enchaînement dépend de C5. Sensible aux paramètres de #5 (coyote, accélération) et à la géométrie des plateformes. 118 lignes, sans isolation entre scénarios (état hérité, reset par `restart_match`). |
| `test_forest` | `arena_3d.tscn` complète (IA coupée **après** `add_child`) | 15, 25, 5, 65, 60, 50, 65 | Positions codées en dur (x=-5,5 ; -9,8), que #5 va déplacer (plateformes, champignons). Désactive `set_physics_process(false)` et appelle `move_and_slide()` à la main : très couplé à l'implémentation. |
| `test_frost` | `arena_3d.tscn` complète | 90, 10, 8, 4, 28, 90, 2, 30… | **Animation pilotée par le temps de rendu** : le fondu de 0,08 s n'avance que sur les frames idle, que le headless peut sauter. Corrigé dans #24 (`dd850ca`) par `advance(0.1)` puis `seek(0.2, true)`. Il reste des fenêtres Jump/Fall à 4 et 28 ticks, sensibles à `jump_speed` et à la gravité. |
| `test_input_contract` | agrégateur pur + `arena_3d.tscn` | 10, 6, 90, 3, 40, 30, 12, 2, 30, 10 | La partie agrégateur est pure et robuste. La partie intégration dépend de la scène complète. |

Fragilités transverses :

- **F1. Ticks fixes au lieu de conditions** : la plupart des attentes du type « après N ticks » devraient être « jusqu'à condition, au plus N ticks ». C'est un changement de calibrage (#5) qui casse les tests, pas un bug.
- **F2. Scènes complètes partout** : chaque test charge décor, champignons, UI et IA. Un changement d'UI (#6) ou de décor peut casser un test de physique.
- **F3. Pas d'isolation** : un seul `run_tests()` par fichier, sans remise à zéro entre scénarios.
- **F4. Temps de rendu ≠ temps physique en headless** : `--fixed-fps` n'est pas utilisé. Le nombre de ticks physiques par frame idle varie avec la charge de la machine (2 CPU partagés), d'où l'échec d'environ 1 run sur 15 corrigé dans #24.
- **F5. `run_tests.sh` s'arrête au premier échec** (`set -e`) et masque les suites suivantes (AUDIT §6.2).
- **F6. Le motif `tools/test_*.gd` exécute tout fichier `test_*`** comme suite. Un utilitaire nommé `tools/test_helpers.gd` serait lancé comme suite et ferait **échouer** `run_tests.sh`, car il n'hérite pas de `SceneTree` (vérifié, §4.2). C'est pourquoi le harnais est livré dans `tools/lib/`.
- **F7. Code dupliqué** : `check()`, `_initialize()`, ligne `PASS/FAIL` copiés dans chaque suite.

### 4.2 Mini-harnais commun (livré, non utilisé)

Fichier : **`tools/lib/test_helpers.gd`**, et non `tools/test_helpers.gd`, à cause de F6. Il est livré avec cette PR, testé par un script temporaire hors dépôt (résultats dans la PR) et **utilisé par aucune suite existante**.

```gdscript
const TestHelpers = preload("res://tools/lib/test_helpers.gd")

func _initialize() -> void:
    call_deferred("run_tests")

func run_tests() -> void:
    var t := TestHelpers.new(self, "Motor")
    var arena := t.instance_arena()                    # IA coupée AVANT add_child
    var frost: CharacterBody3D = arena.get_node("Frost")
    t.check(await t.settle(frost), "Frost must land")   # condition bornée, pas 120 ticks fixes
    await t.ticks(3)
    t.check(await t.wait_until(func() -> bool: return frost.velocity.y < 0.0, 60), "must fall")
    t.free_node(arena)
    t.finish()                                         # « Motor tests: PASS (0 failures / 3 checks) »
```

API : `check(cond, msg) -> bool`, `ticks(n)`, `wait_until(cond: Callable, max_ticks) -> bool`, `settle(fighter, max_ticks)`, `instance_arena(ai_enabled := false)`, `free_node(node)`, `finish()`. La ligne finale contient `tests: PASS` ou `tests: FAIL`, comme l'attend le `grep` de `run_tests.sh`.

Choix : `extends RefCounted` + `preload`, sans `class_name`. Le harnais ne dépend donc pas du cache global de classes, absent sur un checkout frais sans import (skill `godot-gdscript-headless-testing`).

### 4.3 Tests de contrat par composant

Chaque composant est testé **sans l'arène complète** si possible : une scène minimale avec un sol `StaticBody3D` et un combattant, construite en code par une future fonction `t.instance_minimal_stage()` (ajout M2).

| Composant | Contrat (exemples) |
|---|---|
| FighterStats | `.tres` chargé comme la bonne classe ; valeurs = existant ; `duplicate(true)` indépendant ; deux combattants avec le même `.tres` ne partagent pas les modifications |
| FighterMotor | Une `Frame` avec `move.x=1` → `velocity.x == move_speed` (ou accélération selon les stats) ; saut si au sol ; tampon et coyote en ticks exacts ; hauteur max ≈ v²/2g ± 0,1 ; plan Z = 0 ; aucune lecture de `Input` global |
| FighterCombat | Front ATTACK → `attack_started` exactement une fois ; cooldown ; résolution après `windup` ; aucune action si stun ou KO ; `receive_hit` → `health_changed` et `hit_received` ; KO → `defeated` une seule fois |
| AIController | N'écrit que via `input` (identifiant `&"ai"`) ; `enabled=false` → `Frame` vide ; avance vers l'adversaire ; ne garde aucun appui après `release_all()` |
| FighterController | Ordre du tick (C5) : un appui A + X dans le même tick produit saut **et** attaque ; `Frame` vidée pendant un stun (garantie 7 du contrat) ; adaptateurs historiques fonctionnels ; façade complète (§3.3) par introspection `has_method`/`in` |
| MatchController | Un seul `round_finished` ; gel des deux combattants ; Rejouer remet tout à zéro ; focus perdu → `release_all()` ; hors zone → respawn (`baseline`) |
| HUD | Barres mises à jour par signal, sans sondage ; message de victoire ou défaite |

Les suites existantes restent en place comme **tests d'intégration**. Elles ne sont réécrites avec le harnais que lorsqu'un composant les rend obsolètes, dans la même PR, avec justification.

### 4.4 `run_tests.sh` (M0, PROPOSITION)

1. Continuer après un échec, puis afficher un récapitulatif `PASS`/`FAIL` par suite. Le code de sortie global est ≠ 0 si une suite échoue.
2. Ajouter `--fixed-fps 60` à l'appel Godot. L'option existe dans Godot 4.4.1 (`--help` local) et désactive la synchronisation temps réel. Elle doit stabiliser le rapport frames idle / ticks physiques (F4). **À valider** par 20 exécutions de `test_frost` (ancienne version) avec et sans l'option avant adoption.
3. Ne pas parcourir `tools/lib/`. Le motif actuel `tools/test_*.gd` ne descend pas dans les sous-dossiers : c'est déjà le cas.

### 4.5 CI de tests sur PR (PROPOSITION, non mise en place)

Constat (AUDIT §6.3) :
- aucune CI ne tourne sur PR ;
- `android.yml` ne tourne que sur `main` ;
- `GET /actions/runs` renvoie 0 run : aucune exécution n'est visible, cause non élucidée ;
- les minutes Actions sont à économiser.

Proposition, à activer **seulement** après accord du propriétaire et diagnostic de l'absence de runs :

```yaml
# .github/workflows/tests.yml — PROPOSITION, non ajouté par cette PR
name: Headless tests
on:
  pull_request:
    paths: ["scripts/**", "scenes/**", "tools/**", "project.godot", "data/**"]
concurrency: { group: tests-${{ github.ref }}, cancel-in-progress: true }
jobs:
  tests:
    runs-on: ubuntu-latest
    timeout-minutes: 8
    container: { image: barichello/godot-ci:4.4.1 }
    steps:
      - uses: actions/checkout@v4
      - run: timeout 180 godot --headless --path . --import
      - run: bash tools/run_tests.sh
```

Coût estimé : 1 job Linux d'environ 2 à 4 minutes par PR, sans export Android, templates, SDK ni émulateur. C'est la partie bon marché de `android.yml`. Les filtres `paths` et `concurrency` évitent les runs sur des PR purement documentaires et les doublons. Alternative sans minutes : la règle actuelle « tests locaux obligatoires + sortie collée dans la PR », éventuellement imposée par un script `tools/pre_pr_check.sh`.

---

## 5. Risques et points de décision pour l'orchestrateur

### 5.1 Risques

| # | Risque | Probabilité | Impact | Atténuation |
|---|---|---|---|---|
| R1 | Conflits de fusion avec #5 et #6 sur `fighter_3d.gd` et `arena_3d.tscn` | Élevée si démarrage anticipé | Élevé | Démarrer après fusion ; une seule PR M en vol ; M1 limité au bloc `Bot` du `.tscn` |
| R2 | Changement subtil de l'ordre du tick (C5) qui casse `test_bot` (timing des coups) | Moyenne | Moyen | Ordre explicite figé en §2.5 ; test d'ordre dans `test_fighter_controller` **avant** M2 |
| R3 | Resource partagée modifiée à l'exécution : un setter-proxy écrit dans `cinder_warden.tres`, ce qui touche les deux combattants ou réécrit le fichier dans l'éditeur | Moyenne | Élevé | `stats = stats.duplicate(true)` dans `_ready` (ou `resource_local_to_scene`) ; test dédié (M1) |
| R4 | Surcharges `.tscn` (`move_speed = 4.4`…) appliquées **avant** `_ready`, donc sur la Resource et non sur la copie | Élevée si non anticipé | Moyen | Déplacer ces surcharges dans `cinder_warden.tres` dans M1 ; setters qui mettent la valeur en attente si `stats` n'est pas encore dupliquée |
| R5 | `ai_enabled` écrit avant `add_child` (5 tests) alors que l'AIController n'existe pas encore | Élevée | Moyen | Proxy avec valeur en attente, appliquée dans `_ready` |
| R6 | `get_overlapping_areas()` vide dans le tick d'activation (hitbox S2) | Élevée | Moyen | `intersect_shape()` synchrone (§2.6) |
| R7 | Tests fragiles au timing (F1, F4) qui masquent ou simulent des régressions pendant la migration | Moyenne | Moyen | M0 en premier (harnais, `--fixed-fps` après validation, 3 runs verts) |
| R8 | `class_name` non résolu en CI fraîche | Faible | Faible | Étape `--import`, déjà dans le brief ; `preload` dans le code |
| R9 | Machine à 2 CPU partagée : timeouts de 60 s par suite dans `run_tests.sh` | Moyenne | Faible | Relancer avant de conclure ; signaler l'instabilité |

### 5.2 Décisions attendues

1. **D1. Démarrage de M0** (harnais + `run_tests.sh` non bloquant) **avant** la fusion de #5/#6 ? Il ne touche ni `scripts/` ni `scenes/`, mais `run_tests.sh` est partagé. *Recommandation : oui, juste après la fusion du contrat (#25).*
2. **D2. Emplacement du harnais** : `tools/lib/test_helpers.gd` plutôt que `tools/test_helpers.gd`, demandé à l'origine (F6). *Recommandation : `tools/lib/`.*
3. **D3. Arborescence** : `scripts/fighter/`, `scripts/match/`, `scripts/ui/`, `data/fighters/`, `data/rules/`. Ou `resources/` à la place de `data/` ?
4. **D4. Façade** : garder `scripts/fighter_3d.gd` comme racine (zéro changement de tests et d'outils) ou renommer en `fighter_controller.gd` (plus clair, mais touche tests, `.uid` et `.tscn`) ? *Recommandation : garder.*
5. **D5. Timers en ticks entiers** (spec §4) : à faire pendant M3 (changement de comportement mesurable), ou laissé à #8 ? *Recommandation : #8, M3 reste une refactorisation pure.*
6. **D6. `--fixed-fps 60`** dans `run_tests.sh`, après la campagne de validation (§4.4).
7. **D7. CI de tests sur PR** (§4.5) : à décider après le diagnostic de l'absence de runs (propriétaire : *Settings → Billing / Actions*).
8. **D8. Valeurs Cinder** : conserver les surcharges actuelles (4,4 / 0,9 / 9) dans `cinder_warden.tres` (recommandé, à l'identique), puis équilibrer selon la spec dans une PR distincte.
9. **D9. Champignons** (`on_spring_bounce`, restauration du saut aérien) : interface Motor à arrêter avec #5 avant M2.
10. **D10. Contrat Input** : aucune évolution requise par ce plan. L'AIController utilise `set_axis`/`tap` existants. À noter : la source clavier est un nœud ajouté **après** les combattants, donc traitée après eux : **1 tick de latence** clavier, sans perte grâce au latch. Pour l'AIController, le Controller appelle `sample()` explicitement avant `consume()`. Godot 4.4.1 dispose de `process_physics_priority` si l'on préfère un nœud autonome.


### 5.3 Décisions de l'orchestrateur (2026-12-12)

| # | Décision |
|---|---|
| D1 | M0 démarre maintenant : #25, #27 et #28 sont fusionnés dans `main` (préalable §3.1 rempli ; suite 13/13 verte trois fois de suite sur `main`). |
| D2 | `tools/lib/test_helpers.gd` accepté. |
| D3 | `scripts/fighter/`, `scripts/match/`, `scripts/ui/`, `data/fighters/*.tres`, `data/rules/*.tres`. |
| D4 | `scripts/fighter_3d.gd` reste la façade (même chemin, même `.uid`). |
| D5 | Timers en ticks entiers : dans #8 ; M3 reste une refactorisation pure. |
| D6 | **Adopté dans M0** : `--fixed-fps 60` dans `run_tests.sh`. Mesure : `test_movement_platforms` passe de 43 s à 1,5 s, suite complète en ≈ 30 s, 13/13 PASS ; exécution déterministe. |
| D7 | GitHub Actions fonctionne de nouveau (runs du 2026-12-12 visibles, build APK et QA émulateur verts). Une CI de tests sur PR, légère (import + `run_tests.sh`, sans export APK), est acceptée en M0. |
| D8 | Cinder Warden : `cinder_warden.tres` reprend à l'identique les surcharges actuelles ; l'équilibrage passe par #10. |
| D9 | Interface Motor pour les champignons : `on_spring_bounce()` restaure le saut aérien, comme dans le code fusionné de #5. |
| D10 | Contrat Input inchangé. Latence clavier d'un tick acceptée. Correction de la revue S1 : une source par touche clavier (`keyboard_<keycode>`). |

Ordre retenu : M0 → M1 → M2 → M3, puis S2 (#8, #9, #10) en parallèle sur les composants issus de M3, avec M4 → M6 en tâche de fond quand elles ne touchent pas les mêmes fichiers.

---

## 6. Compatibilité Godot 4.4.1 des recommandations des skills

Skills lus (SKILL.md uniquement, rien installé ni exécuté) : `godot-nodes-scenes`, `godot-resources`, `godot-gdscript-headless-testing` (catalogue `gamedev-skills/awesome-gamedev-agent-skills`, vérifié par ses auteurs contre **4.7.2**).

### 6.1 Utilisable tel quel en 4.4.1

- `instantiate()`, `@onready`, `%Nom` unique, `get_node_or_null`, `queue_free` + `is_instance_valid`.
- `.uid` versionnés : introduits en 4.4, déjà en place dans le dépôt.
- Runner `extends SceneTree`, `quit(code)`, compteur d'échecs, pas d'`assert()`.
- `--headless`, `--script`, `--fixed-fps`, `--quit-after`, `--import` : présents dans `--help` du binaire 4.4.1 local.
- `Resource` + `class_name` + `@export`, `.tres` texte, `duplicate(true)`, `resource_local_to_scene`.
- `Area3D`, `get_overlapping_areas`, `process_physics_priority` : symboles présents dans le binaire 4.4.1.

### 6.2 À ne PAS utiliser (postérieur à 4.4)

| API citée par les skills | Disponible depuis | Remplacement en 4.4.1 |
|---|---|---|
| `Resource.duplicate_deep()`, `DEEP_DUPLICATE_ALL` | 4.5 | `duplicate(true)`. Attention : les sous-ressources **externes** (`.tres` séparés) restent partagées. Garder `FighterStats` sans sous-ressource externe mutable. |
| `SceneTree.scene_changed` | 4.5 | `await process_frame` ×2 après `change_scene_to_file` (ce que fait `test_baseline`) |
| `change_scene_to_node()` | 4.6 | `change_scene_to_packed()` / `change_scene_to_file()` |
| Format `.tres` sans `load_steps` | 4.6 | 4.4.1 écrit encore `load_steps`. Laisser l'éditeur ou Godot réécrire l'en-tête ; ne pas copier un `.tres` 4.7 sans vérification. |

### 6.3 Pratiques retenues pour le projet

- Les scripts du projet chargent leurs dépendances par `const X = preload(...)`, comme `FighterInput` aujourd'hui, même si la classe a un `class_name`. Le code ne dépend ainsi pas du cache global en headless frais.
- Le script `scripts/check_godot_project.py` du skill `godot-nodes-scenes` (vérification des chemins `res://` et des `uid`) **n'est pas installé**. Son usage après M1-M6 (déplacements de fichiers) est à décider après audit de sa source et de sa licence (CODEX_SKILLS.md).
