# Audit global de Battle Legends — 2026-12-14

- **Commit audité** : `main` 269231f (fusion de la PR #49).
- **Méthode** :
  - lecture du code GDScript, des scènes, des ressources, des workflows et des documents ;
  - exécution locale de la suite headless (`tools/run_tests.sh`, Godot 4.4.1 arm64, `--fixed-fps 60`) ;
  - lecture des 21 issues + #48 et des 27 PR ;
  - lecture de l'historique CI (30 dernières exécutions).
- **Limite** : aucun test sur téléphone physique n'a été fait pendant cet audit. L'émulateur redroid utilisé par les agents fait un rendu logiciel et ne vaut pas validation (voir `docs/qa/DEVICE_VALIDATION.md`). Ce rapport ne déclare donc **aucune** fonctionnalité tactile, graphique, audio ou de performance comme « validée ».

Légende des états :
- **OK** : implémentée, fonctionnelle et couverte par un test automatique ;
- **PARTIEL** : partiellement implémentée ;
- **NON-FONC** : présente mais non fonctionnelle, ou inaccessible ;
- **ABSENT** : non implémentée ;
- **APPAREIL** : non vérifiable sans téléphone physique (souvent en plus de OK).

---

## 1. Synthèse et maturité

Battle Legends est un **prototype jouable avancé (vertical slice)**. On y trouve :
- 1 arène (la forêt magique d'Elyndor, en île suspendue) ;
- 2 personnages complets, Frost et Cinder Warden ;
- un combat complet : 3 coups en chaîne, coups directionnels, aériens, 4 spéciaux Y par personnage, garde, parade et Perfect Punish ;
- 4 modes (Survival, Smash, Duel compétitif, Entraînement) et une IA à 3 niveaux ;
- les contrôles tactiles multitouch, des effets visuels et sonores, et des réglages sauvegardés.

L'architecture est saine et testable :
- un combattant = une façade et des composants (`Motor`, `Combat`, `Guard`, `Specials`, `AI`) ;
- un contrat d'entrées unique (`FighterInput`) ;
- un contrat de combat (`HitInfo`, `deliver_hit`) ;
- les données en ressources `.tres` ;
- 38 suites headless déterministes ;
- une CI sur chaque PR, avec export de l'APK et smoke test émulateur sur `main`.

**Ce qui empêche de parler de « jeu »** :
1. **Aucune validation sur téléphone réel** depuis S1. Un seul test du propriétaire, sur un build antérieur à S2, a produit 4 correctifs (#40, #41, #42).
2. **Absents** : progression et sauvegarde de jeu (#17), quête des Quatre Sceaux (#18), Legend dans le jeu 3D (#19), mode en ligne (aucune issue avant cet audit), pipeline vers 20 personnages.
3. La **documentation de pilotage** était en retard sur le code : README, AGENTS.md, matrice de tests, roadmap. Cet audit la corrige (§8).

**Maturité estimée**, par domaine :

| Domaine | Niveau |
|---|---|
| Architecture et tests | élevé |
| Combat (2 personnages) | moyen-élevé, mais l'équilibrage n'a jamais été confronté à un humain sur téléphone |
| Contenu | faible : 1 arène et 2 personnages sur un objectif de 20 |
| Méta (progression, Legend) | nul |
| Réseau | nul |
| Android réel | non mesuré |

---

## 2. Architecture constatée

| Couche | Fichiers | Constat |
|---|---|---|
| Point d'entrée | `project.godot` → `scenes/ui/mode_select.tscn` | Choix du mode et du niveau d'IA, puis `scenes/arena_3d.tscn` |
| Arène | `scripts/arena_3d.gd` (flux du match, HUD), `scripts/forest_arena.gd`, `scripts/arena/sky_island.gd` + `ArenaTheme` | Décor procédural ; décor sur la couche de rendu 2, combattants sur la couche 1 |
| Combattant | `scripts/fighter_3d.gd` (façade CharacterBody3D) ; `scripts/fighter/fighter_motor.gd`, `fighter_combat.gd`, `fighter_guard.gd`, `fighter_specials.gd`, `fighter_stats.gd` | Découpage par composants (#7 M0–M3) ; M4–M6 non faits (voir #7) |
| Combat partagé | `scripts/combat/` (`combat_types`, `attack_data`, `hit_info`, `hit_geometry`, `projectile`, `special_data`) | Contrat documenté dans `docs/architecture/COMBAT_CONTRACT.md` |
| Entrées | `scripts/input/fighter_input.gd`, `keyboard_input_source.gd`, `touch_controls.gd`, `touch_ui_bridge.gd`, `touch_controls_config.gd` | Contrat dans `docs/architecture/INPUT_CONTRACT.md` |
| IA | `scripts/ai/` (`fighter_ai`, `ai_perception`, `ai_profile`, `training_*`) | Passe uniquement par `FighterInput` ; perception retardée |
| Modes | `scripts/modes/` (`match_rules`, `match_controller`, `mode_catalog`), `data/modes/*.tres` | 4 préréglages |
| Monde | `scripts/mushroom.gd`, `scripts/one_way_platform.gd`, `scripts/world/luna_rescue.gd` | |
| Présentation | `scripts/frost_visual.gd`, `scripts/bot_visual.gd`, `scripts/vfx/`, `scripts/audio/sfx_bank.gd` | Visuels procéduraux ; 7 sons synthétisés par le code |
| Réglages | `scripts/settings/game_settings.gd` (`user://settings.cfg`) | Seule persistance existante |
| Historique | `scripts/arena.gd` + `scenes/arena.tscn` (référence 2D) ; `scripts/legend_unlock.gd` | Inaccessibles depuis le jeu depuis #42 |

**Problèmes d'architecture** :
- `fighter_combat.gd` fait 606 lignes et porte désormais aussi l'intangibilité, le pourcentage Smash et le KO selon le mode. Il faudra extraire les règles de mode dans un composant (#7 M4–M6).
- `combat_vfx.gd` (515 lignes) et `sky_island.gd` (593 lignes) sont de gros scripts procéduraux ; c'est acceptable pour un prototype.
- **Déterminisme et réseau** :
  - Atouts : la simulation est à pas fixe (60 Hz) et l'IA utilise des graines.
  - Limite : la physique repose sur `CharacterBody3D.move_and_slide` en flottants. Pour un mode en ligne avec rollback, il faut **mesurer** le déterminisme entre appareils ARM avant d'écrire du contenu supplémentaire (#51).

---

## 3. État réel par fonctionnalité

| Fonctionnalité | État | Preuve (test / fichier / issue) |
|---|---|---|
| Course, saut, double saut, saut court (≈ 0,6 m) | OK + APPAREIL | `tools/test_movement_jumps.gd` (MOV-15 = 0,607 m), `test_movement_walk.gd` ; #5 |
| Coyote time, tampon de saut | OK | `test_movement_jumps.gd`, `fighter_motor.gd` |
| Accélération / décélération au sol (MOV-14 : 70 m/s²) | ABSENT, par choix provisoire | `test_fighter_motor.gd:37` affirme « no ground accel yet » ; `COMBAT_SPEC.md` §3 |
| Plateformes traversables par-dessous, descente volontaire | OK | `test_movement_platforms.gd`, `test_movement_drop.gd` |
| Plateforme haute atteinte au double saut | OK | `test_spec_contract.gd` (CON-03) |
| Champignons rebondissants | OK + APPAREIL | `test_mushroom_bounce.gd` (sommet fixe 3,956, symétrique) ; #13 |
| Séparation entre combattants (pas de traversée) | OK + APPAREIL | `test_body_push.gd` ; #40 |
| Contrat d'entrées et clavier | OK | `test_input_contract.gd` |
| Joystick et A/X/Y/B multitouch, mode gaucher, taille, opacité | OK + APPAREIL | `test_touch_controls.gd`, `test_touch_layout.gd` (5 formats), `test_touch_ui.gd`, `test_touch_physics.gd` ; #6 |
| X1-X2-X3, coups haut/bas, aérien, landing lag, anti-infini | OK | `test_attacks.gd` (CMB-01..08, 10, 11), `test_fairness.gd` ; #8 |
| Hitstop | OK | `test_combat_contract.gd` |
| Garde, jauge, rupture, régénération | OK, avec écart de valeur | `test_guard.gd` ; coût de garde 1,0 au lieu de 3× dans la spec (PROPOSITION BAL-08) ; #9 |
| Parade au timing, anti-spam, Perfect Punish, immunité | OK + APPAREIL (timing ressenti) | `test_guard_parry.gd` (GRD-04..07) ; #9 |
| 4 spéciaux Y directionnels par personnage, cooldowns, 1 fois par vol, ralentissement non cumulable, dégâts de garde 15 % | OK | `test_specials.gd`, `test_guard.gd:75` ; #10 |
| Projectiles | OK | `scripts/combat/projectile.gd`, `test_specials.gd` |
| Intangibilité (sauvetage, réapparition) | OK | `test_intangible.gd` ; #48 |
| IA : 3 niveaux, sans triche, mannequin d'entraînement | OK | `test_ai.gd` (256 vérifications), `docs/design/AI_LEVELS.md` ; #15 |
| IA : remontée vers l'île en Smash | ABSENT | `docs/design/MODES.md` §7 ; #14 |
| Mode Arcade (enchaînement) | ABSENT | #15 |
| Survival PV, chute −15 PV, victoire au KO | OK | `test_modes_survival.gd` ; #14 |
| Smash : %, knockback croissant, vies, éjection, réapparition | OK + APPAREIL (ressenti) | `test_modes_smash.gd` (X3 éjecte vers 140 %) ; #14 |
| Minuterie 99 s / 180 s, manches au meilleur des 3, DI | ABSENT | `MODES.md` §7 ; MOD-02 ; #14 |
| Duel compétitif sans aléa | OK | `test_modes_competitive.gd` (2 simulations identiques) |
| Sélection du mode et du niveau d'IA, mémorisée | OK + APPAREIL | `test_mode_select.gd` |
| Sélection du personnage | ABSENT sur `main` | Travail en cours, non poussé (branche locale `codex/s4-issue-16-zephyr-terra`, commit WIP) ; #16 |
| Zephyr, Terra | ABSENT sur `main` | idem ; #16 |
| Sauvetage de Luna (1 par match, symétrique, désactivable) | OK + APPAREIL | `test_luna_rescue.gd` ; #13, #48 |
| Arène forêt magique « Elyndor suspendue » | OK + APPAREIL (rendu, coût GPU) | `test_arena_visuals.gd`, `test_world_visibility.gd`, `docs/design/ART_DIRECTION_ARENES.md` ; #11, #13 |
| Autres arènes | ABSENT | — |
| Animations synchronisées sur les frames, VFX, secousses | OK + APPAREIL | `test_combat_vfx.gd` (225 vérifications) ; #12 |
| Sons (7 sons générés par le code) | PARTIEL + APPAREIL | Les sons ne sont **jamais joués** en headless ; personne ne les a écoutés ; #12 |
| Musique | ABSENT | — |
| Réglages (effets réduits, secousses, commandes) | OK + APPAREIL | `test_settings.gd` |
| Menu pause | OK | `test_touch_ui.gd`, `test_settings.gd` |
| Sauvegarde de progression | ABSENT | Aucun `user://` hors réglages ; #17 |
| Quête des Quatre Sceaux | ABSENT | #18 |
| Legend : tirage 1/100 000, déblocage, cinématique d'environ 2 min | NON-FONC | `scripts/legend_unlock.gd` : prototype texte de 120 s, joignable seulement depuis la référence 2D (tirage **1/600 000**, `scripts/arena.gd:103`), elle-même inaccessible depuis #42 ; #19 |
| Mode en ligne entre amis | ABSENT | Aucune trace dans le code ; #51, #52 |
| Performance Android (FPS, chauffe, mémoire) | APPAREIL | `docs/qa/PERF_BASELINE.md` : CPU de l'hôte seulement ; #20 |
| Accessibilité (sous-titres, daltonisme, remappage) | PARTIEL | Effets réduits, taille et opacité des commandes ; le reste manque ; #21 |

---

## 4. Écarts entre le code et les spécifications, et contradictions

| # | Écart | Où | Décision prise par l'audit |
|---|---|---|---|
| E1 | La matrice de tests (§4–§7) marquait ❌ des exigences livrées en S2–S4 | `docs/design/TEST_MATRIX.md` | Ajout d'une revue datée du 2026-12-14 avec l'état réel et le test de preuve |
| E2 | README : « B/Y poses provisoires », « modes non sélectionnables », CI réduite à `test_baseline` | `README.md` | Réécrit (état réel, limites, commandes) |
| E3 | AGENTS.md : « la scène active est `arena_3d.tscn` », « première tâche #2 » | `AGENTS.md` | Mis à jour : scène principale `mode_select`, règles de fusion actuelles |
| E4 | La roadmap ignorait le mode en ligne et classait « 20 personnages » hors MVP | `docs/production/ROADMAP_CODEX.md` | Roadmap révisée : en ligne et 20 personnages deviennent des objectifs, avec leurs sprints |
| E5 | Cinématique de Legend : la bible dit « sans voix **chantée** » (README initial), le propriétaire demande « aucune voix **parlée** » | `docs/lore/BIBLE.md` §Legend | **Tranché le 2026-12-16** : ni voix parlée ni paroles chantées ; chœurs sans paroles permis (§9 bis) |
| E6 | Tirage 1/600 000 dans la référence 2D, contre 1/100 000 décidé | `scripts/arena.gd:103` | Référence historique figée, inaccessible ; conservée telle quelle et documentée, implémentation 3D à faire dans #19 |
| E7 | Coût de garde 1,0 par point de dégât contre 3 dans la spec | `fighter_stats.gd`, `COMBAT_SPEC.md` §8 | PROPOSITION BAL-08 (arbitrage S2) ; à valider en jeu |
| E8 | Accélération au sol spécifiée (MOV-14) mais non implémentée | `COMBAT_SPEC.md` §3, `test_fighter_motor.gd:37` | Reste ouvert dans #5 ; décision de ressenti sur téléphone |
| E9 | Minuterie, manches au meilleur des 3 et DI spécifiés mais absents | `COMBAT_SPEC.md` §10, `MODES.md` §7 | Restent ouverts dans #14 |
| E10 | `docs/SPRINT-v0.2.md` décrit un sprint de novembre 2026 comme « en cours » | `docs/SPRINT-v0.2.md` | Marqué « historique » |
| E11 | Les issues portent un gabarit générique sans critères mesurables | issues #5–#21 | Commentaire d'audit sur chaque issue : état réel, critères mesurables, tests et preuves attendus |

Aucune réintroduction de la voie « millions de kills » n'a été trouvée (recherche dans `*.gd` et `*.md`). Elle n'apparaît que comme « abandonnée » (README, BIBLE, CONTRATS_COHERENCE I-02 et I-04).

---

## 5. Bugs et problèmes prioritaires

| Priorité | Problème | Preuve | Suite |
|---|---|---|---|
| P0 | Aucune validation sur téléphone réel des fonctions S1–S4 | `TEST_MATRIX.md` §9 ; `DEVICE_VALIDATION.md` (DEV-01..38 non remplis) | #20, avancée en S5 |
| P0 | La QA émulateur de la CI ne rentre plus dans l'arène depuis #49 : elle capture l'écran de sélection, donc les erreurs de shader d'arène passent inaperçues | `tools/android_qa.sh:70` | #50 |
| P1 | Legend inaccessible dans le jeu 3D ; le prototype renvoie vers la scène 2D | `scripts/legend_unlock.gd:46` | #19 |
| P1 | Travail #16 (Zephyr, Terra) interrompu par une limite d'usage, non relu, non poussé | branche locale, commit WIP 9ebd47a | #16 |
| P1 | En Smash, l'IA ne cherche pas à revenir sur l'île | `MODES.md` §7 | #14 / #15 |
| P2 | Un projectile disparaît pendant un sauvetage de Luna | #48 | #48 |
| P2 | `test_settings` et `test_touch_ui` écrivent `user://settings.cfg` sur l'hôte | rapport de la PR #44 | à isoler (#7) |
| P2 | Version de l'APK figée (`version/code=2`, `0.2`) ; APK debug arm64 + x86_64 de 55 Mo | `export_presets.cfg` | #21 (release) |

Aucune régression n'a été trouvée sur `main` (§6).

---

## 6. Tests, CI et compilation

- **Suite locale sur `main` 269231f** : **38/38 PASS** en 295 s (annexe A). **38 suites** `tools/test_*.gd`, déterministes (`--fixed-fps 60`), échec sur toute ligne `ERROR:`.
- **CI GitHub** (30 dernières exécutions) : tout est vert.
  - `Headless tests` : 12/12, sur chaque PR vers `main`.
  - `Build Android APK` : 9/9, sur chaque push vers `main`, suite comprise.
  - `Android Emulator QA` : 9/9, Android 10 x86_64, lancement et logs. **Ne couvre plus l'arène depuis #49** (§5).
  - GitGuardian actif.
- **Couverture** :
  - bonne sur la logique : combat, modes, IA, entrées, disposition tactile ;
  - **nulle** sur l'audio réellement joué, le rendu GPU, la performance réelle, le ressenti tactile et la latence.
- **Outils hors suite** :
  - `tools/sim_ai_matches.gd` (équilibrage) ;
  - `tools/bench_physics.gd` (CPU de l'hôte) ;
  - `tools/measure_arena_render.gd` (appels de dessin estimés).

---

## 7. Issues et PR

- **27 PR** : toutes fusionnées, aucune ouverte ou obsolète. Pas de doublon constaté.
- **Issues fermées** :
  - #1–#4, avec preuves ;
  - **aucune issue de S1 à S4 fermée** : c'est conforme à la Definition of Done, qui exige une validation sur appareil.
- **Synchronisation issue ↔ PR** :

| Issue | PR liées | État réel | Fermable ? |
|---|---|---|---|
| #5 Physique, sauts | #23, #28, #40 | OK sauf MOV-14 | Non : téléphone + MOV-14 |
| #6 Multitouch | #25, #27, #32 | OK headless | Non : téléphone |
| #7 Architecture | #26, #29, #31, #33, #34 | M0–M3 faits, M4–M6 non | Non |
| #8 Attaques | #35, #38, #39, #41 | OK | Non : téléphone (ressenti) |
| #9 Garde, parade | #37, #38, #39 | OK | Non : téléphone (timing) |
| #10 Spéciaux | #36, #40 | OK, équilibrage partiel | Non |
| #11 Direction artistique, UI | #43, #44 | Arène et réglages faits | Non : téléphone (rendu) |
| #12 Animations, VFX, SFX | #45 | OK, sons jamais écoutés | Non : téléphone (audio) |
| #13 Forêt, Luna | #47 | OK | Non : téléphone |
| #14 Modes | #49 | Partiel : minuterie, manches, DI | Non |
| #15 IA, entraînement | #46 | Partiel : Arcade | Non |
| #16 Zephyr, Terra | aucune (travail local) | Absent sur `main` | Non |
| #17–#19 | aucune | Absent | Non |
| #20, #21 | aucune | Non démarré | Non |
| #48 Luna, suivi | #49 | 2 points sur 4 | Non |

- **Nouvelles issues créées par l'audit** :
  - #50 QA émulateur dans l'arène (S5, P0) ;
  - #51 spike netcode et déterminisme (S6, P0) ;
  - #52 mode en ligne entre amis (S9) ;
  - #53 pipeline vers 20 personnages (S10) ;
  - #54 parcours joueur (S6) ;
  - #55 arènes des autres royaumes (S10).

---

## 8. Roadmap révisée (résumé)

Le détail figure dans `docs/production/ROADMAP_CODEX.md`. **Ordre retenu et justification** :
1. **S5 — Stabilisation et preuve réelle** : campagne sur téléphone (#20, avancée), QA émulateur dans l'arène, fin de #16 (4 personnages) et #48, dette documentaire.
   - Justification : chaque sprint de contenu supplémentaire construit sur un ressenti jamais mesuré par un humain sur téléphone.
2. **S6 — Spike réseau et parcours joueur** : mesure du déterminisme multi-appareils et choix de l'architecture en ligne, avant d'écrire plus de contenu ; écran titre, sélection du personnage, options.
   - Justification : le mode en ligne impose des contraintes (simulation déterministe, entrées seules sur le réseau) qu'il est bien moins cher d'adopter tôt. **Écart assumé** avec l'ordre proposé par le propriétaire, où le réseau arrive en 10e position.
3. **S7 — Modes et IA complets** : minuterie, manches, DI, IA qui revient sur l'île, Arcade (#14, #15).
4. **S8 — Progression et Legend** : sauvegarde (#17), quête (#18), Legend et cinématique d'environ 2 min (#19).
5. **S9 — En ligne, MVP entre amis** (nouvelle issue), selon le résultat du spike de S6.
6. **S10 — Contenu** : pipeline de personnages vers 20, nouvelles arènes (nouvelle issue, #13 pour les arènes).
7. **S11 — Optimisation et bêta Android** (#20 pour la campagne finale, #21).

---

## 9. Risques nécessitant une validation humaine

1. **Ressenti sur téléphone** : sauts, multitouch, timing de la parade, lisibilité, sons, fluidité. Seul le propriétaire peut le valider (#20).
2. **Cinématique de Legend** : « aucune voix parlée » est consigné. Le chant est-il aussi exclu ? L'ancienne bible disait « sans voix chantée ».
3. **Valeurs en PROPOSITION** :
   - coût de garde 1,0 ;
   - chute à −15 PV en Survival ;
   - formule de knockback Smash ;
   - IA Normal par défaut ;
   - 1 sauvetage de Luna par match.
4. **Mode en ligne** : choix entre service de relais, serveur dédié ou pair à pair. Toute option payante (serveur, relais) exige l'accord du propriétaire (dépenses).
5. **Roster de 20** : les noms et le lore des 16 personnages restants sont à fournir ou à valider par le propriétaire. Les agents n'inventent aucun canon.
6. **Publication** : aucune release publique sans accord.

---

## 9 bis. Réponses du propriétaire (2026-12-16)

1. **PR #56** : fusion autorisée (commit `61dd7d6`).
2. **Cinématique de Legend** : ≈ 2 minutes, **aucune voix parlée et aucune parole chantée**. Les chœurs sans paroles sont permis s'ils servent l'ambiance mystérieuse et épique (`docs/lore/BIBLE.md` §Legend).
3. **Valeurs en PROPOSITION** (garde 1,0 ; −15 PV par chute en Survival ; formule Smash ; IA Normal par défaut ; 1 sauvetage de Luna par match) : **validées provisoirement**, à réajuster après le test sur téléphone (#20).
4. **Hébergement en ligne** : aucun service payant. L'étude #51 se fait sur les machines existantes ; des options chiffrées seront présentées avant le S9.
5. **16 personnages** : les agents proposent une liste (nom, royaume, rôle) que le propriétaire valide. Rien ne devient canon sans son accord (#53).
6. **Règle de fusion** : les PR de **documentation et de tests** peuvent être fusionnées sans demander, CI verte. Toute PR qui touche au **code de jeu** attend l'accord explicite du propriétaire.
7. **Suite** : S5 dans l'ordre #50, #16, #48. Le propriétaire teste lui-même l'APK S4a sur son téléphone.

---

## 10. Les trois prochaines actions

1. **Campagne de test sur téléphone avec l'APK S4a**, en suivant `docs/qa/DEVICE_VALIDATION.md` : une vidéo et une checklist DEV-01..38. Elle débloque la clôture de #5, #6 et #8–#13.
2. **Rétablir la QA émulateur dans l'arène**, puis **terminer et relire #16** (Zephyr, Terra, sélection du personnage) pour atteindre 4 personnages équilibrés.
3. **Spike netcode** : mesurer le déterminisme de la simulation entre deux appareils et choisir l'architecture en ligne avant d'ajouter du contenu.

---

## Annexe A — Résultat de la suite locale

Exécution du 2026-12-14 sur `main` 269231f (hôte arm64, 2 CPU chargés) :

```
PASS  tools/test_ai.gd  28.828s
PASS  tools/test_architecture.gd  2.474s
PASS  tools/test_arena_visuals.gd  2.505s
PASS  tools/test_attacks.gd  4.937s
PASS  tools/test_baseline.gd  2.422s
PASS  tools/test_body_push.gd  10.142s
PASS  tools/test_bot.gd  10.622s
PASS  tools/test_combat_contract.gd  7.770s
PASS  tools/test_combat_vfx.gd  11.744s
PASS  tools/test_fairness.gd  7.024s
PASS  tools/test_fighter_combat.gd  5.465s
PASS  tools/test_fighter_motor.gd  2.774s
PASS  tools/test_fighter_stats.gd  8.171s
PASS  tools/test_forest.gd  6.506s
PASS  tools/test_frost.gd  7.236s
PASS  tools/test_guard.gd  8.404s
PASS  tools/test_guard_parry.gd  7.965s
PASS  tools/test_harness.gd  3.921s
PASS  tools/test_input_contract.gd  2.380s
PASS  tools/test_intangible.gd  2.888s
PASS  tools/test_luna_rescue.gd  3.499s
PASS  tools/test_mode_select.gd  2.375s
PASS  tools/test_modes_competitive.gd  9.262s
PASS  tools/test_modes_smash.gd  26.999s
PASS  tools/test_modes_survival.gd  9.097s
PASS  tools/test_movement_drop.gd  6.294s
PASS  tools/test_movement_jumps.gd  7.865s
PASS  tools/test_movement_platforms.gd  10.482s
PASS  tools/test_movement_walk.gd  12.630s
PASS  tools/test_mushroom_bounce.gd  8.864s
PASS  tools/test_settings.gd  7.429s
PASS  tools/test_spec_contract.gd  4.966s
PASS  tools/test_specials.gd  6.702s
PASS  tools/test_touch_controls.gd  2.514s
PASS  tools/test_touch_layout.gd  3.680s
PASS  tools/test_touch_physics.gd  6.938s
PASS  tools/test_touch_ui.gd  9.146s
PASS  tools/test_world_visibility.gd  10.234s
Total : 38 suites, 38 PASS, 0 FAIL, durée 294.982s
```

Risque relevé : `test_ai.gd` (28,8 s) et `test_modes_smash.gd` (27,0 s) approchent du délai de 60 s par suite sur un hôte chargé (la CI x86_64 les passe en environ 50 s pour la suite entière).
