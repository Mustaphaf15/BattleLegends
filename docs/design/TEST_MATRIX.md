# Matrice de tests — combat, mouvement, entrées, modes

Statut : **PROPOSITION** (issue #4). Référence des exigences : `docs/design/COMBAT_SPEC.md`. Frames à 60 Hz.

Types :
- **H** = headless automatique (`tools/test_*.gd`, Godot 4.4.1, sortie `tests: PASS`).
- **E** = émulateur Android / exécution éditeur (rendu, UI, entrées souris ou tactile émulée).
- **R** = **appareil Android réel obligatoire** (multitouch, latence, focus système). Un test H ou E ne vaut jamais validation R.

Statut actuel sur main : ✅ passe, ❌ échoue / non implémenté, — non applicable avant l'issue liée.

Revue QA du 2026-12-12 (main `8b5bb06`, 13 suites `tools/test_*.gd`) :
- les colonnes « Main » des §1 à §3 ont été revérifiées en lisant les tests eux-mêmes ;
- une colonne « Appareil réel » a été ajoutée aux §2 et §3 ;
- les §4 à §8 n'ont pas été revus dans cette passe.

Procédure sur téléphone : `docs/qa/DEVICE_VALIDATION.md`. **Aucune validation sur téléphone réel n'a encore eu lieu.**

## 0. Revue d'audit du 2026-12-14 (main `269231f`, 38 suites) — fait foi sur les colonnes « Main » des §4 à §7

Les colonnes « Main » des §4 à §7 ci-dessous datent d'avant S2 et sont **périmées** : ce tableau les remplace. ✅ = implémenté et couvert par le test cité ; ❌ = non implémenté ; ⚠️ = implémenté avec écart à la spec. Aucune ligne n'est validée sur téléphone réel (§9).

| ID | État | Preuve | Remarque |
|---|---|---|---|
| CMB-01 à CMB-08, CMB-10 | ✅ | `tools/test_attacks.gd` (IDs cités dans le test) | |
| CMB-09 Hitstop | ✅ | `tools/test_combat_contract.gd` | |
| CMB-11 Anti-infini | ✅ | `tools/test_attacks.gd` (`test_anti_infinite`), `tools/test_fairness.gd` | fin de protection quand on agit (#41) |
| CMB-12 Lisibilité | ⚠️ | captures redroid `evidence/anim-*.png` | **R** requis |
| GRD-01, GRD-03 à GRD-07 | ✅ | `tools/test_guard.gd`, `tools/test_guard_parry.gd` | |
| GRD-02 Jauge | ⚠️ | `tools/test_guard.gd` | coût 1,0 × dégâts (PROPOSITION BAL-08) au lieu de 3 |
| GRD-08 IA ne spamme pas B | ⚠️ | `tools/test_ai.gd` (garde après temps de réaction) | mesure 200 s IA vs IA non faite |
| SPC-01 à SPC-04 | ✅ | `tools/test_specials.gd` | |
| SPC-05 Garde contre spécial | ✅ | `tools/test_guard.gd:75` (15 %) | |
| SPC-06 Différenciation | ✅ | `tools/test_specials.gd`, `data/fighters/*.tres` | |
| MOD-01, MOD-03, MOD-06 | ✅ | `tools/test_modes_survival.gd` | chute −15 PV, 90 f intangible |
| MOD-02 Minuterie | ❌ | — | #14 |
| MOD-04, MOD-05 | ✅ | `tools/test_modes_smash.gd` | X3 éjecte Cinder vers 140 % |
| MOD-07 Presets sans aléa | ✅ | `tools/test_modes_competitive.gd` | |
| MOV-14 Accélération | ❌ | `tools/test_fighter_motor.gd:37` (« no ground accel yet ») | #5 |
| INP-03 Seuil directionnel | ✅ | `tools/test_specials.gd`, `tools/test_attacks.gd` (résolution par dominance dans `fighter_specials.gd:164`) | |
| BAL-01 à BAL-10 | ⚠️ | `tools/sim_ai_matches.gd`, `docs/design/AI_LEVELS.md` | 2 personnages seulement ; BAL-10 **R** |
| DEV-31 Réglages après redémarrage | ⚠️ | `tools/test_settings.gd` (écriture/relecture) | redémarrage réel **R** |

## 1. Contrat spec ↔ scène (déjà automatisé)

| ID | Exigence | Type | Procédure | Pass / Fail | Issue | Main |
|---|---|---|---|---|---|---|
| CON-01 | Physique à 60 ticks/s | H | `tools/test_spec_contract.gd` | `Engine.physics_ticks_per_second == 60` | #4 | ✅ |
| CON-02 | Origine du combattant aux pieds | H | idem | bas de la capsule à y = 0 local | #4 | ✅ |
| CON-03 | Chaque plateforme traversable accessible par une chaîne de sauts simples depuis le sol | H | idem (recherche en largeur, dénivelé < `v²/2g − 0,1`, portée horizontale) | 3/3 plateformes atteintes | #4, #5 | ✅ |
| CON-04 | Rebond champignon remonte au-dessus du sol | H | idem | pic > dessus du sol + 1 m | #4 | ✅ |
| CON-05 | Montée à travers une traversable puis atterrissage dessus | H | idem : sol sous LeftPlatform, saut, 90 ticks | pic > 2,0 ; au sol à y = 2,0 ± 0,1 | #5 | ✅ |

## 2. Mouvement et plateformes (#5)

Colonne **Appareil réel** :
- **requis** : l'item fait partie de la validation sur téléphone exigée pour clore l'issue ;
- **contrôle** : la logique est prouvée en headless, mais le ressenti est vérifié sur téléphone ;
- **non** : le headless suffit.

Les numéros `DEV-xx` renvoient à `docs/qa/DEVICE_VALIDATION.md`.

| ID | Exigence | Type | Procédure | Pass / Fail | Issue | Main | Appareil réel |
|---|---|---|---|---|---|---|---|
| MOV-01 | Hauteur de saut simple | H | saut depuis le sol, mesurer le pic | pic − départ = `jump_speed²/2g` ± 0,08 m | #5 | ✅ `test_movement_jumps.gd` (2,37 mesuré / 2,33 théorique ; tolérance du test **0,12 m**) | contrôle DEV-10 |
| MOV-02 | Coyote time | H | marcher hors du bord, presser A au tick k après la perte du sol | saut accepté pour k ≤ 6, refusé pour k ≥ 7 | #5 | ✅ `test_movement_jumps.gd` (k = 1 à 7) | non |
| MOV-03 | Jump buffer | H | presser A k ticks avant l'atterrissage (sans saut aérien dispo) | saut à l'atterrissage pour k ≤ 6, ignoré pour k ≥ 7 | #5 | ✅ `test_movement_jumps.gd` (k = 1 à 7) | non |
| MOV-04 | Double saut | H | saut, A au sommet | 2e impulsion `double_jump_speed` ; 3e A ignoré | #5 | ✅ `test_movement_jumps.gd` | contrôle DEV-08 |
| MOV-05 | Réinitialisation du saut aérien | H | double saut, atterrir, re-sauter deux fois ; idem après rebond champignon | 2 sauts disponibles à chaque fois | #5 | ✅ `test_movement_jumps.gd` (atterrissage et champignon) | contrôle DEV-19 |
| MOV-06 | Sol → Upper avec double saut | H | sous UpperPlatform, saut + double saut | atterrit sur y = 3,25 ± 0,1 | #5 | ✅ `test_movement_drop.gd` ; chaîne tactile → physique : `test_touch_physics.gd` | **requis** DEV-11, DEV-12 |
| MOV-07 | Montée traversante sans accroc | H | saut depuis sous chaque traversable | aucune collision avec le dessous, vy jamais forcée à 0 en montée | #5 | ✅ `test_movement_platforms.gd` (3 traversables) | contrôle DEV-18 |
| MOV-08 | Atterrissage à vitesse de chute max | H | lâcher depuis y = 8 au-dessus de chaque traversable | atterrit sur la plateforme, aucun passage au travers | #5 | ✅ `test_movement_platforms.gd` (enfoncement ≤ 0,03 m, sans rebond) | contrôle DEV-18 |
| MOV-09 | Descente volontaire bas + A | H | sur traversable, axe y = −1 + A | passe sous la plateforme en ≤ 12 f ; saut aérien conservé | #5 | ✅ `test_movement_drop.gd` ; en tactile : `test_touch_physics.gd` | **requis** DEV-14 |
| MOV-10 | Bas + A sur sol plein | H | sur MainPlatform | saut normal, pas de chute | #5 | ✅ `test_movement_drop.gd` | contrôle DEV-15 |
| MOV-11 | Pas de descente involontaire | H | sur traversable, axe y = −0,4 (sous seuil) + A | saut normal | #5 | ✅ `test_movement_drop.gd` | contrôle DEV-16 |
| MOV-12 | Tolérance de bord | H | combattant immobile, centre à d ∈ {0 ; 0,1 ; 0,2 ; 0,25} m au-delà de chaque bord | reste supporté, enfoncement ≤ 0,02 m ; à d = 0,4 m il tombe | #5 | ✅ `test_movement_platforms.gd` (4 supports × 2 bords, d ∈ {−0,2 ; 0 ; 0,1 ; 0,2 ; 0,25} ; tolérance du test **0,025 m**) | **requis** DEV-17 |
| MOV-13 | Aucune chute injustifiée | H | 600 ticks de marche aller-retour sur chaque plateforme, sans A | jamais sous le dessus de la plateforme de départ tant que le centre est dans les bornes ± 0,25 | #5 | ✅ `test_movement_walk.gd` (**400** ticks par support) | **requis** DEV-17 |
| MOV-14 | Accélération / décélération | H | axe 0 → 1 → 0 | vitesse max atteinte en 6 ± 1 f, arrêt en ≤ 5 f | #5 | ❌ non implémenté : vitesse instantanée (`velocity.x = move.x × move_speed`) | non |
| MOV-15 | Saut court | H | A relâché au tick 1 | pic ≈ 0,6 m ± 0,1 (décision 2026-12-12) | #5 | ✅ `test_movement_jumps.gd` (0,607 m) | **requis** DEV-13 (appui réel au doigt) |
| MOV-16 | Combattants restent sur le plan z = 0 | H | `test_architecture.gd` | `|z| < 0,001` | #5 | ✅ | non |
| MOV-17 | Ressenti saut/plateformes | E → R | parcours sol → Left → Upper → Right → sol, 10 fois | aucune chute ou saut perdu observé | #5 | — non automatisable | **requis** DEV-20 |

## 3. Entrées et multitouch (#6)

Les tests headless injectent des `InputEventScreenTouch` et des `InputEventScreenDrag` par `Window.push_input`. Ils prouvent la **logique** multitouch, pas le comportement d'un écran tactile réel : pilote, palm rejection, gestes système, latence. Pour les lignes marquées « **appareil réel requis** », aucun statut ✅ de la colonne Main ne vaut validation.

| ID | Exigence | Type | Procédure | Pass / Fail | Issue | Main | Appareil réel |
|---|---|---|---|---|---|---|---|
| INP-01 | Zone morte joystick | H | injecter axe 0,15 puis 0,25 | 0 puis vitesse > 0 | #6 | ✅ `test_touch_controls.gd` (vérifié sur l'axe produit) | contrôle DEV-32 |
| INP-02 | Vitesse analogique proportionnelle | H | axe 0,6 | vitesse = `move_speed × 0,5` ± 5 % | #6 | ✅ partiel : axe 0,6 → 0,5 testé (`test_touch_controls.gd`) ; vitesse = `move.x × move_speed` par construction, non mesurée | contrôle DEV-32 |
| INP-03 | Seuil directionnel haut/bas/côté | H | vecteurs (0,5 ; 0,5), (0 ; 0,6), (0,3 ; −0,6) | neutre-diagonale résolue par dominance, haut, bas | #6, #8 | ❌ non testé (directions d'attaque : #8) | non |
| INP-04 | Boutons actifs sur pression | H/E | émettre `button_down` / touch pressed sans relâcher | action déclenchée au tick suivant | #6 | ✅ `test_touch_controls.gd` (A, X, Y, B à l'appui, relâchement au lever) | contrôle DEV-08 |
| INP-05 | Relâchement à la perte de focus (logique) | H | B maintenu + axe ; `NOTIFICATION_APPLICATION_FOCUS_OUT` | axe = 0, garde relâchée, buffers vidés | #6 | ✅ `test_touch_controls.gd`, `test_input_contract.gd` (axe, 4 actions, doigts, fronts en attente) | non (voir INP-09) |
| INP-06 | **Déplacement + saut simultanés** | **R — appareil réel obligatoire** | doigt gauche maintenu sur joystick, doigt droit tape A | le combattant saute sans interrompre le déplacement, 20/20 essais | #6 | logique H ✅ (`test_touch_controls.gd`) ; **appareil réel requis, non fait** | **requis** DEV-01 |
| INP-07 | **Déplacement + saut + attaque simultanés** | **R — appareil réel obligatoire** | joystick maintenu, A puis X pendant le saut (3 doigts possibles) | saut + attaque aérienne exécutés, déplacement continu, 20/20 | #6, #8 | logique H ✅ (3 doigts, `test_touch_controls.gd`) ; **appareil réel requis, non fait** | **requis** DEV-02, DEV-03, DEV-04 |
| INP-08 | **Maintien B pendant déplacement/attaque adverse** | **R — appareil réel obligatoire** | B maintenu 5 s, joystick bougé simultanément, bot attaque | garde active tout le long, aucune perte de garde au mouvement du joystick | #6, #9 | logique H ✅ (B tenu pendant le joystick ; garde réelle : #9) ; **appareil réel requis, non fait** | **requis** DEV-05 |
| INP-09 | **Relâchement à la perte de focus** | **R — appareil réel obligatoire** | joystick + B maintenus, notification système / bouton accueil, retour | au retour : aucun mouvement ni garde « collés » | #6 | logique H ✅ (notification simulée) ; **appareil réel requis, non fait** | **requis** DEV-23 à DEV-26 |
| INP-10 | **Parade au timing en tactile** | **R — appareil réel obligatoire** | 20 tentatives de parade sur X du bot | taux de réussite ≥ 50 % pour un testeur entraîné ; aucune parade sans pression | #6, #9 | — parade non implémentée (#9) | **requis** après #9 |
| INP-11 | **Latence tactile** | **R — appareil réel obligatoire** | vidéo 240 fps, toucher → changement de pose | ≤ 1 frame de jeu + latence matérielle mesurée | #6 | — non automatisable ; **appareil réel requis, non fait** | **requis** DEV-09 |
| INP-12 | **Tailles d'écran / mode gaucher** | **R — appareil réel obligatoire** (+ E pour les ratios) | 16:9, 19,5:9, 20:9 ; mode gaucher | boutons atteignables au pouce, aucun chevauchement | #6 | logique H ✅ (`test_touch_controls.gd` : 16:9, 19,5:9, 20:9, 16:10 × droitier/gaucher, dans l'écran, ≥ 48 dp, sans chevauchement ni champignon masqué ; persistance non testée) ; **appareil réel requis, non fait** | **requis** DEV-27 à DEV-31 |
| INP-13 | Pause / reprise | E + R | pause pendant saut et garde | reprise sans entrée fantôme | #6 | logique H ✅ (`test_touch_controls.gd` : bouton pause en multitouch, reprise sans entrée rejouée) ; **appareil réel requis, non fait** | **requis** DEV-21, DEV-22 |

## 4. Combat normal (#8)

| ID | Exigence | Type | Procédure | Pass / Fail | Issue | Main |
|---|---|---|---|---|---|---|
| CMB-01 | Frames X1 | H | X au tick 0, observer hitbox | active aux ticks 6–8 exactement | #8 | ❌ (impact unique au tick 9) |
| CMB-02 | Chaîne X-X-X sur hit | H | X répété dans la fenêtre | 3 coups, 20 dégâts, victime jamais actionnable entre les coups | #8 | ❌ |
| CMB-03 | Pas d'annulation sur whiff | H | X-X dans le vide | X2 refusé jusqu'à la fin de recovery X1 | #8 | ❌ |
| CMB-04 | Hauteur prise en compte | H | cible 1,5 m plus haut, X sol | aucun hit ; haut+X touche | #8 | ✅ partiel (`|dy| ≤ 0,9` actuel) |
| CMB-05 | Portée | H | cibles à 1,2 / 1,4 / 1,8 m | X1 touche ≤ 1,30 m seulement | #8 | ❌ (1,7 m) |
| CMB-06 | Un seul hit par activation | H | hitbox active 3 f sur cible immobile | dégâts appliqués une fois | #8 | ✅ (1 f active) |
| CMB-07 | Pas de hit derrière | H | cible 0,5 m derrière | aucun hit | #8 | ✅ |
| CMB-08 | Attaque aérienne + landing lag | H | X en l'air, atterrir pendant l'active | 6 f de landing lag | #8 | ❌ |
| CMB-09 | Hitstop | H | hit X1 | positions figées 4 f pour les deux | #8 | ❌ |
| CMB-10 | Avantage de frame conforme | H | mesurer pour chaque normal | valeurs du tableau §6 ± 0 f | #8 | ❌ |
| CMB-11 | Anti-infini | H | IA scriptée tentant toute boucle X/spécial | aucune séquence > 4 coups sans ≥ 10 f actionnables | #8, #10 | — |
| CMB-12 | Lisibilité des coups | E | capture vidéo | anticipation visible avant chaque active | #8 | — |

## 5. Garde, parade, Perfect Punish (#9)

| ID | Exigence | Type | Procédure | Pass / Fail | Issue | Main |
|---|---|---|---|---|---|---|
| GRD-01 | Garde annule les dégâts normaux | H | B maintenu, X1 adverse | 0 dégât, blockstun 10 f | #9 | ❌ (pose seulement) |
| GRD-02 | Jauge de garde | H | spam X sur garde | jauge −3 × dégâts par coup ; brisée à 0 → 60 f | #9 | ❌ |
| GRD-03 | Régénération jauge | H | 45 f sans coup | +20/s ensuite | #9 | ❌ |
| GRD-04 | Parade dans la fenêtre | H | B pressé k ticks avant la 1re active adverse | k ≤ 6 : parade, attaquant stun 45 f ; k ≥ 7 : garde simple | #9 | ❌ |
| GRD-05 | Anti-spam parade | H | B relâché < 20 f puis re-pressé | pas de fenêtre de parade | #9 | ❌ |
| GRD-06 | Perfect Punish | H | parade puis 4 X | 4e coup ×1,5, total ≤ 25 PV, fin du stun | #9 | ❌ |
| GRD-07 | Immunité post-PP | H | 2e parade < 3 s après PP | pas de Parry-Stunned | #9 | ❌ |
| GRD-08 | IA ne spamme pas B | H | 200 s IA vs IA | parades ≤ 30 % des coups reçus ; garde maintenue ≤ 40 % du temps | #9, #15 | — |

## 6. Spéciaux (#10)

| ID | Exigence | Type | Procédure | Pass / Fail | Issue | Main |
|---|---|---|---|---|---|---|
| SPC-01 | Directions Y | H | Y, côté+Y, haut+Y, bas+Y | 4 spéciaux distincts déclenchés | #10 | ❌ |
| SPC-02 | Cooldowns | H | Y répété | refusé avant CD, accepté après | #10 | ❌ |
| SPC-03 | Haut+Y 1×/vol | H | haut+Y deux fois en l'air | 2e refusé ; réarmé à l'atterrissage | #10 | ❌ |
| SPC-04 | Ralentissement non cumulable | H | 2 Éclats de givre | ralentissement 20 % une seule fois, durée réinitialisée | #10 | ❌ |
| SPC-05 | Garde contre spécial | H | spécial sur garde | 15 % de dégâts | #9, #10 | ❌ |
| SPC-06 | Différenciation Frost/Cinder | H | comparer paramètres chargés | Frost vitesse > Cinder ; Cinder dégâts > Frost | #10 | ✅ partiel (7,0 vs 4,4 ; 12 vs 9 inversé) |

## 7. Modes (#14)

| ID | Exigence | Type | Procédure | Pass / Fail | Issue | Main |
|---|---|---|---|---|---|---|
| MOD-01 | Survival : victoire à 0 PV | H | réduire PV adverses à 0 | message victoire, combats figés | #14 | ✅ |
| MOD-02 | Survival : minuterie | H | 99 s simulées | victoire au % PV | #14 | ❌ |
| MOD-03 | Survival : sortie de zone | H | combattant à y < −6 | respawn, −15 PV, 90 f invulnérable | #14 | ❌ (respawn sans pénalité à y < −8) |
| MOD-04 | Smash : éjection croissante | H | X3 à 0 %, 50 %, 100 % | vitesse d'éjection croissante selon formule | #14 | ❌ |
| MOD-05 | Smash : KO par zone | H | dépasser x = ±14 | vie perdue, respawn | #14 | ❌ |
| MOD-06 | Rejouer réinitialise tout | H | après fin de manche | PV, positions, timers, buffers, jauges à l'état initial | #14 | ✅ partiel (`reset_fighter`) |
| MOD-07 | Presets sans aléa | H | 2 simulations même graine | résultats identiques | #14 | — |

## 8. Équilibrage

Voir `COMBAT_SPEC.md` §11 (BAL-01 à BAL-10). Tous en **H** sauf BAL-10 (**R**). Exécution prévue en S2 via un script de simulation IA vs IA dédié, hors `run_tests.sh` si la durée dépasse 60 s.

## 9. Validation sur appareil réel (QA, #5 #6 #20)

La procédure pas à pas, la checklist `DEV-01` à `DEV-38` et le modèle de rapport sont dans `docs/qa/DEVICE_VALIDATION.md`.

Items sans équivalent dans les §2 et §3 :

| DEV | Exigence | Couverture headless | Appareil réel |
|---|---|---|---|
| DEV-03 | A + X simultanés sans joystick | ✅ (`test_touch_controls.gd`, simultanéité via `push_input`) | **requis** |
| DEV-06, DEV-07 | Doigt qui glisse hors d'un bouton, ou d'un bouton à l'autre | ✅ (`test_touch_controls.gd`, `_test_finger_slides_off_button`) | **requis** |
| DEV-30 | Opacité des commandes | partiel : le réglage s'applique, la lisibilité n'est pas testée | **requis** |
| DEV-31 | Réglages conservés après redémarrage | ❌ non testé (`persist_touch_config` désactivé en test) | **requis** |
| DEV-33 | Ressenti du joystick | — | **requis** |
| DEV-34, DEV-35 | Lisibilité du HUD, Rejouer | partiel : Rejouer est testé dans `test_bot.gd`, la lisibilité ne l'est pas | **requis** |
| DEV-36 à DEV-38 | FPS, chauffe sur 10 min, mémoire | mesure CPU hôte seulement (`tools/bench_physics.gd`, `docs/qa/PERF_BASELINE.md`) | **requis** (#20) |
