# Modes de jeu — Battle Legends (issues #14 et #48)

> Spécification d'origine : [COMBAT_SPEC.md](COMBAT_SPEC.md) §10. Contrat : [COMBAT_CONTRACT.md](../architecture/COMBAT_CONTRACT.md) §8 et §9.
> Toutes les valeurs sont des **PROPOSITIONS**, réglables dans `data/modes/*.tres` (ressource `MatchRules`, `scripts/modes/match_rules.gd`).

## 1. Audit de l'existant (main `bf06b76`)

| Sujet | Avant #14 | Écart avec la spec §10 |
|---|---|---|
| Mode | Un seul : PV, KO à 0 PV (`arena_3d.gd`) | Pas de Smash, pas de préréglage |
| Chute | Sous y = −8, réapparition **gratuite et illimitée** (Motor) ; Luna rattrape une fois (#13) | §10.1 : −15 PV ; §10.2 : éjection = vie perdue |
| Invulnérabilité | Seulement `match_active = false` (sans commande) | §4 : état Respawn-Invulnérable, jouable |
| Knockback | Fixe par coup (`AttackData.knockback`) | §10.2 : croissant avec le pourcentage |
| HUD | « NOM  78 % » des PV | Smash : pourcentage de dégâts et vies |
| Sélection | Aucune ; IA « Normal » dans la scène | Menu de modes et niveau d'IA |

Non traité ici (décisions ouvertes, §7) : minuterie (99 s / 180 s), manches au meilleur des 3, DI en Smash.

## 2. Architecture

```
ModeSelect (scène principale)  scenes/ui/mode_select.tscn
   │  ModeCatalog.request(mode, niveau) + GameSettings (user://settings.cfg, section « match »)
   ▼
Arena3D                        scripts/arena_3d.gd     _setup_match() : MatchRules + niveau d'IA
└── MatchController            scripts/modes/match_controller.gd   (créé par l'arène, dernier enfant)
      ├── combat.match_rules   → pourcentage et éjection en Smash (fighter_combat.gd)
      ├── motor.fall_handler   → règle de chute sous y = −8 (fighter_motor.gd)
      ├── LunaRescue           → rescues_per_fighter, release_intangible_ticks
      └── zones d'éjection, vies, réapparition, KO à la dernière vie
```

- Sans demande de l'écran de sélection, l'arène garde ses réglages de scène : `match_rules` vide = **Survival**, IA **Normal**. Les tests et un lancement direct de l'arène se comportent donc comme avant, à la règle de chute près (§4).
- « REJOUER » relance le même mode (mêmes règles, vies pleines). Menu pause > **MODES** ramène à l'écran de sélection (seule sortie du mode Entraînement, qui ne finit jamais).

## 3. Préréglages (`data/modes/`)

| Fichier | Type | Chute (après Luna) | Luna | Particularités |
|---|---|---|---|---|
| `survival.tres` | PV | −15 PV, réapparition au départ, 90 ticks intangible | 1 sauvetage | Mode par défaut |
| `smash.tres` | Smash | une vie en moins | 0 | 3 vies, % de dégâts, éjection |
| `competitive.tres` | PV | −15 PV, réapparition, 90 ticks | **0** | `competitive = true` : aucune aide, aucun aléa |
| `training.tres` | PV | gratuite | 0 | Mannequin `data/ai/training_idle.tres` (AI_TRAINING.md), PV infinis ; le niveau d'IA ne s'applique pas |

**PROPOSITION — compétitif** : il reprend le Survival (PV), le mode de base du jeu, sans Luna. La spec §10.2 range les « presets compétitifs » sous Smash : pour un Smash compétitif, il suffit de dupliquer `smash.tres` et d'y mettre `competitive = true` (Luna y est déjà désactivée). Les champignons restent actifs : ils ne tirent aucun aléa.

**Aucun aléa** : aucune des règles de mode ni Luna ne tire de nombre aléatoire (vérifié par `tools/test_modes_competitive.gd`). Le seul aléa du gameplay est l'IA, semée par une graine fixe (`AiProfile.rng_seed`) : deux simulations identiques donnent une trace identique, tick par tick.

## 4. Règles de chute (#14, #48)

Ordre des filets, du plus haut au plus bas :
1. **Luna** sous y = −2,2 (seuil de l'arène, `ArenaTheme.luna_fall_threshold_y`, #48), si le combattant a encore un sauvetage (`rescues_per_fighter`). Ses projectiles déjà tirés continuent leur course pendant le sauvetage (#48).
2. **Smash** : zone d'éjection basse y < −6 (voir §5).
3. **Motor** sous y = −8 : `motor.fall_handler` (MatchController) applique `MatchRules.fall_rule` :

| `fall_rule` | Effet |
|---|---|
| `FREE_RESPAWN` | Réapparition au départ, sans pénalité (comportement d'avant #14 ; Entraînement) |
| `PENALTY` | **PROPOSITION Survival** : réapparition au point de départ, **−15 PV** (`fall_damage`, COMBAT_SPEC §10.1), puis **90 ticks d'intangibilité** jouable. Symétrique : même règle pour les deux combattants. Une chute à ≤ 15 PV met KO. |
| `LOSE_STOCK` | Éjection : une vie en moins (Smash) |

Sans `fall_handler` (combattant hors arène, tests unitaires du Motor), la réapparition gratuite d'avant #14 est conservée.

Pourquoi −15 PV : c'est la valeur de la spec (décision ouverte n° 4). Une chute coûte un peu moins qu'un combo X-X-X complet (20 PV) : tomber reste une erreur, pas une fin de manche. Après la pénalité, l'intangibilité évite qu'un adversaire attende au point de départ.

## 5. Smash (éjection)

### 5.1 Pourcentage

Tout dégât (coup, armure, dégâts de garde) fait monter `combat.damage_percent` (0 à 999) au lieu de baisser les PV. Le KO n'arrive que par éjection.

### 5.2 Knockback croissant — PROPOSITION

Spec §10.2 : `v = base + croissance × (pct / 100) × (100 / poids)`, chiffrée seulement pour le X3 de Frost (base 4, croissance 9). Généralisation retenue, simple et sans nouvelle donnée par coup :

```
v = base + knockback_growth × (dégâts / knockback_reference_damage) × (pct / 100) × (100 / poids)
```

- `base` = norme de `AttackData.knockback` du coup (X3 Frost : 4 m/s, comme la spec) ;
- `knockback_growth` = 9 m/s, `knockback_reference_damage` = 9 (X3) : un coup plus faible éjecte proportionnellement moins ;
- `pct` = pourcentage de la cible **après** le coup ; `poids` : Frost 95, Cinder Warden 115 (spec), 100 par défaut (`MatchRules.weights`).
- **Mise à jour #16 (PROPOSITION, `ROSTER_BALANCE.md` §4.2)** : le facteur `dégâts / knockback_reference_damage` est élevé à la puissance `knockback_damage_exponent`, **0 par défaut** : la croissance ne dépend plus que du pourcentage (qui compte déjà les dégâts) ; avec l'exposant 1 (formule d'origine), les gros frappeurs gagnaient presque tous leurs combats Smash. Poids : Zephyr 88, Cinder Warden 100, Frost 110, Terra 118 (BAL-09 mesuré à 120 %).
- Sous `launch_min_speed` = 6 m/s, le coup garde son recul habituel (pas d'éjection à bas pourcentage).
- Direction : celle du coup s'il a une composante verticale (Haut+X, certains spéciaux), sinon **40°** au-dessus de l'horizontale (`launch_angle_deg`), du côté où pousse le coup.
- La vitesse horizontale est tenue `launch_lock_per_speed × v` = **3,5 × v ticks** (plafond 90) par `motor.launch(v, lock)` (contrat §5). La distance parcourue croît donc comme v², ce qui donne une montée nette du danger avec le pourcentage.

Mesure (`tools/test_modes_smash.gd`, BAL-09) : un X3 de Frost au centre éjecte Cinder Warden passif à partir de **120 %** depuis #16 (poids de Cinder 100 ; 140 % avant), cible 110 à 160 %.

### 5.3 Zones d'éjection, vies, réapparition

- Zones (spec §10.2, hors de l'écran) : x < −14, x > +14, y > +12, y < −6.
- 3 vies (`stocks`). Sortie de zone : une vie en moins ; réapparition au-dessus de la **plateforme haute** (spec), du côté de départ du combattant, à **0 %**, sans élan ni action en cours, intangible **90 ticks** (fin anticipée s'il attaque, spec §4 « 90 f ou action »).
- Dernière vie : KO (`combat.knock_out()`), le combattant est masqué et immobilisé ; l'arène affiche VICTOIRE ou DÉFAITE. REJOUER rend les 3 vies.

### 5.4 HUD Smash

- La barre devient une plaque sombre à la couleur du royaume, et le texte « NOM  45 % » donne les **dégâts** ; la couleur du texte passe du blanc (0 %) à l'ambre (80 %) puis au rouge (≥ 150 %).
- Une pastille ronde par vie sous la barre (22 unités), à la couleur du royaume ; une vie perdue est éteinte. Alignées sur le bord extérieur de chaque barre, loin des commandes tactiles.
- Survival : HUD inchangé (« NOM  78 % » des PV).

## 6. Intangibilité (#48) et écran de sélection

- **Contrat** : `combat.set_intangible_ticks(n)` (COMBAT_CONTRACT §9). Jouable, mais `deliver_hit` renvoie IGNORED. Décomptée en ticks propres ; s'arrête si le combattant attaque ou lance un spécial.
- **Luna** : au retour sur la plateforme, `release_intangible_ticks` = **30 ticks** (≈ 0,5 s). Le point de lâcher est fixe : un adversaire ne peut plus y attendre pour frapper gratuitement.
- **Réapparition** (Survival après chute, Smash après éjection) : 90 ticks, même mécanisme.
- **Écran de sélection** (`scenes/ui/mode_select.tscn`, scène principale) : style du menu pause ; quatre boutons de mode (nom et une ligne d'explication) et trois boutons de niveau d'IA (Facile, Normal, Difficile ; **Normal** par défaut, AI_LEVELS §5). Toucher un mode lance le match aussitôt. Chaque bouton fait au moins 48 dp (même calcul que `TouchControls.min_touch_size()`) et passe par `TouchUiBridge`. Le dernier choix est enregistré (`user://settings.cfg`, section `match` : `mode`, `ai_level`) et présélectionné au lancement suivant.

## 7. Tests

| Suite | Couvre |
|---|---|
| `tools/test_modes_survival.gd` | Survival par défaut, PV, victoire au KO, REJOUER, chute −15 PV symétrique et intangible, KO par chute |
| `tools/test_modes_smash.gd` | Pourcentage, Luna désactivée, knockback croissant (formule et distance), éjection par les 3 bords, vies par combattant, réapparition intangible et jouable, KO à la dernière vie, REJOUER, HUD, BAL-09 |
| `tools/test_modes_competitive.gd` | Luna désactivée, chute pénalisée, aucun tirage dans les règles, deux simulations IA identiques ; Entraînement (mannequin, PV infinis, chute gratuite) |
| `tools/test_mode_select.gd` | Scène principale, 4 modes + 3 niveaux, Normal par défaut, 48 dp, TouchUiBridge, persistance et relecture, passage à l'arène, REJOUER, MODES du menu pause |
| `tools/test_intangible.gd` | IGNORED sans dégâts ni hitstop, jouable, décompte, fin à l'attaque, reset, intangibilité au retour de Luna |

## 8. Décisions ouvertes

1. Pénalité de chute en Survival : −15 PV (PROPOSITION de la spec, décision n° 4 de COMBAT_SPEC §12).
2. Préréglage compétitif fondé sur Survival (PV) plutôt que sur Smash (§3).
3. Formule de knockback généralisée (§5.2) et valeurs : angle 40°, seuil 6 m/s, tenue 3,5 × v ticks.
4. Intangibilité : 30 ticks au retour de Luna, 90 à la réapparition, fin anticipée en attaquant.
5. Smash : Luna désactivée ; minuterie (180 s) et DI non implémentées.
6. Survival : minuterie 99 s et manches au meilleur des 3 non implémentées.
7. L'écran de sélection devient la scène principale : `tools/android_qa.sh` capture désormais cet écran au lancement (et non l'arène).
