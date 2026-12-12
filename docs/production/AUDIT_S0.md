# Audit technique S0 — 2D/3D et inventaire des écarts (issue #2)

Date de l'audit : 11 décembre 2026. Base auditée : `origin/main` @ `50d0b4b`. Moteur local : Godot 4.4.1 stable officiel (`49a5bc7b6`, linux arm64, headless).

Ce rapport décrit l'existant. Il n'ajoute aucune fonctionnalité. Une seule correction de test est livrée (§3.2). Chaque affirmation renvoie à un fichier, une ligne ou une mesure reproductible. Les mesures viennent de `tools/measure_s0_physics.gd`. Ce script de mesure est hors suite : `run_tests.sh` ne lance que `tools/test_*.gd`.

Aucune affirmation de ce rapport ne vaut validation sur téléphone Android.

---

## 1. Scène réellement lancée et carte 2D/3D

### 1.1 Point d'entrée

- `project.godot` : `run/main_scene="res://scenes/arena_3d.tscn"`, rendu `gl_compatibility` (desktop et mobile), viewport 1280×720, `stretch/mode="canvas_items"`.
- Il n'y a **aucune section `[input]`** : aucune action InputMap n'est définie, et le code lit des `KEY_*` bruts.
- Il n'y a **aucune section `[input_devices]`** : les valeurs par défaut s'appliquent (§5).
- Il n'y a aucun autoload.

### 1.2 Carte des scènes et scripts

| Élément | Type | Script | Atteignable depuis le jeu lancé | Testé par |
|---|---|---|---|---|
| `scenes/arena_3d.tscn` | **Scène principale 3D** | `scripts/arena_3d.gd` | Oui (démarrage) | `test_architecture`, `test_bot`, `test_forest`, `test_frost` |
| `scenes/fighter_3d.tscn` (Frost, Bot) | CharacterBody3D + capsule r=0,5 h=2 | `scripts/fighter_3d.gd` | Oui | idem |
| `scripts/frost_visual.gd`, `scripts/bot_visual.gd` | Visuels procéduraux et AnimationPlayer | — | Oui (ajoutés dans `fighter_3d._ready`) | `test_frost`, `test_bot` |
| `scenes/platform_3d.tscn` | StaticBody3D, BoxShape 1×1×1 mise à l'échelle par l'instance | — | Oui | `test_architecture`, `test_forest` |
| `scripts/one_way_platform.gd` | Script posé sur Upper/Left/RightPlatform | — | Oui | `test_forest` (1 cas montée+atterrissage) |
| `scripts/forest_arena.gd` | Décor MultiMesh, particules, lumière, 2 champignons | — | Oui | `test_forest` |
| `scripts/mushroom.gd` | Ressort (StaticBody + Area3D) | — | Oui | `test_forest` |
| `scenes/arena.tscn` | **Référence 2D** (Node2D dessiné) | `scripts/arena.gd` | Via le bouton « RÉFÉRENCE 2D » (`arena_3d.gd:13`). Pas de retour vers la 3D. | `test_baseline` |
| `scenes/legend_unlock.tscn` | Présentation textuelle de Legend | `scripts/legend_unlock.gd` | **Uniquement depuis la 2D** (`arena.gd:103`). Le retour mène à la 2D (`legend_unlock.gd:46`). | `test_baseline` |

### 1.3 Câblé ou non dans la scène 3D lancée

| Fonction | État dans la 3D | Preuve |
|---|---|---|
| Déplacement horizontal | Câblé : clavier Q/D/flèches, boutons ◀ ▶ | `fighter_3d.gd:183-184`, `arena_3d.gd:14-17` |
| Saut | Câblé : Espace/A, bouton SAUT. Simple saut uniquement. | `fighter_3d.gd:187-188`, `:205` |
| Attaque X | Câblée : vérification de distance, sans hitbox | `fighter_3d.gd:72-78` |
| B (garde) / Y (parade) | **Poses visuelles seulement.** `receive_hit` ignore `action_state`, donc aucune réduction de dégâts ni parade réelle. Clavier uniquement : pas de bouton tactile. | `fighter_3d.gd:58-70`, `:209-212` |
| PV, KO, victoire/défaite, Rejouer | Câblés | `arena_3d.gd` |
| IA du bot | Câblée (poursuite, saut, marche-pied, attaque) | `fighter_3d.gd:121-169` |
| Collision entre combattants | **Absente** : couche 2, masque 1, donc les combattants se traversent | `fighter_3d.tscn` |
| Tirage Legend | **Absent de la 3D** : n'existe que dans `arena.gd:103` (2D) | grep `600000` |
| Modes Survival/Smash | Absents : chute sous y<-8 → respawn | `fighter_3d.gd:198-200` |
| Pause et focus | Partiel : remet `move_input`/`jump_requested` à zéro, sans menu pause | `arena_3d.gd:44-48` |
| Joystick, remappage, mode gaucher | Absents | — |

