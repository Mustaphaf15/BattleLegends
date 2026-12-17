# Audit monde S3 — Forêt d'Elyndor et sauvetage de Luna (#13)

> Issue : #13 « Forêt enchantée et Luna prototype ». Branche `codex/s3-issue-13-foret-luna`,
> partie de `main` d5785ec. Toutes les valeurs chiffrées ci-dessous sont des **PROPOSITIONS**
> réglables (`@export`), sauf mention contraire.
> Mesures : Godot 4.4.1 headless, `--fixed-fps 60`, scène `scenes/arena_3d.tscn`. Ce ne sont
> pas des validations sur téléphone.

## 1. État avant #13 (main d5785ec)

### 1.1 Géométrie de jeu

| Élément | Position | Collision | Remarque |
|---|---|---|---|
| Plateforme principale | (0 ; 0 ; 0) | boîte 18 × 1 × 4 | dessus y = 0,5, bords x = ±9 |
| Plateforme haute | (0 ; 3 ; 0) | boîte 4 × 0,5 × 2, traversable | dessus 3,25 |
| Plateformes latérales | (±5,5 ; 1,8 ; 0) | boîte 3 × 0,4 × 2, traversables | dessus 2,0, x de 4 à 7 |
| Champignons | (±9,8 ; −0,9 ; 0) | chapeau 1,2 × 0,18 × 1, dessus y = −0,21 | x de 9,2 à 10,4 : à cheval sur le bord de l'île |

Plateformes traversables (`scripts/one_way_platform.gd`) : la décision est prise par chaque
combattant juste avant son `move_and_slide()` (`FighterMotor._update_one_way`). Montée ou pieds
sous le dessus : on traverse ; descente pieds au-dessus : on atterrit ; bas + A : on descend.
Couvert par `tools/test_movement_platforms.gd` et `tools/test_forest.gd`. **Pas d'écart** avec
l'issue ; rien n'est modifié.

### 1.2 Champignons rebondissants (`scripts/mushroom.gd`)

- Une zone (`BounceTrigger`) détecte un combattant qui descend ou qui est posé sur le chapeau ;
  sa vitesse verticale devient `bounce_speed` = 14,5 m/s ; le saut aérien est rendu (D9).
- Un seul rebond par entrée, puis délai de 0,8 s (compté en secondes flottantes).
- Même code pour les deux combattants ; aucun tirage aléatoire.
- **Écart 1 — hauteur variable.** Le point de départ et la première image dépendent de
  l'arrivée : la zone accepte des pieds jusqu'à ≈ 0,17 m au-dessus du chapeau, et le Motor
  applique ou non un tick de gravité selon qu'il lit encore le sol. Mesure (lâcher à l'aplomb
  du chapeau, vitesse nulle) :

  | Hauteur de chute au-dessus du chapeau | 0,6 m | 1,5 m | 3,0 m | 5,0 m |
  |---|---|---|---|---|
  | Sommet des pieds, avant (y) | 3,750 | 3,956 | 3,956 | 3,956 |

  Soit 0,21 m d'écart selon l'arrivée : rebond peu lisible, pas « fixe ».
- **Écart 2 — aucun retour** : ni animation ni son au rebond.

### 1.3 Chute dans le vide : que se passe-t-il aujourd'hui ?

`FighterMotor.tick()` contient un filet de sécurité « temporaire » : quand les pieds passent
sous **y = −8**, le combattant est replacé à son `spawn_position`, vitesse nulle, et le Motor est
réinitialisé.

Mesure : Frost lâché en x = 12 (au-delà du champignon), y = 0,6 :
- il passe sous le bord bas de l'écran (y ≈ −5,3 au plan de jeu) puis réapparaît au tick 51 à son
  point de départ (−3,5 ; 0,6) ;
- santé inchangée (100 → 100), `match_active` reste vrai, pas de défaite.

