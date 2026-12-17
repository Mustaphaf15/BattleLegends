# Instructions agents — Battle Legends

Consulter obligatoirement [la roadmap](docs/production/ROADMAP_CODEX.md), [la matrice des skills](docs/production/CODEX_SKILLS.md), les issues GitHub ouvertes et le README avant tout changement.

## Mission
Livrer progressivement un jeu de combat Android 2,5D original, stable et cohérent avec la bible fantasy mystérieuse et épique. Les exigences du sprint et les critères d'acceptation de chaque issue priment sur l'ajout opportuniste de fonctionnalités.

## Règles
- Une issue par unité de travail et une PR reliée à l'issue.
- Auditer les fichiers actuels avant d'éditer. Scène principale : `scenes/ui/mode_select.tscn` (sélection), puis l'arène de jeu `scenes/arena_3d.tscn`. La référence 2D (`scenes/arena.tscn`) est historique, figée et inaccessible depuis le jeu : ne pas la modifier.
- Priorité aux bugs de saut, collisions, multitouch et au combat avant les extensions narratives.
- Tester Godot headless et la compilation APK; ne jamais prétendre à une validation Android réelle sans preuve.
- Ne pas fusionner du code non testé ou ajouter d'assets non originaux. **Règle de fusion (propriétaire, 2026-12-16, élargie le 2026-12-17 : « Oui, fusion seule »)** : seul l'orchestrateur fusionne, sans demander, toute PR (documentation, tests et code de jeu) après revue, suite complète verte, CI verte et preuve en conteneur ou émulateur Android quand le jeu change. Les agents ouvrent des PR prêtes et ne fusionnent jamais. Restent soumis à l'accord du propriétaire : publication d'une Release ou d'un APK, changement des décisions fondamentales de game design, canon narratif.
- **Validation Android (propriétaire, 2026-12-16)** : pas de test sur le téléphone du propriétaire ; l'orchestrateur lance ses propres conteneurs ou émulateurs et joint des captures. Toujours écrire « conteneur » ou « émulateur » : ce n'est pas une preuve sur téléphone réel.
- Faire respecter le canon narratif et la cohérence visuelle. Les nouveaux noms restent des propositions à valider. Décisions validées le 2026-12-12 : Legend débloqué de façon garantie par la quête secrète, tirage 1/100000 configurable en possibilité supplémentaire; Y = attaque spéciale; B = garde maintenue + parade au timing; plateforme supérieure accessible au double saut ; saut court ≈ 0,6 m. La voie « million de kills » est définitivement abandonnée : ne jamais la réintroduire. Cinématique de Legend ≈ 2 min sans voix parlée. Objectifs : 20 personnages à terme, mode en ligne entre amis.
- Ne jamais écrire de révélation narrative (SECRET) dans le dépôt public : la demander à l'orchestrateur.
- Signaler les dépendances et conflits entre agents, garder les PR ciblées.
- Fermer les issues uniquement après fusion et vérification des critères.

## Point de départ
Lire `docs/production/AUDIT_GLOBAL_2026-12-14.md` (état réel, preuves) puis le sprint courant dans `docs/production/ROADMAP_CODEX.md`. Tests : `GODOT_BIN=… bash tools/run_tests.sh` (40 suites au 2026-12-17, `--fixed-fps 60`). Toute nouvelle fonctionnalité arrive avec son test `tools/test_*.gd` et son `.uid`.
