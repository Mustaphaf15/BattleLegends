# Battle Legends — Roadmap Codex / Sprints

## Révision du 2026-12-14 (audit global) — fait foi

Source : `docs/production/AUDIT_GLOBAL_2026-12-14.md` (état réel avec preuves). S0 à S4 sont **livrés en code** (PR #22–#49 fusionnées, 38 suites vertes), mais **aucun sprint n'est clos** : la Definition of Done exige une validation sur téléphone réel, qui n'a pas encore eu lieu. **Règle depuis le 2026-12-14 : aucune PR n'est fusionnée sans autorisation explicite du propriétaire.**

Objectifs du propriétaire (2026-12-14) : 20 personnages jouables équilibrés à terme ; hors ligne avec bots et plusieurs difficultés ; **en ligne entre amis sur des téléphones différents** ; cinématique de Legend ≈ 2 min sans voix parlée ; Frost premier personnage, forêt magique première arène.

| Sprint | Objectif | Issues | Dépendances | Gate de sortie (mesurable) | Validation humaine |
|---|---|---|---|---|---|
| S5 Stabilisation et preuve réelle | Prouver S1–S4 sur téléphone ; QA CI dans l'arène ; 4 personnages | #20 (campagne avancée), #50, #16, #48, #7 (M4–M6) | — | DEV-01..38 remplis sur ≥ 1 téléphone ; run QA avec `arena.png` ; matrice 4×4 entre 35 % et 65 % | Le propriétaire filme et remplit la checklist |
| S6 Spike réseau et parcours joueur | Déterminisme mesuré et architecture en ligne choisie ; écran titre → sélection → combat → résultats | #51, #54 | S5 | Hash d'état identique sur 3 600 ticks entre 2 machines ; navigation complète testée | Choix de l'architecture et de l'hébergement |
| S7 Modes et IA complets | Minuterie, manches au meilleur des 3, DI, IA qui revient sur l'île, Arcade | #14, #15 | S5 | MOD-02 ✅ ; IA Smash qui revient ≥ 80 % des cas ; Arcade jouable de bout en bout | Ressenti des valeurs |
| S8 Progression et Legend | Sauvegarde, quête des Quatre Sceaux, tirage 1/100 000, cinématique ≈ 2 min sans voix parlée | #17, #18, #19 | S6 (parcours) | Sauvegarde robuste (coupure, corruption) ; tirage testé statistiquement ; quête garantie testée | Contenu de la cinématique, lore secret (hors dépôt) |
| S9 En ligne | Match entre amis sur 2 téléphones | #52 | #51, S7 | 10 matchs sans désynchronisation ; retard ≤ 3 images à 60 ms | Essais réels ; tout coût d'hébergement |
| S10 Contenu | Pipeline vers 20 personnages ; arènes des royaumes | #53, #55, #13 | S5, S6 | Personnage ajouté par les seules données ; matchups entre 35 % et 65 % | Noms et lore des nouveaux personnages |
| S11 Optimisation et bêta | Performance, accessibilité, release candidate | #20 (campagne finale), #21 | tout | 60 FPS stables sur un téléphone d'entrée de gamme cible ; checklist bêta | Publication (jamais sans accord) |

**Pourquoi le spike réseau en S6 et non en fin de projet** : le jeu en ligne (rollback ou lockstep) exige une simulation déterministe pilotée uniquement par les entrées. Le vérifier avant d'écrire 16 personnages et 4 arènes évite une réécriture. Le mode en ligne complet reste en S9.

**Règles inchangées** : une issue = une branche `codex/sN-issue-N-…` = une PR ; tests `tools/test_*.gd` obligatoires ; aucune issue fermée sans critères validés (dont le téléphone pour le tactile, le visuel, l'audio et la performance) ; décisions non validées marquées PROPOSITION.

---

## Plan initial (2026-11-07) — historique


> Source de vérité de planification : GitHub Issues #2 à #21. Les statuts dans ce fichier sont initiaux et ne se synchronisent pas automatiquement. Le suivi réel se fait via les issues et PR. Aucun sprint n'est déclaré terminé à la création du plan.

## Vision et périmètre
Jeu de combat 2,5D fantasy mystérieux et épique sous Godot 4.4.1, Android prioritaire. Combat équilibré, accessible, avec combos, spéciaux, garde et parade. Univers Aetheria, Éther et Cœur des Légendes; royaumes Nivareth/Vulkhar/Aeralis/Thaloria/Elyndor; Frost, Cinder Warden, Zephyr, Terra, Luna, Legend/Auren, Néant. **Canon narratif proposé à formaliser en S0**, pas encore une implémentation.
Contrôles cible : A saut/double saut, X attaque et combos, Y spécial directionnel, B garde maintenue/parade au timing, joystick analogique. Survival = PV, Smash = éjection. Legend : quête secrète garantie; chance aléatoire **1/100000 validée le 2026-12-12**, configurable, en possibilité supplémentaire. Ne pas remplacer la quête par un RNG. **Décisions validées le 2026-12-12** : Y = attaque spéciale; B = garde maintenue et parade au timing; plateforme supérieure accessible depuis le sol grâce au double saut. Les révélations narratives (SECRET) sont tenues hors dépôt public.

## Tableau de pilotage
| Sprint | But | Issues | Gate de sortie |
|---|---|---|---|
| S0 | Audit, canon, spécifications | #2 #3 #4 | Baseline vérifiée et règles écrites |
| S1 | Fondations | #5 #6 #7 | Sauts fiables + multitouch réel + tests |
| S2 | Combat vertical slice | #8 #9 #10 | Deux combattants avec combats équilibrés |
| S3 | Art et identité | #11 #12 #13 | Cohérence visuelle et Luna testable |
| S4 | Modes et contenu | #14 #15 #16 | Smash/Survival, IA, quatre personnages |
| S5 | Progression et Legend | #17 #18 #19 | Quête garantie, sauvegarde, rareté vérifiée |
| S6 | Bêta Android | #20 #21 | APK et essais réels documentés |

## Ordre et dépendances
- S0 précède tout changement majeur de gameplay ou d'histoire.
- S1 bloque les fonctionnalités avancées de S2; priorité immédiate à #5 et #6.
- S2 et S3 peuvent partiellement avancer en parallèle après la définition des contrats S0.
- S4 dépend de la stabilité du combat; S5 dépend des sauvegardes et de la définition du canon.
- S6 teste en continu dès S1; la validation finale reste à la fin.
- Ne pas supposer que la correction de `scripts/arena.gd` valide la scène principale : `project.godot` démarre `scenes/arena_3d.tscn`. Vérifier les deux implémentations et la couverture des tests.

## Règles de travail des agents Codex
1. Lire ce fichier, le README et les issues ouvertes avant de coder; faire un audit factuel de l'existant.
2. Choisir une issue et annoncer la prise en charge dans sa PR; ne pas fermer l'issue au début.
3. Créer une branche `codex/sN-issue-N-description`; PR de taille raisonnable avec `Refs #N` et `Closes #N` uniquement lorsque les critères sont remplis.
4. Répartir les agents par domaine (gameplay/physics, architecture/tests, art/UI, narrative/progression, Android/QA). Éviter les modifications concurrentes du même fichier.
5. À chaque PR : contexte, changements, risques, tests automatisés, preuve visuelle si pertinent, compatibilité Android, liens d'issues.
6. Ne jamais déclarer une tâche terminée sur le seul succès de la CI. Multitouch, rendu, performance et ergonomie exigent des essais sur appareil réel.
7. Conserver les décisions non validées comme configurables et marquées PROPOSITION. Ne pas inventer des fonctionnalités déjà livrées.
8. Après fusion et validation, cocher la checklist de l'issue, fermer l'issue et mettre à jour la documentation. Signaler explicitement les blocages.
9. Régression = nouvelle issue liée, priorité P0 si gameplay bloquant.
10. Pas d'assets ou musiques copiés d'autres jeux; produire des éléments originaux et documenter les licences.

## Definition of Ready
- Objectif et critères d'acceptation clairs.
- Dépendances identifiées.
- Fichiers et scène cible connus.
- Test de validation décrit.

## Definition of Done
- Implémentation intégrée, tests automatisés verts, pas de régression connue non documentée.
- APK exportable et scène principale vérifiée.
- Pour les fonctions visuelles/tactiles : test sur Android réel avec résultat consigné.
- Documentation et issue mises à jour, PR fusionnée.

## Statuts de suivi recommandés
Todo → In progress → In review → QA Android → Done; Blocked si dépendance. GitHub Issues/PR font foi; les labels et GitHub Projects peuvent être configurés ultérieurement. **Aucun milestone GitHub ni tableau Projects n'a été créé par cette opération**.

## Risques majeurs
- Confusion entre prototype 2D et scène 3D active.
- Collisions plateformes et saut non fiabilisés.
- Multitouch non validé sur téléphone.
- Équilibrage des pouvoirs et des avantages de Legend.
- Cinématique 120 s, sauvegarde et ressources mobiles coûteuses.
- Portée 20 personnages et 6 joueurs : ambitions futures, hors MVP.

## Mission de démarrage Codex
Commencer par #2, #3 et #4 (audit, canon et règles), puis #5 et #6. Produire une PR par issue; ne pas démarrer la production de Legend avant les prérequis. Tenir un compte rendu de sprint avec issues ouvertes/fermées, risques, démos APK et décisions en attente.