---

## 2. Écarts entre README, SPRINT-v0.2, roadmap et code

| # | Source | Affirmation | Réalité dans le code | Gravité |
|---|---|---|---|---|
| E1 | README §Limites | « Legend : tirage 1/600 000 après victoire » | `arena.gd:103` code en dur `randi_range(1,600000)`, **en 2D uniquement**. La roadmap et AGENTS.md donnent **1/100 000, PROPOSITION non validée, configurable**. Aucune valeur configurable. Aucun tirage en 3D. Une quête garantie est exigée (roadmap), et elle est absente. | Haute (canon/décision) |
| E2 | README §Prototype 3D | « B/Y » listés comme actions | Le README précise ensuite « poses provisoires ». Le code le confirme : aucun effet de combat, pas de bouton tactile. La roadmap cible B = garde maintenue/parade au timing, Y = spécial directionnel. Le Y du code est « Parry », ce qui **contredit la cible roadmap (Y = spécial)**. | Haute (S2 #9) |
| E3 | README §Référence 2D | « plateformes dessinées sans collisions » | Faux depuis `224942e`/`3ad54b2` : la 2D a des plateformes avec atterrissage (`arena.gd:65-80`). | Basse (doc obsolète) |
| E4 | README §Validation | « régressions `tools/test_baseline.gd` » | La CI lance `tools/run_tests.sh`, c'est-à-dire **les 5 suites** `test_*.gd`. | Basse |
| E5 | README §Installation | « Android 5 ou ultérieur » | `export_presets.cfg` ne fixe pas `min_sdk`, donc la valeur par défaut de Godot 4.4.1 s'applique. **Non vérifié localement** (pas de templates ni d'APK ici) : à confirmer via la ligne `sdkVersion` de `aapt dump badging` dans la CI. L'APK contient aussi **x86_64** (preset `architectures/x86_64=true`), pour l'émulateur QA. | Moyenne |
| E6 | SPRINT-v0.2 §Limites | « Le bot 3D est une capsule immobile, sans IA de combat » ; « L'arène 3D est une structure de plateformes avec décor minimal » | Obsolète depuis les tâches 04/05 : modèle Cinder Warden, IA, forêt. | Basse (doc obsolète) |
| E7 | SPRINT-v0.2 | « Prochaine tâche : 03 » après la tâche 02, et numérotation tâches 01-16 | La planification fait foi via les issues #2-#21 (roadmap). Il y a deux numérotations concurrentes (tâches vs issues). | Moyenne (confusion d'agents) |
| E8 | SPRINT-v0.2 tâches 01-05 | « suites locales PASS » | Sur `main` actuel, `test_baseline` **échoue** (§3.2). La régression est introduite par `224942e` (7 nov.), après ces validations. | Haute |
| E9 | Roadmap | Contrôles cible : A saut/**double saut**, joystick analogique | Pas de double saut ni de joystick (§4, §5). | Attendu (S1) |
| E10 | README §Référence 2D | « option joystick/flèches changeant seulement le libellé » ; « attaques ignorant la distance verticale » | Exact (`arena.gd:52-53`, `:97`). | Info |
| E11 | `scripts/legend_unlock.gd:4` | Fichier audio `res://audio/legend_kick_overload_2_minutes.wav` | Le dossier `audio/` n'existe pas, donc la scène est muette. Le texte (« HELLO, MASTER. », etc.) est à confronter à la bible (#3). | Basse |
| E12 | Dépôt | `.uid` versionnés pour chaque script | `tools/test_forest.gd.uid` n'était pas versionné (Godot le régénère à l'import). Il est ajouté par cette PR. | Info |

---

## 3. Résultats des tests locaux

Commandes, depuis la racine du worktree :

```
GODOT_BIN=/home/ubuntu/scripts/tools-cache/godot/Godot_v4.4.1-stable_linux.arm64
timeout 300 $GODOT_BIN --headless --editor --path . --quit      # import
GODOT_BIN=$GODOT_BIN bash tools/run_tests.sh                     # suite
timeout 90 $GODOT_BIN --headless --path . --script tools/test_X.gd   # individuel
```

### 3.1 État sur `main` (avant correction)

| Suite | Résultat individuel | Dans `run_tests.sh` |
|---|---|---|
| `test_architecture.gd` | PASS (0 échec), exit 0 | PASS |
| `test_baseline.gd` | **FAIL (1 échec)** `ERROR: Replay must restore positions`, exit 1 | FAIL → **arrêt de la suite** |
| `test_bot.gd` | PASS, exit 0 | non exécuté |
| `test_forest.gd` | PASS, 3850 triangles mesurés, exit 0 | non exécuté |
| `test_frost.gd` | PASS, exit 0 | non exécuté |

### 3.2 Cause racine du FAIL baseline : test périmé, pas de bug de `arena.gd`, pas de problème de timing

- `tools/test_baseline.gd:31` (avant correction) attendait `arena.p == Vector2(300, 570)` et `arena.enemy == Vector2(950, 570)`.
- Le commit `224942e` (« Add one-way platform landing… ») a changé les positions initiales et `reset_match()` de `Vector2(…, 570)` en `Vector2(…, FLOOR)` avec `FLOOR = 610`, sans mettre le test à jour.
- C'est **déterministe** : le test désactive `_physics_process` et compare des constantes. Il n'y a ni timing headless ni physique en jeu.
- La nouvelle valeur est la bonne : `_on_surface()` exige `|p.y - FLOOR| <= 5`. Avec y=570, Frost ne pourrait pas sauter après un Rejouer.
- **Correction (cette PR)** : le test compare à `arena.FLOOR`. La modification tient en une ligne plus un commentaire.

Remarque CI : `android.yml` exécute `run_tests.sh` à chaque push sur `main`. Le build `main` aurait donc dû échouer depuis `224942e`. `gh run list -R Mustaphaf15/BattleLegends` renvoie une liste **vide** depuis cet hôte, et je n'ai pas pu vérifier pourquoi (Actions désactivées, droits du jeton ou historique purgé). Les liens de runs du SPRINT-v0.2 ne sont pas vérifiables d'ici.

### 3.3 État après correction (cette branche)

`bash tools/run_tests.sh` → exit 0. Les 5 suites passent : architecture, baseline, bot, forest, frost. Chacune affiche « PASS (0 failures) » sans `ERROR:`.

Le script de mesure a été lancé deux fois et a donné une sortie identique (hash md5 des lignes M4/M5/M6/M12/M13 identique) : il est déterministe en headless.

---

## 4. Inventaire priorisé : physique, sauts et plateformes (scène 3D)

Mesures produites par `tools/measure_s0_physics.gd`, avec le bot désactivé et à 60 Hz.

Géométrie de référence (pieds = origine du combattant) :

| Plateforme | Dessus |
|---|---|
| Main | y = 0,5 |
| Left/Right | y = 2,0 (x ∈ [±4 ; ±7]) |
| Upper | y = 3,25 (x ∈ [-2 ; 2]) |

### P0 — bloquants ou injustes pour le joueur

| ID | Problème | Preuve | Fichiers |
|---|---|---|---|
| **PH1** | **Chute à travers une plateforme one-way depuis le bord.** Le bas arrondi de la capsule (r=0,5) repose sur l'arête avec les pieds sous le dessus. Dès que le débord dépasse ≈0,27 u, les pieds descendent de plus de 0,08, donc `one_way_platform` ajoute l'exception et le combattant traverse. Pourtant, l'angle de contact (< 45° jusqu'à ≈0,35 u de débord) le considérait encore au sol. | M6 : LeftPlatform, débord 0,30 → tombe au sol (y=0,5). Sur MainPlatform (pleine), même débord → reste perché, pieds à 0,40, `on_floor=true`. | `one_way_platform.gd:16`, `fighter_3d.tscn` (capsule) |
| **PH2** | **Pas de jump buffer** : `jump_requested` est effacé à chaque frame physique (`fighter_3d.gd:189`). Un appui juste avant l'atterrissage est perdu. | M7 : appui 3 frames avant le sol → aucun saut | `fighter_3d.gd:187-189` |
| **PH3** | **Pas de coyote time** : le saut exige `is_on_floor()` à la frame même | M8 : appui 3 frames après le bord → aucun saut | `fighter_3d.gd:187` |
| **PH4** | **Pas de double saut** (cible roadmap « A saut/double saut ») | M9 : second appui en l'air sans effet | `fighter_3d.gd` |
| **PH5** | **Pas de descente volontaire** à travers une plateforme one-way | Aucune action dédiée dans le code | `one_way_platform.gd`, `fighter_3d.gd` |
| **PH6** | **Saut tactile déclenché au relâchement** : `Button.pressed` avec `action_mode` par défaut `ACTION_MODE_BUTTON_RELEASE` (doc BaseButton 4.4). Cela ajoute la durée de l'appui à la latence. Même chose pour Attaque. | `arena_3d.gd:18-19` | `arena_3d.gd`, `arena_3d.tscn` |

### P1 — fragilités structurelles

| ID | Problème | Preuve | Fichiers |
|---|---|---|---|
| **PH7** | **Échelle non uniforme sur les StaticBody3D.** La doc CollisionShape3D 4.4 dit : « A non-uniformly scaled CollisionShape3D will likely not behave as expected ». Échelles globales mesurées : Main (18,1,4), Upper (4,0,5,2), Left/Right (3,0,4,2). De plus, le **sommet est calculé via `basis.y.length()*0.5`**, ce qui suppose une boîte unitaire, dans `one_way_platform.gd:13` et dans l'IA (`fighter_3d.gd:127,136,155`). Aucun comportement aberrant n'a été mesuré dans les cas testés, mais ce n'est pas supporté. | M11 | `arena_3d.tscn`, `platform_3d.tscn`, `one_way_platform.gd`, `fighter_3d.gd` |
| **PH8** | **Combattant perché sur l'arête, pieds enfoncés.** Il n'y a pas de glissade, mais le combattant reste « au sol » avec les pieds 0,10 sous le dessus (rendu flottant/enfoncé) jusqu'à ≈0,35 u de débord. Au-delà (0,45), il glisse et tombe. | M6 : Main, débord 0,30 → y=0,40, `on_floor=true` | capsule et `floor_max_angle` par défaut |
| **PH9** | **One-way : décision prise avant le mouvement, avec une frame de retard sur la vitesse.** Les plateformes (Upper/Left/Right) précèdent Frost/Bot dans l'arbre (ordre M0). Leur `_physics_process` utilise la vitesse de la frame précédente. **Hypothèse de traversée en chute rapide RÉFUTÉE** : M4 donne un atterrissage correct à 0,17, 0,33, 0,40, 0,50, 0,67 et 1,0 u/frame, car la collision est active au début du `move_and_slide` (balayage de forme). Le risque restant : la fenêtre `top-0,08` fait remonter les pieds légèrement enfoncés (M5 : -0,02 et -0,06 → remis à 2,0) et laisse tomber les pieds à -0,10 ou plus (M5 → chute). C'est cette fenêtre qui cause PH1. | M0, M4, M5 | `one_way_platform.gd` |
| **PH10** | **Enregistrement des combattants figé au `_ready`** : seuls les CharacterBody3D **frères** présents au démarrage sont filtrés. Un combattant ajouté plus tard (S4 : 4 personnages) ou placé ailleurs dans l'arbre collisionnera toujours par-dessous. | `one_way_platform.gd:6-9` | idem |
| **PH11** | **UpperPlatform inatteignable depuis le sol.** Hauteur max mesurée : 2,42 (théorie v²/2g = 2,33 ; l'intégration discrète ajoute ≈0,09). Les pieds montent au plus à 2,92, sous 3,25. Elle est atteignable depuis Left/Right (M3 : atterrissage réussi). C'est un choix de level design à confirmer (#4/#13), pas forcément un bug. | M1, M2, M3 | `arena_3d.tscn`, `fighter_3d.gd` (jump_speed/gravity) |

### P2 — à surveiller

| ID | Problème | Preuve |
|---|---|---|
| PH12 | **Champignons** : rebond correct pour des chutes de 0,5 à 8 u (M12, vy=14,5) et en marchant depuis le sol vers le bord (M13 : 1 rebond). La zone utile est étroite : le chapeau mesure 1,2 u et le trigger 1,1 u. Le champignon est **à x=±9,8, en partie sous l'arête du sol principal** (bord à ±9). Un combattant à x=-9,3 reste perché sur l'arête (M12, dx=0,5) et ne rebondit pas. `try_bounce` dépend d'un seuil codé en dur, `global_position.y + 0.69` (`mushroom.gd:75`). Les chutes répétées enchaînent des rebonds (h=0,5 → 2 rebonds en 1,5 s, après le cooldown de 0,8 s) : c'est le comportement voulu. | M12, M13 |
| PH13 | Pas de vitesse de chute maximale et pas de mode Smash : respawn brutal sous y<-8. | `fighter_3d.gd:192-200` |
| PH14 | Les combattants se traversent (pas de collision corps à corps). | `fighter_3d.tscn` couches/masques |
| PH15 | `velocity.x` est réécrit chaque frame (`axis*move_speed + recoil`) : pas d'accélération ni de friction, et pas de contrôle aérien distinct. Il y aura des conséquences pour le game feel (#4, #8). | `fighter_3d.gd:190` |

---

## 5. Commandes Android (scène 3D)

Les références viennent de la documentation Godot **4.4** (docs.godotengine.org/en/4.4).

| ID | Problème | Preuve |
|---|---|---|
| **IN1 (P0)** | **Multitouch impossible avec les `Button` actuels.** La doc Button 4.4 dit : « Buttons do not detect touch input and therefore don't support multitouch, since mouse emulation can only press one button at a given time. Use TouchScreenButton for buttons that trigger gameplay movement or actions. » Or ◀ ▶ SAUT ATTAQUE sont des `Button` (`arena_3d.tscn`). Conséquence : se déplacer et sauter en même temps est impossible au doigt. La doc « stable » (4.8) annonce désormais un support multitouch des Button. **Ne pas s'y fier : le projet est en 4.4.1.** | `arena_3d.tscn:121-151`, doc Button 4.4 |
| IN2 | `input_devices/pointing/emulate_mouse_from_touch` : non défini dans `project.godot`, donc vaut `true` par défaut. Seul le premier contact devient souris. `emulate_touch_from_mouse` vaut `false` par défaut, donc aucun test tactile possible à la souris sur desktop. | doc ProjectSettings, `project.godot` |
| IN3 | Pas de joystick analogique : l'axe vaut -1, 0 ou 1 via `button_down`/`button_up`. | `arena_3d.gd:14-17` |
| IN4 | B/Y absents en tactile : clavier seulement (`fighter_3d.gd:209-212`). Ils n'ont pas d'effet de combat (§1.3). | — |
| IN5 | Pas d'InputMap : touches en dur (`KEY_Q`, `KEY_D`, `KEY_A`…), donc remappage et mode gaucher impossibles sans refonte. | `fighter_3d.gd:183,205-212` |
| IN6 | Pause et focus : `NOTIFICATION_APPLICATION_FOCUS_OUT/PAUSED` remet l'entrée à zéro. Il n'y a ni pause du jeu (`get_tree().paused`) ni menu de reprise. L'état visuel « enfoncé » d'un `Button` maintenu pendant la perte de focus n'est pas géré. **Non vérifié sur appareil.** | `arena_3d.gd:44-48` |
| IN7 | Saut et attaque au relâchement (voir PH6). | — |
| IN8 | La référence 2D gère `InputEventScreenTouch`/`ScreenDrag` par index. Le multitouch y est donc possible, mais ce n'est pas la scène lancée. | `arena.gd:31-41` |

J'ai tenté un test headless d'injection de `InputEventScreenTouch` via `Input.parse_input_event`. Il est **non concluant** : en headless, aucun bouton GUI n'a réagi, même avec un seul doigt. Le multitouch doit donc être validé **sur appareil réel** (#6). Aucune conclusion n'est tirée de cet essai.

---

## 6. Couverture des tests, CI et APK

### 6.1 Ce qui est testé (headless)

| Suite | Contenu |
|---|---|
| `test_architecture` | Structure 3D, caméra ortho, plan Z, atterrissage au sol, déplacement, saut |
| `test_frost` | Animations, poses, Run/Jump/Fall/Idle, collider non miroir, attaque via le bouton (signal émis directement) |
| `test_bot` | Poursuite, coup unique, cooldown, portée verticale, stun, montée par marche-pied, victoire, défaite, Rejouer |
| `test_forest` | Budgets décor, un cas one-way (montée + atterrissage), champignon (rebond, cooldown, montée sans rebond) |
| `test_baseline` | Reset 2D, focus 2D, navigation Legend (vers la 2D) |

### 6.2 Ce qui n'est pas testé

- Arêtes et débord sur une one-way (PH1).
- Chute rapide sur une one-way (sain d'après M4, mais sans test de régression).
- Jump buffer, coyote time, double saut et descente : ils n'existent pas.
- Entrées tactiles réelles et multitouch. Les tests émettent des signaux de `Button`.
- Pause et reprise en 3D.
- Absence de tirage Legend en 3D.
- Equilibrage.
- Performances.
- Echelle non uniforme.
- Ordre de traitement plateforme/combattant.

Le lanceur `run_tests.sh` s'arrête à la première suite en échec (`set -e` + `pipefail`). Un seul FAIL masque donc l'état des suites suivantes, ce qui est arrivé sur `main`.

### 6.3 CI (fichiers lus, aucun workflow déclenché)

- `.github/workflows/android.yml` : sur push vers `main` (et `workflow_dispatch`), image `barichello/godot-ci:4.4.1`. Étapes :
  1. import ;
  2. smoke test de 120 frames ;
  3. `tools/run_tests.sh` ;
  4. export debug ;
  5. vérification du zip, de `lib/arm64-v8a`, de `apksigner` et de `aapt badging` ;
  6. artefacts.
- Les PR ne déclenchent **aucune** CI : les tests ne tournent qu'après fusion sur `main`.
- `.github/workflows/android-qa.yml` : après un build `main` réussi, installe l'APK sur un émulateur Android 10 x86_64 (ANGLE), lance l'application, fait une capture et récupère les logs. Ce smoke test ne valide ni le tactile ni les performances (`tools/android_qa.sh:85`).
- Historique des runs, vérifié par l'API GitHub le 2026-12-12 :
  - Actions est **activé** sur le dépôt (`allowed_actions: all`) et les deux workflows sont `active` ;
  - le jeton utilisé a les scopes `repo` et `workflow` ;
  - pourtant `GET /actions/runs` renvoie **`total_count: 0`** ;
  - les runs cités dans `docs/SPRINT-v0.2.md` (par ex. `42281965461`) renvoient **404**.
- Conséquence : les runs historiques ont été supprimés, ou n'appartiennent pas à ce dépôt (recréé le 2026-11-06 ?). Les pushes sur `main` du 2026-11-07 n'ont produit aucun run visible.
- Causes probables, non vérifiables avec ce jeton :
  - un blocage au niveau du compte (facturation ou limite de dépenses Actions, compte signalé) ;
  - une suppression manuelle des runs.
- À vérifier par le propriétaire dans *Settings → Billing* et *Actions*.
- **Une liste vide n'est pas une preuve que les tests passent** : depuis `224942e`, `test_baseline` aurait fait échouer le build.

### 6.4 Export APK

Vérifié ensuite par l'orchestrateur, le 2026-12-11, avec une chaîne locale :
- un conteneur Docker arm64 avec Temurin 17, le SDK Android 34 (build-tools 34.0.0) et les templates officiels Godot 4.4.1 ;
- le binaire officiel Godot 4.4.1 pour linux.arm64.

Résultats :
- **Export de `main` (`50d0b4b`) réussi**.
- APK signé (debug, v2+v4).
- Il contient `AndroidManifest.xml`, `classes.dex`, `lib/arm64-v8a/libgodot_android.so` et `assets/project.binary`.

Smoke test sur un conteneur redroid **Android 14 arm64**, profil Google TV, rendu logiciel ANGLE/SwiftShader :
- installation et lancement OK ;
- arène 3D rendue ;
- aucune ligne `ERROR` Godot dans logcat.

Ce conteneur n'est **pas un smartphone**. Le tactile, le multitouch et les performances ne sont pas validés.

---

## 7. Recommandations pour S1 (ordre proposé)

1. **Préalable, cette PR** : rétablir une suite verte (`test_baseline` corrigé). Proposition pour #7 : faire continuer `run_tests.sh` après un échec puis afficher un récapitulatif, pour ne plus masquer les suites suivantes.

2. **#5 Physique et sauts (agent gameplay)**. Fichiers : `scripts/fighter_3d.gd`, `scripts/one_way_platform.gd`, `scenes/platform_3d.tscn`, `scenes/arena_3d.tscn`, nouveaux tests `tools/test_*.gd`.
   1. Remplacer l'échelle des plateformes par la `size` du BoxShape/BoxMesh (PH7), et le calcul `basis.y.length()` par une taille explicite (exposée en `@export`).
   2. Revoir la règle one-way pour qu'elle ne dépende pas de l'enfoncement de la capsule (PH1). Pistes : seuil basé sur la position de la frame précédente, ou bas de collision plat/raycast pieds, ou plafond de l'enfoncement toléré ≥ r·(1-cos 45°) ≈ 0,15.
   3. Gérer l'inscription dynamique des combattants (groupe, PH10).
   4. Ajouter jump buffer, coyote time, double saut et descente volontaire (PH2-PH5), avec des paramètres en `@export` marqués **PROPOSITION**.
   5. Couvrir PH1-PH5, PH7 et M4 par des tests. `tools/measure_s0_physics.gd` peut servir de base.
   - **Risque de conflit** : `fighter_3d.gd` est aussi touché par #6 (entrées) et #7 (découpage). L'IA (`_ai_axis`) dépend de `basis.y.length()` et de la hauteur de saut.

3. **#6 Multitouch (agent mobile)**. Fichiers : `scenes/arena_3d.tscn` (nœud `Interface`), `scripts/arena_3d.gd`, `project.godot` (`[input]`, `[input_devices]`).
   1. Remplacer les `Button` de gameplay par `TouchScreenButton` ou un contrôleur `_input` sur `InputEventScreenTouch/ScreenDrag` par index (IN1).
   2. Ajouter un joystick analogique (IN3).
   3. Définir des actions InputMap (IN5) pour le remappage et le mode gaucher.
   4. Ajouter un B maintenu et un Y en tactile (IN4).
   5. Déclencher au press (IN7/PH6).
   6. Gérer pause et reprise (IN6).
   - **Validation sur appareil réel obligatoire.**
   - **Contrat d'interface à figer avec #5** : le combattant doit exposer `move_input: float` et `request_jump()`/`set_jump_held()` plutôt que d'écrire `jump_requested` directement. Sinon #5 (buffer) et #6 (source d'entrée) entreront en conflit sur les mêmes lignes.

4. **#7 Architecture modulaire et tests (agent architecture)**. Il s'agit de découper `fighter_3d.gd` (contrôleur, combat, IA, visuel), de préparer des hitbox/hurtbox, de rendre `run_tests.sh` non bloquant au premier échec, et de documenter 2D vs 3D.
   - **À démarrer après la fusion de #5 et #6**, ou en ne touchant d'abord que `tools/` et des fichiers nouveaux. Refactoriser `fighter_3d.gd` en parallèle garantit des conflits.

5. **Documentation (sans code)**, à arbitrer par le propriétaire ou par #3/#4 :
   - E1 : valeur Legend, à rendre configurable, PROPOSITION 1/100 000 ;
   - E2 : rôle de Y (parade ou spécial) ;
   - E3, E4, E6, E7 : mises à jour README/SPRINT ;
   - E5 : min SDK réel à lire dans `aapt badging`.

### Décisions en attente (propriétaire)

Tranchées par le propriétaire le 2026-12-12 :
- Legend : quête garantie + tirage **1/100 000** configurable, en possibilité supplémentaire.
- **Y = attaque spéciale** ; **B = garde maintenue + parade au timing**.
- UpperPlatform **doit être accessible depuis le sol par double saut** (PH11 devient une exigence de #5).

Encore ouvert :
- Faut-il que les PR déclenchent une CI de tests (sans export) ? À rediscuter après la résolution de l'absence de runs (§6.3).
