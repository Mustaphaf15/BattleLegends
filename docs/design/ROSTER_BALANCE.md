# Roster et équilibrage — Frost, Cinder Warden, Zephyr, Terra (issue #16)

> Toutes les valeurs sont des **PROPOSITIONS** réglables dans les données : `data/fighters/<id>.tres` (FighterStats), `data/attacks/<id>/*.tres` (AttackData), `data/specials/<id>/*.tres` (SpecialData), `scripts/modes/match_rules.gd` (poids en Smash).
> Fiches gameplay (style, silhouette, palette) : `docs/lore/BIBLE.md` §2.5 bis, elles aussi PROPOSITION. Aucun fait narratif nouveau.

## 1. Audit avant #16 (main 269231f)

| Sujet | Existant | Écart avec #16 |
|---|---|---|
| Personnages | Frost (joueur) et Cinder Warden (Bot), fixés dans `arena_3d.tscn` | Zephyr et Terra absents ; aucun choix de personnage |
| Modèle | `fighter_3d.gd` choisit `frost_visual.gd` ou `bot_visual.gd` selon `player_controlled` | Le modèle dépend du côté, pas du personnage |
| Kit | Données complètes (6 coups, 4 spéciaux), 5 types de spéciaux : PROJECTILE, DASH, RISE, BARRIER, WAVE | Suffisant : **aucun nouveau type de spécial** n'a été nécessaire |
| Armure | Seulement sur les spéciaux (`SpecialData.armor_hits`) | « Armure sur certains coups » de Terra = spéciaux (armure sur les normaux = code de combat, hors périmètre) |
| Équilibrage | BAL-07 : Cinder gagnait 3 fois sur 10 contre Frost (IA Normal) | Matrice 4×4 demandée |
| Sélection | Mode et niveau d'IA (`mode_select`), persistés dans `GameSettings` | Pas de personnage |

## 2. Ce qui est livré

