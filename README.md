# Battle Legends

Prototype Android Godot 4.4.1. Le sprint v0.2 est en cours ; la scène principale est désormais une architecture 3D provisoire. La référence 2D reste accessible avec le bouton « RÉFÉRENCE 2D ».

## Prototype 3D

Caméra orthographique de côté, environnement éclairé, matériaux compatibles mobile, plateformes physiques réutilisables et Frost avec un modèle original d’armure/cristaux et Cinder Warden, adversaire original cuivre/charbon à cornes et marteau. Déplacement horizontal et saut physiques du joueur, au clavier ou avec les commandes tactiles multitouch (joystick analogique, A/X/Y/B à l’appui, pause, mode gaucher ; #6). Frost dispose de neuf animations (Idle, Run, Jump, Fall, Attack, Block, Parry, Hit, KO), de cristaux mobiles et d’une attaque visuelle via X (clavier ou bouton tactile). La forêt magique comporte arbres, plantes, rochers, cristaux, particules et deux champignons rebondissants de récupération aux bords. Les plateformes hautes se traversent depuis dessous puis permettent d’atterrir dessus. Le bot poursuit, saute et attaque automatiquement. Le combat 3D de référence possède PV, coups, recul, étourdissement, victoire/défaite et Rejouer.

La CI Android Emulator QA installe et lance l’APK exact sur Android 10 x86_64, puis produit une capture et les logs. Une capture doit être revue pour valider le rendu. Ce smoke test ne valide ni le multitouch ni les performances sur téléphone.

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
