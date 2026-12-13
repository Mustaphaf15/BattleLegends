# Direction artistique des arènes — prototype « Forêt d'Elyndor suspendue »

> Issues : #11 (direction artistique), #13 (forêt enchantée). Statut : **ADOPTÉE le 2026-12-13**
> (décision de l'orchestrateur, avec l'autonomie confiée par le propriétaire) : île suspendue,
> zoom actuel (`size` 15) et liseré activé par défaut. Un mode « effets réduits » (§10) existe
> pour les téléphones modestes. La palette des autres royaumes reste une PROPOSITION.

## 1. Constat de départ (arène livrée avant ce prototype)

Retour du propriétaire, sur un téléphone 2340×1080 :

- arène plate et sombre : forêt low-poly bleu-vert foncé, fond (une boîte unie) peu profond ;
- personnages qui se fondent dans le décor : valeurs sombres partout, aucun contraste de valeur
  entre combattants et arrière-plan ;
- la caméra place la plateforme principale tout en bas de l'écran, sous les commandes tactiles
  (surface de marche à environ 73 % de la hauteur, haut du joystick à 75 %).

Captures avant/après : `evidence/arena-avant-*.png` et `evidence/arena-proto-*.png` (dossier
`/home/ubuntu/scripts/wt/evidence/` de l'orchestrateur). Elles viennent d'un redroid à rendu
logiciel (SwiftShader, 1920×1080), **pas d'un téléphone**.

## 2. Principes retenus

Les références d'ambiance fournies sont des captures d'autres jeux. On n'en reprend **aucun**
décor, personnage, logo ni motif : seulement des principes généraux, très répandus dans le genre.

1. **Arène suspendue dans le vide.** Une île, avec du vide visible dessous et sur les côtés.
2. **Une grande plateforme principale et des plateformes plus petites à plusieurs hauteurs.**
   C'est déjà la disposition de jeu ; elle ne change pas.
3. **Fond peint en couches**, du plus lointain au plus proche, avec de la perspective
   atmosphérique : plus c'est loin, plus c'est pâle et proche de la couleur de l'horizon.
4. **Couleurs vives, thème marqué** : un royaume = une teinte dominante et un seul accent lumineux.
5. **Personnages très lisibles** : la lisibilité se joue d'abord sur la **valeur** (clair/sombre),
   ensuite sur la teinte.

## 3. Couches (de la plus lointaine à la plus proche)

Toutes les couches peintes sont alignées sur la caméra (nœud `SkyIsland/PaintedLayers`, qui suit
la `Camera3D`) : la profondeur ne sert qu'à l'ordre d'affichage. Elles sont générées en code
(`scripts/arena/sky_island.gd`), sans texture ni asset importé.

| # | Couche | Nœud | Contenu | Profondeur (devant la caméra) |
|---|---|---|---|---|
| 1 | Ciel | `Sky` | Dégradé aube émeraude-cyan, ligne d'horizon claire, lueur d'aube en haut à droite, vide bleu nuit en bas | 110 |
| 2a | Silhouettes lointaines | `FarSilhouettes` | Îles flottantes et arbres géants, très pâles (proches de l'horizon) | 70 |
| 3a | Brume d'horizon | `HorizonMist` | Bande de brume ondulante, animée lentement | 62 |
| 2b | Silhouettes moyennes | `MidSilhouettes` | Deux grandes îles et un arbre géant, **sur les côtés seulement** | 55 |
| 3b | Nuages du vide | `VoidMist` | Brume sous l'île, au fond du vide | 48 |
| — | Voile de lisibilité | `ReadabilityVeil` | Halo pâle et désaturé derrière la zone de combat | 40 |
| 4 | Rayons | `LightRay` ×4 | Rayons additifs depuis la lueur d'aube | ≈34 |
| 4 | Canopée sombre | `CanopyFrame` | Feuillage sombre suspendu au bord haut : encadre la scène et donne un fond sombre au titre et aux barres de vie | 33 |
| île | Île suspendue | `IslandUnderside`, `HangingRoots`, `EtherCrystals`, `GlowMoss`, `LightFall` ×3, `VoidMotes` | Dessous rocheux facetté qui s'affine, racines, grappes de cristaux d'Éther, mousse lumineuse sur la falaise, chutes de lumière dans le vide, poussière d'Éther qui monte | ≈20 (plan de jeu) |
| proche | Cadre bas | `NearFraming` | Deux rochers flottants sombres dans les coins bas (sous les pouces : décor seulement) | 10 |

Parallaxe : non activée (la caméra est fixe). Le nœud `PaintedLayers` suit déjà la caméra ;
une parallaxe se ferait en décalant chaque couche d'une fraction du déplacement de la caméra.

### Île et plateformes

- **Plateformes de jeu** : même `BoxMesh`, même collision. Seul le matériau change
  (`materials/arenas/island_platform.gdshader`, posé en `material_override`) : dessus vert
  clair et net, lisière de mousse claire en haut des flancs, flancs sombres, dessous très sombre.
  La silhouette de chaque plateforme se lit donc en deux valeurs : un trait clair sur une masse sombre.
- **Dessous de l'île principale** : trois lobes rocheux facettés (bande de mousse sous le bord,
  roche ardoise, pointe presque noire) ; pointe principale vers y = −3,1.
- **Petites plateformes** : un coin rocheux sombre sous chacune, placé **derrière** le plan des
  combattants (z < −0,4) pour ne jamais passer devant un personnage qui marche dessous.
- **Champignons rebondissants** : un petit perchoir rocheux sous chacun (ils flottaient au bord du vide).
- **Habillage du dessus** (`scripts/forest_arena.gd`) : mêmes groupes et mêmes budgets
  (88 instances, 6 matériaux). Les arbres, rochers et cristaux sont regroupés aux deux bouts de
  l'île : **le centre reste dégagé derrière les combattants**.

## 4. Palette (PROPOSITION « Aube d'Elyndor »)

Source unique : `materials/arenas/elyndor_suspendue.tres` (ressource `ArenaTheme`,
`scripts/arena/arena_theme.gd`). Valeurs principales :

| Rôle | Couleur |
|---|---|
| Ciel haut → milieu → horizon | `#0f5f78` → `#2fb3b4` → `#c9f5dc` |
| Vide (bas de l'écran) | `#0b2440` |
| Lueur d'aube | `#fff0b8` |
| Silhouettes lointaines | `#8fd3c6` → `#6eb7b9` |
| Silhouettes moyennes | `#3e8f88` → `#2a6476` |
| Canopée sombre (haut) | `#0a2430` → `#1a4a52` |
| Dessus des plateformes / lisière | `#6dbb4f` / `#bdf08a` |
| Flancs / dessous des plateformes | `#2c3656` / `#161b34` |
| Roche du dessous (mousse → roche → pointe) | `#2f6a5a` → `#4a5c82` → `#151834` |
| Accent Éther d'Elyndor (cristaux, chutes de lumière) | `#5ff2dc` |
| Mousse lumineuse | `#b8ff8a` |
| Accent rare (canon : chapeau des champignons) | `#d65cc8` |
| Lucioles | `#ffe58a` |
| Liseré des combattants | `#08111f` |

Règle de la bible mise à jour le 2026-12-13 (`docs/lore/BIBLE.md` §2.4) : « chaque royaume a sa
palette propre ; le décor reste moins saturé que les combattants ; une bande sombre en haut garde
l'interface lisible ». Elle remplace l'ancien « fond sombre `#091221` pour chaque royaume ».
La lisibilité repose sur les règles du §5.

## 5. Règles de lisibilité

1. **Zone de combat calme.** Derrière les combattants, le fond est clair, pâle et peu saturé
   (horizon, voile de lisibilité, brume). Les éléments saturés ou très contrastés (cristaux,
   arbres, grandes silhouettes, canopée) restent **sur les bords** ou **sous** la surface de marche.
2. **Contraste de valeur.** Les combattants (armures moyennes à sombres, cuivre saturé) se
   découpent sur un fond clair. Rien de plus clair que le ciel derrière eux, à part les rayons
   additifs, discrets.
3. **Liseré sombre** autour des combattants (`materials/arenas/fighter_outline.gdshader`) :
   l'arène pose un `material_overlay` sur chaque pièce des modèles ; les faces arrière d'une copie
   légèrement gonflée dépassent du contour. Les modèles Frost et Cinder Warden ne sont pas modifiés.
   Option `SkyIsland.fighter_outline` (PROPOSITION, activée).
4. **Lumière de contour** : une `DirectionalLight3D` venant de derrière et du haut, **sans ombre**
   (une seule passe en GL Compatibility), qui n'éclaire que la couche de rendu 1. Tout le décor est
   sur la couche 2 : seuls les combattants (et les champignons, éléments de jeu) la reçoivent.
   Option `SkyIsland.rim_light` (PROPOSITION, activée).
5. **Rien devant le plan de jeu**, sauf les deux rochers des coins bas (zone des pouces, hors jeu)
   et la mousse lumineuse de la falaise, qui reste sous la surface de marche.
6. **Le HUD reste lisible** : la canopée sombre passe derrière le titre et les barres de vie.

## 6. Cadrage caméra

Caméra orthographique inchangée dans son principe (angle −8,5°), réglée dans
`scenes/arena_3d.tscn` :

| | Avant | Prototype |
|---|---|---|
| Position | (0 ; 6,5 ; 20) | (0 ; 5,25 ; 20) |
| `size` (hauteur visible) | 13 | 15 (personnages ≈ 13 % plus petits) |
| `far` | 60 | 130 (couches peintes) |

Mesures (`tools/test_arena_visuals.gd`, unités d'interface sur 720 de haut, mode droitier et
gaucher, taille de commandes par défaut) :

| Format | Bas de la surface de marche | Haut des commandes tactiles | Vide sous la plateforme | Sommet d'un double saut depuis la plateforme haute (tête) |
|---|---|---|---|---|
| 20:9 (2400×1080) | 458 | 512 | 30 % de l'écran | 6 (dans l'écran) |
| 19,5:9 (2340×1080) | 458 | 512 | 30 % | 6 |
| 18:9 (1440×720) | 458 | 500 | 30 % | 6 |
| 16:9 (1920×1080) | 458 | 516 | 30 % | 6 |

Avant, la surface de marche descendait à ≈ 530, sous le haut des commandes.

**Centrage : compromis.** Le centre de l'île (du dessus de la plateforme haute à la pointe du
dessous) est à 64 % de la hauteur. Un centrage exact à 50 % tout en gardant un double saut complet
visible au-dessus de la plateforme haute demanderait `size` ≈ 20, soit des personnages 35 % plus
petits : inacceptable sur téléphone. Le haut de l'écran est en outre occupé par le HUD (≈ 20 %) :
le centre de la zone libre sous le HUD est vers 60 %. **À décider par le propriétaire** :
`size` 15 (choix actuel), 14 (personnages plus grands, tête coupée au sommet d'un double saut
depuis la plateforme haute) ou 16 (île mieux centrée, personnages plus petits).

