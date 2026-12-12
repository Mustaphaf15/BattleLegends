# Battle Legends

Prototype Android Godot 4.4.1. Le sprint v0.2 est en cours ; la scène principale est désormais une architecture 3D provisoire. Le prototype 2D historique (`scenes/arena.tscn`) reste dans le dépôt comme référence, mais n’est plus accessible depuis le jeu (décision du propriétaire du 2026-12-12).

## Prototype 3D

Caméra orthographique de côté, environnement éclairé, matériaux compatibles mobile, plateformes physiques réutilisables et Frost avec un modèle original d’armure/cristaux et Cinder Warden, adversaire original cuivre/charbon à cornes et marteau. Déplacement horizontal et saut physiques du joueur, au clavier ou avec les commandes tactiles multitouch (joystick analogique, A/X/Y/B à l’appui, pause, mode gaucher ; #6). Frost dispose de neuf animations (Idle, Run, Jump, Fall, Attack, Block, Parry, Hit, KO), de cristaux mobiles et d’une attaque visuelle via X (clavier ou bouton tactile). La forêt magique comporte arbres, plantes, rochers, cristaux, particules et deux champignons rebondissants de récupération aux bords. Les plateformes hautes se traversent depuis dessous puis permettent d’atterrir dessus. Le bot poursuit, saute et attaque automatiquement. Le combat 3D de référence possède PV, coups, recul, étourdissement, victoire/défaite et Rejouer.

La CI Android Emulator QA installe et lance l’APK exact sur Android 10 x86_64, puis produit une capture et les logs. Une capture doit être revue pour valider le rendu. Ce smoke test ne valide ni le multitouch ni les performances sur téléphone.

## Commandes

- **Clavier** : Q/D ou flèches pour se déplacer, Espace ou A pour sauter, X pour attaquer, Y pour l’attaque spéciale, B pour la garde, Échap ou P pour la pause.
- **Tactile (Android)** : joystick analogique (zone morte radiale 0,20) et losange A/X/Y/B : Y en haut, A en bas, X côté intérieur, B côté extérieur. Les boutons agissent à l’appui et sont multitouch (chaque doigt est suivi par son index). Le losange est aplati pour rester sous les plateformes latérales. Joystick et boutons s’écartent des champignons rebondissants et de toute plateforme, sans jamais se chevaucher. Cibles d’au moins 48 dp, converties avec la densité de l’écran. La zone sûre (encoche) est respectée.
- **Boutons d’interface** (REJOUER, REPRENDRE et réglages du menu pause) : ils répondent au tap de n’importe quel doigt, même quand un autre doigt tient le joystick. Un tap ne déclenche qu’une action, sans doublon entre le toucher et la souris émulée (`scripts/input/touch_ui_bridge.gd`).
- **Menu pause** (bouton ❚❚ en haut au centre) : mode gaucher (joystick à droite), taille et opacité des commandes. Les réglages s’appliquent immédiatement. Ils sont enregistrés dans `user://touch_controls.cfg` à la fermeture du menu, ou à la suspension de l’application s’ils ont changé, et non à chaque cran de curseur.

Décisions de l’orchestrateur (S1, définitives) :
- **affichage** : `window/stretch/mode="canvas_items"` avec `window/stretch/aspect="expand"`, sur une base de 1280×720. Les écrans plus larges que 16:9 gagnent de la largeur ; les tablettes 4:3 gagnent de la hauteur ;
- **perte de focus** (bouton d’accueil, volet de notifications) : toutes les commandes sont relâchées et le menu pause s’ouvre.

Disposition vérifiée en headless par `tools/test_touch_layout.gd` sur les formats 20:9 (2400×1080), 19,5:9 (2340×1080), 16:9 (1920×1080), 4:3 (2048×1536) et 18:9 (1440×720), en mode droitier et gaucher. La densité et l’encoche y sont simulées : ce test ne remplace pas un essai sur téléphone.

## Fonctionnalités de la référence 2D

Référence historique figée, distincte de la scène 3D principale. Combat Frost contre bot, déplacement, saut, attaque, blocage maintenu (B), parry (Y, ancien schéma), combo XXXX pendant un étourdissement. Boutons Y en haut, B à droite, A en bas, X à gauche. Rejouer restaure les états du combat. Les contacts sont libérés lors de la suspension.

## Installation

Télécharger et extraire l’artifact de la dernière compilation verte dans Actions. Installer le fichier APK sur un appareil Android ARM64 (Android 5 ou ultérieur), en autorisant l’installation depuis cette source. Signature debug : prototype de développement.

## Validation

La CI importe le projet, lance un smoke test headless et les régressions `tools/test_baseline.gd`, puis exporte et vérifie le contenu et la signature de l’APK. Ces contrôles ne remplacent pas une installation et des essais sur Android.

## Limites connues

Modèles procéduraux de prototype. Le blocage/parry 3D réels, les hitboxes formelles et les modes Survival/Smash sélectionnables restent à livrer. B/Y activent actuellement des poses provisoires. Cible validée (2026-12-12) : A saut/double saut, X attaque, **Y attaque spéciale**, **B garde maintenue et parade au timing** (voir `docs/design/COMBAT_SPEC.md`). Les commandes tactiles 3D (joystick analogique, A/X/Y/B) sont testées en headless (injection d’événements multi-doigts) mais pas encore validées sur un téléphone physique.

La référence 2D conserve ses limites historiques : plateformes dessinées sans collisions, attaques ignorant la distance verticale et option joystick/flèches changeant seulement le libellé.

Legend (décision du 2026-12-12) : Legend se mérite par une voie garantie, dont les détails ne sont volontairement pas publiés ; un tirage aléatoire de **1/100 000** par victoire éligible, configurable, est une possibilité supplémentaire qui ne la remplace pas. Ni cette voie, ni le tirage 1/100 000, ni la sauvegarde ne sont encore implémentés dans la scène 3D. La référence 2D conserve un ancien tirage 1/600 000 avec une présentation textuelle temporaire ; il ne fait pas référence. La voie « million de kills » du README initial est abandonnée. La cinématique finale complète n’est pas livrée.