- **Données** : `data/fighters/zephyr.tres`, `terra.tres`, 6 coups et 4 spéciaux chacun (tableaux §3).
- **Roster** (`scripts/modes/roster.gd`) : ids, données, modèle, couleur de HUD ; `Roster.apply(combattant, id)` donne données et modèle à un combattant (le nœud garde son nom).
- **Modèles procéduraux** `scripts/visual/zephyr_visual.gd` et `terra_visual.gd` : ils héritent de `frost_visual.gd`, donc du même squelette, des mêmes poses et de la **même synchronisation sur les ticks actifs** (#12/#45) ; seules géométrie et matériaux changent.
- **VFX** (`scripts/vfx/combat_vfx.gd`) : éléments `wind` (menthe pâle) et `earth` (ocre) pour les étincelles, la rafale au lancement d'un spécial (traits de vent / poussière et cailloux) et l'habillage des projectiles (anneau de rafale, pilier de roche, bourrelet de l'onde), sans appel de dessin supplémentaire (le maillage simple est caché). Armure : étincelle à la couleur du défenseur.
- **Sélection** (`scenes/ui/mode_select.gd`) : deux lignes « TOI » et « ADVERSAIRE », 4 boutons chacune (≥ 48 dp, `TouchUiBridge`), miroir autorisé ; Frost contre Cinder Warden par défaut ; choix enregistré dans `GameSettings` (`user://settings.cfg`, section `match`, clés `player` et `opponent`) et transmis par `ModeCatalog.request(mode, niveau, joueur, adversaire)`.
- **Arène** : applique le choix (`_setup_fighters`), HUD à la couleur du royaume, « ZEPHYR VS TERRA », REJOUER garde les personnages.
- **Couleurs de HUD** (PROPOSITION) : Frost `#a2f2ff`, Cinder `#ff9e46`, Zephyr or pâle `#f2d88f` (accent d'Aeralis), Terra mousse éclaircie `#8fae5a` (mousse de Thaloria `#6f8a4a`, éclaircie pour la lisibilité). Ni cyan ni orange pour les nouveaux.
- **Smash** (`MatchRules`) : poids Zephyr 88, Cinder 100, Frost 110, Terra 118 ; croissance d'éjection indépendante des dégâts du coup (`knockback_damage_exponent` = 0, §5).

## 3. Kits

### 3.1 Déplacement et défense

| | Frost | Cinder | Zephyr | Terra |
|---|---|---|---|---|
| Vitesse (m/s) | 7,0 | 4,4 | 7,4 | 5,4 |
| Saut / double saut (m/s) | 11 / 9,5 | 11 / 9,5 | 11 / **11** | 10,5 / **8,0** |
| Gravité (m/s²) | 26 | 26 | **24** (flottant) | **28** |
| Hauteur saut + double saut | 4,07 m | 4,07 m | **5,04 m** | **3,11 m** (plateforme haute : 2,75 m) |
| PV (Survival) | 100 | 100 | 95 | 105 |
| Jauge de garde | 100 | **120** | 85 | 140 |
| Poids (Smash) | 110 (avant : 95) | 100 (avant : 115) | 88 | 118 |

### 3.2 Coups normaux (ticks à 60 Hz)

| Coup | Zephyr : startup/active/recovery, dégâts, hitstun, portée | Terra : startup/active/recovery, dégâts, hitstun |
|---|---|---|
| X1 | 6/3/12, 5, 16 ; hitbox (1,05 ; 1,2) 1,3 × 0,5 | 6/3/15, 7, 18 |
| X2 | 7/3/14, 5, 18 ; 1,4 × 0,6 | 9/4/18, 9, 21 |
| X3 | 10/4/22, 7, 26 ; 1,6 × 0,8, recul 4,5 | 15/5/28, 13, 30 ; hitstop 7, recul 4,5 |
| Haut | 7/6/16, 6, 20 ; anti-aérien large | 12/6/22, 10, 22 |
| Bas | 8/4/18, 5, 22 ; portée 2,0 m | 13/5/24, 9, 24 |
| Aérien | 5/8/10 (+4), 5, 16 ; 1,5 × 1,1 | 9/6/14 (+9), 9, 18 |
| Chaîne X1-X2-X3 | **17** (Frost 20, Cinder 27) | **29** (≤ 30, BAL-04) |

Zephyr : portée nettement plus longue (X1 atteint 1,70 m contre 1,30 m pour Frost), dégâts faibles. Terra : lente et lourde, X1 rapide pour ne pas perdre tous les échanges (voir §5).

### 3.3 Spéciaux Y (noms provisoires)

| | Zephyr (vent) | Terra (terre) |
|---|---|---|
| Neutre | *Rafale* : projectile 11 m/s, 4 dégâts, repousse (4 m/s), CD 120 | *Pilier* : colonne immobile jaillissant à 1,8 m, 9 dégâts, projette vers le haut (7 m/s), CD 150 |
| Côté | *Sillage* : dash 16 m/s × 14 ticks, 5 dégâts, CD 150 | *Onde tellurique* : onde au ras du sol (hauteur 0,6 m, à sauter), 9 m/s, 8 dégâts, CD 180 |
| Haut | *Courant ascendant* : élan (2 ; 14,5), une fois par vol, récupération très haute | *Saut écrasant* : élan (3 ; 13), 11 dégâts, **armure 1 coup**, une fois par vol |
| Bas | *Bourrasque* : onde ±2 m, 3 dégâts, **poussée 7 m/s**, CD 240 | *Bouclier de pierre* : mur 120 ticks qui arrête les projectiles, **armure 2 coups** pendant sa mise en place, CD 300 |

Tous les spéciaux passent par les types existants (`SpecialData.Kind`) : aucun code de spécial ajouté, `fighter_specials.gd` est inchangé.

## 4. Matrice d'équilibrage

Outil : `tools/sim_ai_matches.gd`, mode `roster` (hors suite). IA **Normal contre Normal**, 30 combats par paire, côtés alternés (15 + 15), graine 1, arène `arena_3d.tscn`. Pourcentage de victoires de la **ligne** contre la **colonne** ; un nul compte ½. Objectif PROPOSITION : chaque paire entre **35 et 65 %**.

```
timeout 3000 $GODOT_BIN --headless --fixed-fps 60 --path . -s tools/sim_ai_matches.gd -- --mode=roster --matches=30 --rules=survival --seed=1
timeout 7000 $GODOT_BIN --headless --fixed-fps 60 --path . -s tools/sim_ai_matches.gd -- --mode=roster --matches=30 --rules=smash --seed=1
```

### 4.1 Survival (300 combats, 0 nul, 12,8 s en moyenne)

| | frost | cinder_warden | zephyr | terra | Moyenne |
|---|---|---|---|---|---|
| frost | 70 % (miroir, côté gauche) | 50 % | 40 % | 37 % | 42 % |
| cinder_warden | 50 % | 37 % (miroir, côté gauche) | 53 % | 60 % | 54 % |
| zephyr | 60 % | 47 % | 73 % (miroir, côté gauche) | 50 % | 52 % |
| terra | 63 % | 40 % | 50 % | 50 % (miroir, côté gauche) | 51 % |

Toutes les paires sont entre **37 et 63 %**. BAL-07 (Frost contre Cinder) : 50 % (3 victoires sur 10 avant #16).

### 4.2 Smash (300 combats, 0 nul, 89,1 s en moyenne)

| | frost | cinder_warden | zephyr | terra | Moyenne |
|---|---|---|---|---|---|
| frost | 50 % (miroir, côté gauche) | 50 % | 47 % | 43 % | 47 % |
| cinder_warden | 50 % | 37 % (miroir, côté gauche) | 47 % | 50 % | 49 % |
| zephyr | 53 % | 53 % | 50 % (miroir, côté gauche) | 50 % | 52 % |
| terra | 57 % | 50 % | 50 % | 60 % (miroir, côté gauche) | 52 % |

Toutes les paires sont entre **43 et 57 %**. BAL-09 (X3 de Frost au centre sur Cinder passif) : 120 % (cible 110 à 160 %, 140 % avant #16).

### 4.3 Lecture et limites

- **Miroirs** : la case diagonale donne le score du côté **gauche** (nœud « Frost »), pas un équilibrage. Elle révèle un **biais de côté** de 60 à 70 % : le combattant de gauche est traité avant l'autre dans l'arbre de scène, donc il gagne les échanges simultanés au même tick. Les paires non miroirs alternent les côtés pour l'annuler. Ce biais existe aussi en jeu (joueur toujours à gauche) : **décision ouverte**.
- 30 combats par paire : l'intervalle de confiance à 95 % est d'environ ±18 points. Les écarts de moins de 15 points ne sont pas significatifs, et une même configuration peut sortir de la cible d'une mesure à l'autre (historique §5.2). Une matrice à 60 combats par paire (près de 2 h sur l'hôte) a servi à confirmer le déséquilibre du Smash avant correction.
- L'IA a la même portée de déclenchement pour tous (`AiProfile.attack_range` 1,5 m) : elle n'exploite pas toute la portée de Zephyr ni l'armure de Terra. Un humain sur téléphone pourrait obtenir d'autres écarts. **Aucune de ces mesures n'est une validation sur téléphone.**
- Les combats Survival durent 13 s en moyenne (BAL-01 vise 45 à 75 s) : constat inchangé depuis #15.

## 5. Retouches (légères, documentées)

### 5.1 Valeurs changées

| Valeur | Avant | Après | Raison |
|---|---|---|---|
| Cinder : startup des 6 coups normaux | Frost × 1,3 (8, 10, 13, 11, 12, 8) | **Frost + 1** (7, 8, 11, 9, 10, 7) | Levier décisif de BAL-07 : contre une IA qui réagit en 12 ticks, le coup le plus rapide gagne l'échange et annule l'autre. Dégâts (× 1,35), recovery (× 1,2) et hitstun (+2) inchangés. `tools/test_attacks.gd` suit cette règle : c'est la seule modification d'un test existant. |
| Cinder : jauge de garde | 100 | 120 | Lourd et résistant |
| Cinder : recharges Braise lancée / Charge du marteau | 150 / 240 | 120 / 200 | |
| Cinder : Frappe sismique | recharge 300, sans armure | recharge 180, **armure 1 coup** | Réponse au contact |
| Frost : recharges Éclat de givre / Glissade de glace | 120 / 180 | 150 / 210 | Frost dominait (70 % de moyenne au départ) |
| Smash : exposant des dégâts dans la croissance d'éjection | 1 (formule de #14) | **0** | Avec 1, un coup qui fait 1,35 fois plus de dégâts fait monter le % plus vite **et** éjecte plus fort : l'avantage des gros frappeurs était au carré (Cinder gagnait 97 % de ses Smash contre Frost). Avec 0, le % compte déjà les dégâts ; la base du coup (`AttackData.knockback`) garde un X1 moins éjectant qu'un X3. Le test de la formule (X3 à 100 %, poids 100 = 13 m/s) reste vrai. |
| Smash : poids Frost / Cinder | 95 / 115 (spec §10.2) | 110 / 100 | Équilibre mesuré après le changement d'exposant |

Inchangés : vitesse de Cinder (4,4 ; essais à 5,0 et 5,6 sans effet net, et valeur figée par `test_fighter_stats.gd`), et toutes les valeurs de Frost testées par la spec §6.

### 5.2 Historique des mesures (IA Normal, graine 1)

| Passe | Changement | Résultat |
|---|---|---|
| 1 (Survival, 10 par paire) | Kits initiaux | Frost 70 % de moyenne, Cinder 33 % |
| 2 à 5 (Survival, 16 par paire) | Vitesse et recharges de Cinder, puis startup + 1 ; X1 de Terra plus rapide, Zephyr 95 PV | Survival dans la cible à 30 par paire (37 à 63 %) |
| 6 (Smash, 30 par paire) | Formule de #14, poids 80 / 95 / 115 / 125 | **Déséquilibre** : Cinder 84 %, Zephyr 17 % de moyenne |
| 7 à 9 (Smash, 10, 30 puis 60 par paire) | Exposant 0, poids resserrés | Zephyr trop fort (68 % à 60 par paire), Frost et Terra faibles |
| 10 à 12 (les deux modes, 30 par paire) | X3 de Zephyr recul 5,5 → 4,5 ; poids Frost 110, Terra 125 puis 120 puis 110 ; élan du Saut écrasant 11,5 → 13 | Une ou deux paires à 67 à 77 % selon la passe |
| **13, finale** | Terra 105 PV (Survival seulement), poids 118 (Smash seulement) | Survival 37 à 63 %, Smash 43 à 57 % |

## 6. Tests

`tools/test_roster.gd` : kits complets et valides (4 × 6 coups, 4 × 4 spéciaux), archétypes (Zephyr léger, rapide, longue portée, chaîne faible ; Terra lente, lourde, armure), couleurs de HUD distinctes ; les 16 spéciaux fonctionnent dans l'arène (projectile qui touche, dash qui avance et touche, élan vertical une fois par vol, onde qui touche derrière et repousse, mur, armure) ; poses de Zephyr et Terra sur exactement les ticks actifs ; VFX d'élément ; sélection (8 boutons ≥ 48 dp avec TouchUiBridge, à l'écran), persistance et relecture, passage à l'arène (données, modèle, HUD, REJOUER) ; les 16 paires s'affrontent 240 ticks en IA Normal sans erreur.

## 7. Décisions ouvertes

1. Noms des spéciaux de Zephyr et Terra (provisoires) et couleurs de HUD.
2. Biais de côté (§4.3) : faut-il un ordre de traitement neutre (par exemple alterné) ?
3. Armure sur des coups normaux de Terra : demande une évolution du code de combat (contrat S2), non faite ici.
4. Portée d'attaque de l'IA par personnage (`AiProfile.attack_range` commun) : à traiter avec l'IA (#15).
5. Validation des ressentis sur téléphone (vitesse de Terra, flottement de Zephyr, lisibilité des silhouettes).