## 7. Décliner un autre royaume

1. Dupliquer `materials/arenas/elyndor_suspendue.tres` (ex. `nivareth_suspendue.tres`) et changer
   les couleurs : une teinte dominante pour le ciel, un **seul** accent lumineux, des silhouettes
   qui tendent vers la couleur de l'horizon avec la distance.
2. Garder les règles du §5 : fond calme et pâle derrière la zone de combat, saturation sur les
   bords, liseré et lumière de contour.
3. Pour changer les formes (stalactites de glace, colonnes de forge, rochers ocre), modifier ou
   dériver les fonctions de forme de `scripts/arena/sky_island.gd` (`_add_lobe`,
   `_ShapeBatch.island`, `giant_tree`, `blob`). Le nombre de couches et les budgets restent les mêmes.
4. Pistes (PROPOSITION, à partir des palettes de la bible §2.4) :
   - **Nivareth** : aube polaire bleu pâle, îles de glace, aurores en rayons ;
   - **Vulkhar** : crépuscule de braise, colonnes de basalte, chutes de lumière remplacées par des
     coulées incandescentes ;
   - **Aeralis** : ciel immense doré, ponts et carillons en silhouettes ;
   - **Thaloria** : poussière ocre, monolithes gravés.

## 8. Coûts mesurés