C'est donc une **réapparition gratuite et illimitée**, sans perte de vie ni de manche. Il n'existe
pas encore de règle de match « Smash » (perte de vie, défaite par chute) : elle relève d'un
autre ticket. **Conservé tel quel** : après le dernier sauvetage de Luna (ou si Luna est
désactivée), une chute produit exactement ce comportement.

Avec la caméra fixe, un combattant qui tombe est invisible pendant ≈ 0,2 s avant de réapparaître.
Rien n'indiquait la chute.

### 1.4 Visibilité aux bords

Caméra orthographique fixe (`size` 15, position (0 ; 5,25 ; 20), angle −8,5°). Au plan de jeu
(z = 0) l'écran couvre y ∈ [−5,3 ; 9,8] et x ∈ [−13,3 ; 13,3] en 16:9 (±16,7 en 20:9). Les
champignons (x = ±9,8) et les bords (x = ±9) sont donc bien dans le cadre. Le sommet d'un double
saut depuis la plateforme haute est déjà contrôlé par `tools/test_arena_visuals.gd`. Rien ne
contrôlait les bords, le rebond ni une chute.

### 1.5 Écarts avec l'issue #13

| Attendu (#13) | Avant | Après cette branche |
|---|---|---|
| Plateformes | conformes | inchangées |
| Champignons rebondissants lisibles | hauteur variable, aucun retour | hauteur fixe, écrasement, son (§2) |
| Visibilité des combats | non vérifiée aux bords | vérifiée, caméra fixe suffisante (§4) |
| Sauvetage unique paramétrable | absent | `LunaRescue` (§3) |
| Désactivable en compétition | — | `rescues_per_fighter = 0` |
| Pas d'avantage aléatoire injuste | — | aucun tirage ; même trajet en miroir, même durée |

## 2. Champignons : rebond déterministe

`scripts/mushroom.gd` :
- au rebond, les pieds sont replacés **sur le dessus du chapeau** et la vitesse est corrigée du
  tick de gravité que le Motor appliquera (ou non) juste après : le départ est identique dans
  tous les cas ;
- `predicted_apex(gravité)` calcule le sommet tick par tick comme le Motor ;
- délai en **ticks entiers** (`cooldown_ticks` = 48, soit 0,8 s, comportement inchangé) ;
- écrasement du chapeau : `squash_ticks` = 12, `squash_amount` = 0,32 (aplati puis retour au
  repos ; l'emprise au repos, lue par l'évitement des commandes tactiles, ne change pas) ;
- son : `jump` de `scripts/audio/sfx_bank.gd` (aucun fichier ajouté), joué plus aigu
  (`bounce_pitch` 1,45, −6 dB, bus « SFX ») ; rien n'est joué en headless.

Après : sommet des pieds **3,956** pour toutes les hauteurs de chute, pour Frost et Cinder
Warden, sur les deux champignons (prédiction 3,955 ; écart dû à la marge de collision).
Test : `tools/test_mushroom_bounce.gd`.

## 3. Sauvetage de Luna (`scripts/world/luna_rescue.gd`)

Nœud `LunaRescue` de `scenes/arena_3d.tscn`, placé **après** les combattants : il s'exécute
après leur tick physique. Aucune modification de `scripts/fighter*`.

Règle narrative (bible, §2.5) : Luna est **seulement** « une intervention unique de sauvetage,
paramétrable et désactivable, qui ne doit jamais se confondre avec un combattant ». Rien d'autre
n'est affirmé sur elle ; aucun texte d'interface ne la nomme.

### 3.1 Déroulé

1. **Déclenchement** : pieds sous `fall_threshold_y` = −2,2, combattant actif (`match_active`,
   pas KO), match en cours, sauvetages restants. Pourquoi −2,2 : même avec son saut aérien
   (+1,74 m), le combattant ne peut plus atteindre le chapeau d'un champignon (−0,21) ni le sol :
   Luna ne vole jamais un rattrapage possible. Seuil largement au-dessus du filet du Motor (−8).
2. **Portage** (`carry_ticks` = 72, 1,2 s, durée fixe) : **repositionnement** le long d'un chemin
   fixe, symétrique selon le côté : vers une colonne à `column_margin` = 1,8 m du bord de la
   plateforme principale (x = ±10,8), montée verticale jusqu'à `release_height` = 1,4 m au-dessus
   du sol (y = 1,9), puis glissé vers l'intérieur jusqu'au point de lâcher, `release_inset` = 1,2 m
   en deçà du bord (x = ±7,8, hors des plateformes latérales). Mouvement adouci (smoothstep).
   Vitesse nulle à chaque tick.
3. **Lâcher** : `motor.launch(Vector2.ZERO)` (efface un éventuel verrou de dash), chute libre
   de 1,4 m (≈ 20 ticks).
4. **Fin** : au contact du sol (ou après `max_descent_ticks` = 90), le combattant redevient actif.

### 3.2 Équité et anti-abus

- **Aucun aléa** : ni tirage ni bruit dans `luna_rescue.gd` ni `mushroom.gd` (vérifié par le
  test).
- **Symétrie** : même règle, même durée, trajectoire en miroir exact pour les deux combattants,
  sans dépendance à leurs statistiques (test : Frost à droite, Cinder Warden à gauche,
  mêmes ticks de début et de fin, écart de trajectoire < 1 mm).
- **Pas de dégâts** : la santé n'est jamais touchée.
- **Intouchable** pendant le portage et la descente : `match_active` passe à faux, donc
  `combat.receive_hit_info` renvoie IGNORED (COMBAT_CONTRACT §3) ; le combattant n'a pas de
  commande non plus. Un `combat.apply_stun(1, "Fall")` au déclenchement annule une attaque en
  cours (API figée du Combat, sans dégâts).
- **Un seul sauvetage par match et par combattant** (`rescues_per_fighter` = 1). Le compteur
  revient à zéro avec `arena.restart_match()`. Un KO annule un sauvetage en cours.

### 3.3 Paramètres (propriétés exportées du nœud `LunaRescue`)

| Propriété | Défaut | Rôle |
|---|---|---|
| `rescues_per_fighter` | 1 | 0 = désactivé (mode compétition) |
| `fall_threshold_y` | −2,2 | seuil de déclenchement (pieds) |
| `carry_ticks` | 72 | durée du portage |
| `max_descent_ticks` | 90 | sécurité de fin de descente |
| `column_margin`, `release_inset`, `release_height` | 1,8 / 1,2 / 1,4 m | chemin |
| `show_visual` | vrai | silhouette lumineuse |
| `appear_sfx`, `appear_pitch`, `appear_volume_db` | `parry`, 0,7, −10 dB | tintement d'apparition (SfxBank) |

### 3.4 Silhouette (jamais un combattant)

Anneau de halo lunaire bleu-lilas, lueur douce, voile vertical sans visage ni membres, petit
croissant de lune, fil de lumière vers le combattant porté, six phalènes or qui tournent et
battent des ailes. Textures générées en code (dégradés radiaux, masques du croissant et des
phalènes), aucun fichier importé. Rendu non éclairé, en mélange alpha, sur la couche du décor
(2), sans liseré, sans corps physique ni santé, jamais enfant d'un combattant (le liseré de #11
ne s'y applique donc pas). Elle apparaît au-dessus du combattant, légèrement derrière le plan de
jeu, puis s'efface en 0,3 s après le lâcher. Budget : 11 quads, 6 matériaux, par sauvetage en
cours.

Premier essai en mélange **additif** : sur le ciel clair d'Elyndor, il saturait en une tache
blanche (vu sur redroid). Le mélange alpha garde l'anneau, le croissant et l'or des phalènes
lisibles.

Captures (redroid `emulator-5556`, Google TV 1920 × 1080, rendu logiciel, **pas un téléphone**) :
- `evidence/world-arene-redroid.png` : arène avec cette branche ;
- `evidence/world-luna-redroid.png` et `world-luna-redroid-zoom.png` : Luna pendant un portage.
  Build **de capture uniquement**, non commité : Frost placé hors de l'île au départ et
  `carry_ticks` porté à 1 500, parce que le redroid est trop lent (≈ 12 s par capture) pour
  saisir un portage de 1,2 s en jeu réel.

### 3.5 Signaux ajoutés

Sur le nœud `LunaRescue` (pas sur les combattants) : `rescue_started(fighter)` et
`rescue_finished(fighter)`. Documentés dans `docs/architecture/COMBAT_CONTRACT.md` §8.

## 4. Visibilité

La caméra reste **fixe** : aucun suivi n'est nécessaire, donc `tools/test_touch_layout.gd`
n'est pas touché. `tools/test_world_visibility.gd` vérifie, en 20:9, 19,5:9, 18:9 et 16:9,
droitier et gaucher, que la boîte d'un combattant (1 × 2,4 m) reste dans l'écran : debout sur
chaque champignon et à chaque bord, au sommet d'un rebond, d'un rebond suivi d'un double saut,
d'un saut + double saut depuis le bord, au point de lâcher de Luna ; au déclenchement du
sauvetage, la tête (y écran 458 sur 720) reste au-dessus des commandes tactiles (500 à 516) et
le halo de Luna est à l'écran.

## 5. Risques et limites

- **Intouchable = sans commande.** Sans toucher aux scripts des combattants, la seule
  invulnérabilité disponible est `match_active = false`, qui retire aussi le contrôle. Le
  combattant redevient touchable et jouable **au même tick**, à l'atterrissage. Un adversaire
  peut l'attendre au point de lâcher (connu et fixe). **Traité par #48 (S4)** :
  `combat.set_intangible_ticks(n)` ; au retour, le combattant est jouable mais intouchable
  `release_intangible_ticks` = 30 ticks (fin anticipée s'il attaque). Voir `docs/design/MODES.md`.
- ~~Un projectile tiré juste avant la chute disparaît pendant le portage.~~ **#48 (S5)** :
  il **continue sa course** pendant le portage et la descente (`Projectile` interroge
  `LunaRescue.is_carrying`) ; il disparaît toujours à la fin de manche (`cancel_all`) ou au
  reset. Test : `tools/test_luna_rescue.gd` (cas 6). **Décision du propriétaire
  (2026-12-17) : le tir est conservé**, pour ne pas punir un tir légitime fait avant la chute.
- ~~La réapparition sous y = −8 reste illimitée et gratuite.~~ **#14 (S4)** : la chute suit la
  règle du mode (Survival : −15 PV ; Smash : une vie ; Entraînement : gratuite). Voir `MODES.md`.
- Le seuil (−2,2) et le chemin dépendent de la géométrie de l'île. **#48 (S5)** : ils sont
  lus dans la ressource d'arène (`ArenaTheme`, groupe « Luna rescue » :
  `luna_fall_threshold_y`, `luna_column_margin`, `luna_release_inset`,
  `luna_release_height`) ; Elyndor garde les valeurs du S3. Un autre royaume (#55) règle les
  siens dans son `.tres` et doit encore vérifier `tools/test_world_visibility.gd`.
- Rendu vu seulement sur redroid (SwiftShader, Google TV 1920 × 1080), pas sur téléphone.

## 6. Décisions ouvertes (propriétaire)

1. Nombre de sauvetages par défaut (1) et activation hors compétition ; le mode
   (`MatchRules.rescues_per_fighter`, #14) l'écrit désormais : Survival 1, autres modes 0.
2. ~~Invulnérabilité jouable après l'atterrissage~~ : implémentée par #48 (30 ticks, PROPOSITION).
3. Règle de chute après le dernier sauvetage : PROPOSITION #14, Survival −15 PV (`MODES.md`).
4. Apparence de Luna au-delà de ce prototype procédural.
