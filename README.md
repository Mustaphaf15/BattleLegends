# Battle Legends

Jeu de combat de plateforme 2,5D, fantasy mystérieuse et épique dans l'univers d'Aetheria. Godot 4.4.1 (rendu GL Compatibility), Android en priorité.

**État au 2026-12-14 : prototype jouable avancé (vertical slice), non validé sur téléphone réel.** Le détail, avec une preuve par fonctionnalité, se trouve dans [`docs/production/AUDIT_GLOBAL_2026-12-14.md`](docs/production/AUDIT_GLOBAL_2026-12-14.md).

## Ce qui est jouable aujourd'hui

- **Écran de démarrage** (`scenes/ui/mode_select.tscn`) : choix du mode et du niveau de l'IA (Facile, Normal, Difficile ; Normal par défaut). Le choix est mémorisé.
- **Modes** :
  - **Survival** : barre de PV, KO à 0 PV ; Luna sauve une fois par match, puis chaque chute coûte 15 PV.
  - **Smash** : les dégâts font monter un pourcentage, le knockback grandit avec lui ; 3 vies, éjection hors de l'écran.
  - **Duel compétitif** : Survival sans Luna ni aléa.
  - **Entraînement** : mannequin, PV infinis.
- **Arène** : la forêt magique d'Elyndor, île suspendue avec un fond en couches, deux champignons rebondissants et trois plateformes traversables par-dessous. La plateforme haute s'atteint au double saut.
- **Personnages** : **Frost** (glace, rapide) contre **Cinder Warden** (feu et forge, lourd). Modèles low-poly originaux et procéduraux.
- **Combat** :
  - chaîne X1-X2-X3, coups haut, bas et aérien, avec atterrissage pénalisé ;
  - 4 spéciaux Y par personnage selon la direction, avec cooldowns et un usage par vol pour le spécial haut ;
  - garde B maintenue avec jauge et rupture, parade au bon timing, Perfect Punish ;
  - hitstop et anti-combo infini ;
  - les combattants ne se traversent pas, mais on peut sauter par-dessus l'adversaire.
- **IA** : passe par les mêmes commandes qu'un joueur, avec un temps de réaction et sans tricher. Le niveau Difficile garde, pare et utilise les spéciaux.
- **Présentation** :
  - poses calées sur les frames actives des coups ;
  - étincelles de la couleur de l'attaquant ;
  - effets de glace, de braise, de garde et de parade ;
  - secousses de caméra désactivables ;
  - 7 sons générés par le code, **jamais encore écoutés sur un téléphone**.
- **Réglages** (menu pause ❚❚) : mode gaucher, taille et opacité des commandes, effets réduits, secousses. Ils sont enregistrés dans `user://`.

## Commandes

- **Tactile** : joystick analogique à gauche, losange à droite (droite et gauche inversées en mode gaucher). Toutes les commandes sont multitouch et réagissent à l'appui.

  | Bouton | Action |
  |---|---|
  | **A** (bas) | saut, double saut ; un appui court fait un saut court |
  | **X** | attaque et combos (+ direction : coup haut ou coup bas) |
  | **Y** (haut) | attaque spéciale (seule, côté, haut, bas) |
  | **B** | garde maintenue ; un appui au bon moment fait une parade |

- **Clavier** : Q/D ou flèches pour se déplacer, Espace ou A pour sauter, X attaque, Y spécial, B garde, Échap ou P pour la pause.

## Ce qui manque

Le suivi se fait dans les issues GitHub ; la planification est dans [`docs/production/ROADMAP_CODEX.md`](docs/production/ROADMAP_CODEX.md).

| Élément manquant | Issue |
|---|---|
| Validation sur téléphone réel des sprints S1 à S4 : multitouch, ressenti, rendu, sons, performance | #20 |
| Zephyr et Terra, sélection du personnage (en cours) | #16 |
| Minuterie, manches au meilleur des 3, DI, IA qui revient sur l'île en Smash, mode Arcade | #14, #15 |
| Sauvegarde de la progression | #17 |
| Quête des Quatre Sceaux | #18 |
| Legend dans le jeu 3D | #19 |
| Mode en ligne entre amis | voir la roadmap |
| Roster cible de 20 personnages, autres arènes | voir la roadmap |

**Legend** (décision du propriétaire) : une voie garantie, dont le détail n'est volontairement pas publié, et en plus un tirage de **1/100 000** par victoire éligible, configurable, qui ne remplace pas cette voie. L'ancienne voie « million de kills » est **définitivement abandonnée**. Cinématique prévue d'environ 2 minutes, sans voix parlée. Rien de tout cela n'est encore implémenté dans le jeu 3D.

**Référence 2D historique** (`scenes/arena.tscn`, `scripts/arena.gd`) : conservée dans le dépôt, inaccessible depuis le jeu, figée. Ses limites sont connues :
- coups qui ignorent la hauteur ;
- plateformes sans collisions ;
- ancien tirage 1/600 000.

Elle ne fait pas référence.

## Développement

- Godot **4.4.1**, ne pas changer de version. Tests headless déterministes :
  ```
  GODOT_BIN=/chemin/vers/godot-4.4.1 bash tools/run_tests.sh
  ```
  La suite compte 38 suites `tools/test_*.gd`, tourne à `--fixed-fps 60` et échoue sur toute ligne `ERROR:`.
- **CI GitHub** :
  - `Headless tests` sur chaque PR ;
  - `Build Android APK` (suite complète, export et vérification de l'APK) sur `main` ;
  - `Android Emulator QA` (installation et lancement sur Android 10 x86_64, capture et logs) ;
  - GitGuardian.
- Ces contrôles **ne remplacent pas** un essai sur téléphone : procédure dans [`docs/qa/DEVICE_VALIDATION.md`](docs/qa/DEVICE_VALIDATION.md).
- Documents de référence :

  | Document | Contenu |
  |---|---|
  | [`docs/design/COMBAT_SPEC.md`](docs/design/COMBAT_SPEC.md) | Spécification du combat |
  | [`docs/architecture/COMBAT_CONTRACT.md`](docs/architecture/COMBAT_CONTRACT.md) | Contrat de combat |
  | [`docs/architecture/INPUT_CONTRACT.md`](docs/architecture/INPUT_CONTRACT.md) | Contrat d'entrées |
  | [`docs/design/TEST_MATRIX.md`](docs/design/TEST_MATRIX.md) | Matrice de tests |
  | [`docs/lore/BIBLE.md`](docs/lore/BIBLE.md) | Bible, partie publique |
  | [`AGENTS.md`](AGENTS.md) | Règles des agents |

## Installation (développement)

Télécharger l'artefact APK de la dernière compilation verte de `main` dans GitHub Actions, puis l'installer sur un appareil Android ARM64 en autorisant les sources inconnues. C'est un build debug de prototype, pas une release.