Outil : `tools/measure_arena_render.gd` (hors suite). Compte en headless, après une seconde de jeu :
nœuds, maillages visibles, matériaux distincts, triangles, et une **estimation** des appels de dessin
(une surface visible = un appel, plus un par `material_overlay`, sans la passe d'ombre). Ce n'est
pas une mesure GPU.

| Mesure (headless, scène complète avec combattants et HUD) | Avant (`main` c466bd1) | Prototype | Prototype sans liseré |
|---|---|---|---|
| Nœuds de la scène | 153 | 175 | 175 |
| MeshInstance3D visibles | 61 | 76 | 76 |
| MultiMeshInstance3D (instances) | 5 (88) | 8 (136) | 8 (136) |
| Systèmes de particules (CPU) | 1 (18) | 2 (18 + 14) | 2 |
| Triangles | 5 553 | 7 201 | 7 201 |
| Matériaux distincts | 19 | 28 | 27 |
| Appels de dessin estimés (sans ombres) | 67 | 138 | 86 |
| dont transparents (brumes, voile, rayons, chutes) | 0 | 10 | 10 |
| Lumières | 2 (dont 1 avec ombre) | 3 (dont 1 avec ombre) | 3 |

Décor ajouté seul (`SkyIsland`, compté par `tools/test_arena_visuals.gd`) : 16 maillages,
48 instances MultiMesh, 11 matériaux, ≈ 2 100 triangles. L'habillage `Forest` garde ses budgets
(88 instances, 6 matériaux, < 7 000 triangles ; `tools/test_forest.gd`).

CPU (`tools/bench_physics.gd --seconds=30`, hôte arm64 2 cœurs **surchargé**, loadavg 11 à 15) :
tick physique p50 = 295 µs avant, 278 µs après ; temps CPU du processus 333 µs/tick avant,
328 µs/tick après. Le décor n'ajoute aucun travail physique ni script par image (hors copie de la
transformée caméra et deux systèmes de particules) : écart dans le bruit de mesure.
Le GPU n'est pas mesuré : le rendu headless est factice et le redroid utilise SwiftShader.

