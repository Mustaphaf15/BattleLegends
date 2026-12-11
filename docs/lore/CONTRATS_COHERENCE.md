# Contrats de cohérence narrative — Battle Legends

> Issue de référence : #3. Compagnon de [`BIBLE.md`](BIBLE.md).
> Ces contrats s'appliquent à tout texte visible du joueur (UI, scènes, cinématiques, sous-titres), au README, aux noms de ressources visibles et aux nouvelles fiches lore. Chaque règle est vérifiable (commande, relecture ciblée ou critère binaire).
> Niveaux : **[CANON]** = écrit par le propriétaire ; **[PROPOSITION]** = à valider. Une règle marquée PROPOSITION n'est pas bloquante tant que le propriétaire ne l'a pas validée, mais doit être signalée en revue.

## 1. Règles de statut

| ID | Règle | Vérification |
|---|---|---|
| C-01 | Tout élément de lore ajouté dans le dépôt porte un niveau : CANON (avec source), PROPOSITION ou SECRET. | Relecture de la PR : chaque nouvel élément narratif est cité dans `BIBLE.md` avec son niveau. |
| C-02 | Un agent ne promeut jamais une PROPOSITION en CANON. Seul le propriétaire le fait (commit ou commentaire d'issue de sa part). | `git log` / auteur du commit ou de l'issue. |
| C-03 | Aucune décision tranchée sur une incohérence listée au §5 sans décision du propriétaire. | La PR qui touche le sujet cite la décision (lien de commentaire). |
| C-04 | Les valeurs non validées (probabilités, seuils, durées) restent configurables et marquées PROPOSITION (`ROADMAP_CODEX.md`, règle 7). | Pas de constante magique dans le code pour ces valeurs ; présence d'un paramètre exposé. |

## 2. Noms exacts et orthographe

### 2.1 Noms canon (écrits par le propriétaire)

| Forme exacte | Type | Source | Formes interdites |
|---|---|---|---|
| Battle Legends | Titre du jeu | `README.md` | Battle Legend, BattleLegends (sauf identifiants techniques) |
| Aetheria | Monde | `ROADMAP_CODEX.md` | Aethéria, Aetherya, Etheria |
| Éther | Énergie | `ROADMAP_CODEX.md` | Ether (sans accent dans un texte français), Aether, éther (minuscule) dans le lore |
| Cœur des Légendes | Lieu/objet | `ROADMAP_CODEX.md` | Coeur des Légendes (sans ligature, toléré seulement si la police ne la rend pas), Cœur des Legends |
| Nivareth | Royaume | `ROADMAP_CODEX.md` | Nivarreth, Nivaret |
| Vulkhar | Royaume | `ROADMAP_CODEX.md` | Vulkar, Vulcar |
| Aeralis | Royaume | `ROADMAP_CODEX.md` | Aéralis, Aerallis |
| Thaloria | Royaume | `ROADMAP_CODEX.md` | Thalloria, Taloria |
| Elyndor | Royaume | `ROADMAP_CODEX.md` | Elindor, Elyndore |
| Frost | Personnage | code, `README.md` | Frosty, Le Frost |
| Cinder Warden | Personnage | `bot_visual.gd`, `arena_3d.gd`, `README.md` | Cinder-Warden, Cinderwarden ; « Cinder » seul toléré en interne (#10), pas en UI (I-10) |
| Zephyr | Personnage | #16 | Zéphyr, Zephir |
| Terra | Personnage | #16 | Tera |
| Luna | Personnage | #13, #18 | Lune (comme nom propre) |
| Legend | Personnage | README, code | Légende (comme nom propre du personnage) |
| Auren | Nom lié à Legend — **SECRET** | `ROADMAP_CODEX.md` | Aurèn, Auran. Jamais en UI avant déblocage (C-S1). |
| Néant | Force/antagoniste | `ROADMAP_CODEX.md` | Neant (sans accent en français), le néant (minuscule) comme nom propre |
| Quête des Quatre Sceaux | Quête — **SECRET** | #18 | Quête des 4 Sceaux, Quatre sceaux |
| Perfect Punish | Mécanique | #9, `arena.gd` | Perfect-Punish |

Identifiants de code (noms de fichiers, variables) : ASCII autorisé (`neant`, `coeur_des_legendes`), mais le texte affiché utilise la forme exacte.

### 2.2 Vérification automatisable (proposée)

Commande indicative, à lancer à la racine avant une PR touchant des textes :

```bash
grep -rnE "Nivarreth|Vulkar|Thalloria|Elindor|Aethéria|Cinder-Warden|Cinderwarden|Zéphyr|\bNeant\b|\bAuren\b" \
  scripts scenes README.md docs --include='*.gd' --include='*.tscn' --include='*.md' \
  | grep -v "docs/lore/"
```

Résultat attendu : aucune ligne, sauf l'occurrence connue de `Legend/Auren` dans `docs/production/ROADMAP_CODEX.md` (document de production, voir I-05). État au 2026-12-11 : cette seule ligne. Toute autre occurrence de `Auren` hors de `docs/lore/` doit être justifiée (déblocage effectif).

### 2.3 Noms nouveaux introduits par la bible — [PROPOSITION]

À valider ou rejeter un par un : épithètes *La Sentinelle du Givre*, *Le Gardien de la Forge*, *Le Souffle Errant*, *L'Ancre de Pierre*, *La Veilleuse* ; éléments *givre, braise, souffle, roche, sève-lumière* ; rôle *veilleuse du sanctuaire*. Aucun nouveau nom propre de lieu ou de personnage n'est ajouté.

## 3. Glossaire

| Terme | Définition courte | Niveau |
|---|---|---|
| Aetheria | Le monde du jeu. | CANON (nom) / PROPOSITION (description) |
| Éther | Courant qui relie les royaumes ; chaque royaume le filtre en un élément. | CANON (nom) / PROPOSITION (description) |
| Cœur des Légendes | Point de convergence de l'Éther, lieu où les légendes laissent leur empreinte. | CANON (nom) / PROPOSITION / SECRET (nature réelle) |
| Royaume | L'une des cinq terres : Nivareth, Vulkhar, Aeralis, Thaloria, Elyndor. | CANON (noms) |
| Élément | Givre, braise, souffle, roche, sève-lumière. Glace/feu/vent/terre attestés (#12, #16). | CANON partiel / PROPOSITION |
| Néant | Absence d'Éther ; ce qui efface. | CANON (nom) / SECRET (nature) |
| Sceau | L'un des quatre sceaux de la quête secrète. | CANON (#18) / SECRET |
| Gardien | Adversaire qui tient un sceau (#18). | CANON (mot) / PROPOSITION (identité) |
| Sanctuaire | Lieu de la quête (#18). | CANON (mot) / PROPOSITION (situé en Elyndor) |
| Sauvetage (Luna) | Intervention unique, paramétrable, désactivable en compétition (#13). | CANON |
| Victoire éligible | Victoire comptée pour la progression / le tirage (#17, #19). Définition : #17. | CANON (terme) |
| Maîtrise | Niveaux cosmétiques de progression (#17). | CANON |
| Perfect Punish | Punition après parade parfaite (#9). | CANON |

## 4. Ton des textes UI

| ID | Règle | Niveau | Vérification |
|---|---|---|---|
| T-01 | Une seule langue d'affichage par build, choisie par le propriétaire (aujourd'hui mélange FR/EN, voir I-07). | PROPOSITION | Grep des `text =` et chaînes affichées : aucune chaîne dans l'autre langue hors noms propres et termes de mécanique validés. |
| T-02 | Messages de combat courts (idéalement trois mots ou moins), en majuscules, ponctuation française si FR (espace avant `!` et `?`, comme « VICTOIRE ! » existant). | PROPOSITION (aligné sur `arena_3d.gd`) | Relecture des chaînes. |
| T-03 | Ton sobre : pas d'humour méta, pas d'argot, pas de références à d'autres jeux, pas d'emoji dans l'UI de combat. | PROPOSITION | Relecture. |
| T-04 | Les noms propres respectent §2.1, y compris dans les majuscules : « FROST VS CINDER WARDEN ». | CANON (forme existante) | Grep §2.2. |
| T-05 | Le texte d'UI ne décrit jamais le lore ; il le suggère (une phrase par écran maximum hors tutoriel et sous-titres). | PROPOSITION | Relecture. |
| T-06 | Tout texte de cinématique a un sous-titre ou un équivalent lisible et un skip/replay (#19, #21). | CANON | Test manuel / revue de scène. |

## 5. Interdits

| ID | Interdit | Niveau | Vérification |
|---|---|---|---|
| X-01 | Copier un univers existant : noms, factions, objets, symboles, musiques, cris, slogans ou silhouettes reconnaissables d'une autre œuvre. | CANON (`AGENTS.md`, roadmap règle 10, brief) | Pour tout nouveau nom : recherche web exacte avant proposition, résultat noté dans la PR. |
| X-02 | Ajouter un asset (audio, image, police, modèle) sans origine et licence documentées. | CANON (roadmap règle 10) | Fichier de licence ou mention dans la PR. |
| X-03 | Révéler dans l'UI, le README, les notes de version, les titres de scènes ou les captures publiques : Auren, la nature du Néant, la structure et l'existence de la Quête des Quatre Sceaux, la vérité sur Luna, la nature du Cœur des Légendes. | CANON (#3 « préserver les révélations secrètes ») | Grep §2.2 + relecture des chaînes affichées avant déblocage. |
| X-04 | Remplacer la quête garantie par un tirage aléatoire comme seule voie vers Legend. | CANON (roadmap, #18) | Revue du code de déblocage. |
| X-05 | Donner à Legend, Luna ou tout contenu rare un avantage de statistiques pay-to-win ou un aléa injuste en compétition. | CANON (#13, #17, #19) | Revue d'équilibrage (#4, #10, #19). |
| X-06 | Figer dans le code une valeur narrative non validée (probabilité, seuil de kills/victoires, durée) sans paramètre. | CANON (roadmap règle 7) | Revue de code. |

### Contrats spécifiques aux secrets

| ID | Règle |
|---|---|
| C-S1 | Le nom « Auren » n'apparaît dans aucun texte affiché avant le déblocage de Legend. |
| C-S2 | Un texte public peut mentionner « Legend » et sa rareté (déjà publics dans le README), mais pas la quête, les sceaux, le sanctuaire ni Auren. |
| C-S3 | Les fichiers de ressources visibles par le joueur (noms de pistes audio, titres de scènes affichés) ne contiennent pas de spoiler. |
| C-S4 | Tout contenu SECRET ajouté au dépôt est placé uniquement dans `docs/lore/BIBLE.md` §3 (ou l'emplacement privé choisi par le propriétaire, I-05). |

## 6. Incohérences détectées dans l'existant

> Signalées, **non tranchées**. Chaque ligne attend une décision du propriétaire. Aucune modification de code ni du README n'est faite par cette PR.

| ID | Sujet | Constat (sources) | Question au propriétaire |
|---|---|---|---|
| I-01 | Probabilité de Legend | **1/600 000** après victoire : `README.md` (« tirage 1/600 000 après victoire »), README initial `ee9a09d`, `scripts/arena.gd:103` (`randi_range(1,600000) == 1`). **1/100 000 PROPOSITION non validée** : `ROADMAP_CODEX.md`, `AGENTS.md`, issue #19 (« à confirmer »). | Quelle valeur, et doit-elle rester configurable ? |
| I-02 | Voie(s) de déblocage | README initial : tirage **ou** 1 000 000 de kills. README actuel : tirage livré, « déblocage au million de kills » à implémenter. Roadmap + #18 : **quête secrète garantie**, « ne pas remplacer la quête par un RNG », « sans RNG obligatoire ». | Les trois voies coexistent-elles (tirage = raccourci rare, quête = voie garantie, million = voie d'endurance) ou certaines sont-elles abandonnées ? |
| I-03 | Tirage hors de la scène active | Le tirage n'existe que dans la référence 2D (`scripts/arena.gd`). La scène principale 3D (`scripts/arena_3d.gd`) n'a aucun tirage. `legend_unlock.gd` renvoie vers `scenes/arena.tscn` (2D) via « RETOUR AU COMBAT ». | À traiter par #19 ; confirmer que le retour doit viser la scène 3D. |
| I-04 | Unité de comptage | « kills » (README) vs « victoires éligibles » (#17, #19). | Compte-t-on des KO, des victoires, des victoires éligibles ? |
| I-05 | Secrets dans un dépôt public | Le dépôt est public. Les spoilers sont déjà publics : « Legend/Auren », « Néant » (roadmap), titre de l'issue #18 « Quête secrète des Quatre Sceaux et Luna », conditions de déblocage (README). La section §3 de la bible le sera aussi. | Garder les secrets dans le dépôt public, les déplacer dans un stockage privé, ou accepter qu'ils soient « secrets en jeu » seulement ? |
| I-06 | Statut des noms | La roadmap qualifie l'univers de « canon narratif proposé à formaliser en S0 » ; `AGENTS.md` : « les nouveaux noms […] sont des propositions à valider ». | Les noms Aetheria, Éther, Cœur des Légendes, les cinq royaumes, Zephyr, Terra, Luna, Auren, Néant sont-ils définitivement approuvés ? |
| I-07 | Langue de l'UI | 2D en anglais (« VICTORY! TAP TO RESTART », « DEFEAT! TAP TO RESTART », « PARRY! », « HIT! », « ROUND START! », « BOT HIT! », « MODE: ARROWS ») ; 3D en français (« VICTOIRE ! », « DÉFAITE ! », « REJOUER », « SAUT », « X ATTAQUE », « RÉFÉRENCE 2D ») ; écran Legend en anglais avec bouton français « RETOUR AU COMBAT ». | Langue cible (FR, EN, ou localisation) ; les cartons de la cinématique restent-ils en anglais comme choix stylistique ? |
| I-08 | Formes exactes des répliques | « LEGEND UNLOCKED » (README initial) vs « LEGEND UNLOCKED! » (code) ; « Hello Master » (#19) vs « HELLO, MASTER. » (code). | Forme de référence. |
| I-09 | Double usage de « Perfect Punish » | Mécanique de combat (#9, `arena.gd` « PERFECT PUNISH x2! ») et carton de la cinématique Legend (`legend_unlock.gd`). | Volontaire (écho narratif) ou à distinguer ? |
| I-10 | Nom de l'adversaire | « FROST VS BOT » (2D) vs « FROST VS CINDER WARDEN » (3D) ; « Cinder » abrégé dans #10. | La référence 2D doit-elle aussi nommer Cinder Warden ? « Cinder » est-il un surnom autorisé en UI ? |
| I-11 | Nom de l'arène | « forêt magique » (`README.md`, `docs/SPRINT-v0.2.md`) vs « Forêt enchantée » (#13). Aucun royaume rattaché. | Nom officiel ; rattachement à Elyndor (proposition) ? |
| I-12 | Cinématique et audio | README initial : apparition de Legend, inclinaison de tête à 45°, bande-son intense sans voix chantée. Prototype : texte seul. #19 : « audio original ». Fichier attendu `res://audio/legend_kick_overload_2_minutes.wav` absent du dépôt ; l'origine du titre « Kick Overload » n'est pas documentée. | Confirmer que la piste sera une création originale (X-01, X-02) et les éléments obligatoires de la cinématique. |
| I-13 | Rareté et équité | « Personnages de différentes raretés » (README initial) vs « aucune statistique pay-to-win » (#17) et « équilibrage Legend » (#19). | La rareté est-elle uniquement cosmétique / d'accès, sans avantage de statistiques ? |
| I-14 | Rôle de Luna | « Sauvetage unique » en forêt (#13, S3), « Sauvetages Luna » au pluriel (SPRINT v0.2, tâche 09), rôle dans la quête (#18, S5). Nature non définie (jouable, PNJ, mécanique d'arène). | Luna est-elle jouable ? Un sauvetage par combat ou un seul au total ? |
| I-15 | Cinq royaumes, quatre sceaux, quatre combattants | Cinq royaumes (roadmap), Quatre Sceaux (#18), quatre personnages jouables visés (#16). Aucune correspondance écrite. | Quel royaume n'a pas de sceau (proposition : Elyndor, siège du sanctuaire) ? |
| I-16 | Legend / Auren | Écriture « Legend/Auren » sans relation précisée. | Auren = vrai nom, nom d'avant l'éveil, ou autre personnage ? |
| I-17 | Deux numérotations de travail | `docs/SPRINT-v0.2.md` (tâches 01–16, ex. 09 Luna, 12 Legend) vs roadmap S0–S6 / issues #2–#21. | Quelle référence fait foi pour le contenu narratif ? (la roadmap indique : les issues). |

## 7. Décisions attendues du propriétaire (récapitulatif)

1. Approuver ou modifier les noms de la roadmap (I-06) et les épithètes proposées (§2.3).
2. Probabilité du tirage Legend : 1/600 000, 1/100 000 ou autre ; configurable (I-01).
3. Relation entre tirage, million de kills/victoires et quête garantie (I-02, I-04).
4. Mapping royaume ↔ élément ↔ personnage (BIBLE §2.4), dont le cas Thaloria et le royaume sans sceau (I-15).
5. Nature de Luna (I-14) et de Legend/Auren (I-16).
6. Langue de l'UI et formes exactes des répliques (I-07, I-08, I-09, I-10, I-11).
7. Emplacement des secrets dans un dépôt public (I-05).
8. Originalité et contenu de la cinématique/bande-son (I-12) ; caractère non pay-to-win de la rareté (I-13).