Points d'attention mobile :

- **Remplissage (fill rate)** : les couches transparentes (brumes, voile, rayons, chutes de lumière)
  couvrent une grande partie de l'écran. C'est le premier coût GPU à surveiller sur téléphone.
- **Liseré** : environ un appel de dessin de plus par pièce de personnage. Il peut être coupé
  (`fighter_outline = false`) si le téléphone peine.
- Aucune lumière supplémentaire avec ombre ; la lumière de contour est sans ombre.
- Aucun effet propre à Forward+ (pas de SDFGI, pas de brouillard volumétrique, pas de glow).

## 9. Décisions et points ouverts

Adopté le 2026-12-13 : la direction « Elyndor suspendue », le cadrage (`size` 15), le liseré et la
lumière de contour activés par défaut, la nouvelle règle de la bible §2.4, le mode « effets réduits ».

Reste PROPOSITION :
- la palette « Aube d'Elyndor » dans le détail ;
- la généralisation aux autres royaumes (rien n'est fait) ;
- le rendu sur un vrai téléphone : les captures viennent toutes d'un redroid à rendu logiciel.

## 10. Mode « effets réduits » (réglage joueur)

Menu pause → *Affichage et confort* → **Effets réduits** (désactivé par défaut). Enregistré dans
`user://settings.cfg` (`GameSettings`, `scripts/settings/game_settings.gd`) et appliqué à chaud
(`SkyIsland.apply_reduced_effects(bool)`, appelé par `scripts/arena_3d.gd`, `_apply_settings()`).

| Élément | Complet | Effets réduits |
|---|---|---|
| Liseré des combattants (`material_overlay`) | oui | retiré (seul notre matériau est retiré ; un autre overlay est laissé) |
| Lumière de contour (`RimLight`) | visible | masquée |
| Rayons (`LightRay` ×4), chutes de lumière latérales (×2), nuages du vide (`VoidMist`) | visibles | masqués |
| Ciel, brume d'horizon, voile de lisibilité, canopée, chute de lumière centrale | visibles | **conservés** (identité de l'arène, lisibilité) |
| Particules du décor (poussière d'Éther, lucioles de la forêt) | 14 + 18 | ≈ 35 % : 5 + 6 |
| VFX et shake caméra (#12) | complets | allégés par le composant de #12 (`set_reduced_effects`) |

Mesures (`tools/measure_arena_render.gd`, option `-- --reduced-effects` ; estimation headless,
pas une mesure GPU) :

| Mesure | Complet | Effets réduits |
|---|---|---|
| Appels de dessin estimés (sans ombres) | 138 | 79 |
| dont transparents | 10 | 3 |
| MeshInstance3D visibles | 76 | 69 |
| Particules (instances) | 32 | 11 |
| Triangles | 7 201 | 6 683 |
| Lumières visibles | 3 | 2 |

Option voisine : **Secousses de l'écran** (`screen_shake`, activé par défaut) coupe le shake
caméra (et les vibrations éventuelles) de #12, pour le confort.
