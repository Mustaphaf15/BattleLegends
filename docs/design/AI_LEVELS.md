# Niveaux de l'IA et métriques — Battle Legends (issue #15)

> Audit préalable : [AI_AUDIT.md](AI_AUDIT.md). Mode entraînement : [AI_TRAINING.md](AI_TRAINING.md).
> Toutes les valeurs sont des **PROPOSITIONS**, réglables dans `data/ai/*.tres` (ressource `AiProfile`, `scripts/ai/ai_profile.gd`).

## 1. Principe d'équité

- **Même kit que le joueur.** Un profil ne règle que la perception et les décisions de l'IA : jamais les dégâts, la vitesse ni les frames. L'IA joue le même personnage (`FighterStats`, `AttackData`, `SpecialData`) et n'émet que des intentions (stick, A, X, Y, B) dans `FighterInput`, sous la source `&"ai"`.
- **Pas de lecture de l'entrée du joueur.** L'IA voit l'état visible de son adversaire avec un retard de `reaction_ticks` (`scripts/ai/ai_perception.gd`).
- **Aléatoire déterministe.** Un `RandomNumberGenerator` est semé par `rng_seed`. À graine égale et entrées égales, les décisions sont identiques (`tools/test_ai.gd`).

## 2. Paramètres et niveaux

| Paramètre | Rôle | Classique (sans profil) | Facile | Normal | Difficile |
|---|---|---|---|---|---|
| `reaction_ticks` | Retard de perception (ticks à 60 Hz) | 12 (200 ms) | 22 (367 ms) | 12 (200 ms) | 9 (150 ms) |
| `guard_chance` | Probabilité de garder une attaque **vue** menaçante | 0 | 0,15 | 0,4 | 0,75 |
| `parry_chance` | Probabilité de tenter une parade calée sur l'impact estimé | 0 | 0 | 0,1 | 0,35 |
| `counter_chance` | Probabilité de riposter après un coup de fin de chaîne gardé | 0 | 0,1 | 0,4 | 0,85 |
| `guard_hold_ticks` | Durée de maintien de la garde | 24 | 18 | 24 | 28 |
| `special_chance` | Probabilité d'un spécial Y adapté, à chaque décision | 0 | 0,05 | 0,15 | 0,3 |
| `aggression` | Probabilité d'aller au contact, à chaque décision | 1 | 0,5 | 0,8 | 0,9 |
| `preferred_distance` | Distance tenue sinon (m) | 0,4 | 2,5 | 1,4 | 1,2 |
| `attack_interval_ticks` | Écart minimum entre deux X | 0 (martèle) | 30 | 20 | 0 |
| `mistake_chance` | Erreur volontaire à chaque décision (X dans le vide ou hésitation) | 0 | 0,25 | 0,15 | 0,02 |
| `hesitation_ticks` | Durée d'une hésitation | 20 | 30 | 20 | 12 |
| `decision_interval_ticks` | Une décision tous les N ticks | 10 | 12 | 10 | 8 |
| `attack_range` | Portée de déclenchement de X | (1,5 ; 0,9) | idem | idem | idem |
| `rng_seed` | Graine | 15 | 1501 | 1502 | 1503 |

Choix des spéciaux (Y), selon la position **vue** :
- **Haut+Y** (anti-aérien) : adversaire au-dessus, à moins de 1,6 m.
- **Côté+Y** (charge ou dash) : entre 1,6 et 3,5 m.
- **Y neutre** (projectile) : au-delà de 3,5 m, quand elle fait déjà face.
- **Bas+Y** : au contact.

Un spécial en recharge n'est jamais tenté.

Remarques :
- 150 ms (Difficile) est un très bon temps de réaction humain, pas un réflexe parfait.
- Contre un X1 (startup de 6 ticks), aucune IA ne peut garder **en réaction**. Elle garde la suite d'une chaîne vue, les spéciaux et les projectiles, et pare ce qui est assez lent pour être vu à temps.
- Une pression « fraîche » de B ouvre toujours la fenêtre de parade de 6 ticks (#9). Une garde décidée au bon moment peut donc parer « par chance ». Les parades réussies incluent ces cas.
- Facile et Normal espacent leurs X (30 et 20 ticks) : ils ne font pas de chaîne X1→X2→X3 complète. Difficile, comme l'IA classique, profite du tampon X.

## 3. Choisir un niveau

Pour un combattant IA, renseigner `ai_profile` avec `data/ai/easy.tres`, `normal.tres` ou `hard.tres`. Par exemple, dans le nœud `Bot` de `scenes/arena_3d.tscn` :

```
[ext_resource type="Resource" path="res://data/ai/normal.tres" id="ai_normal"]
...
[node name="Bot" parent="." instance=ExtResource("2")]
ai_profile = ExtResource("ai_normal")
```

Par code : `bot.ai_profile = load("res://data/ai/hard.tres")`.

`arena_3d.tscn` n'est **pas** modifié par cette PR : le Bot reste « classique », c'est-à-dire le comportement validé en S3. Le niveau par défaut est une **décision ouverte** (§5). Le choix en jeu viendra avec le menu de modes (#14).

## 4. Métriques (`tools/sim_ai_matches.gd`, hors suite)

Commande (depuis la racine, hôte local, 2026-12-13) :

```
timeout 1500 $GODOT_BIN --headless --fixed-fps 60 --path . -s tools/sim_ai_matches.gd -- --matches=20 --levels=classic,easy,normal,hard --seed=1
```

**Contre le joueur scripté simple.** Frost avance, martèle X à portée (probabilité 0,2 par tick), lance parfois son projectile à distance, saute vers une IA en hauteur et ne garde jamais. Sa perception est **instantanée**, ce qui l'avantage. 20 combats par niveau, du point de vue de l'IA (Cinder Warden), 90 s maximum :

| Niveau | Victoires IA | Défaites IA | Nuls | Dégâts infligés (moy.) | Dégâts reçus (moy.) | Durée moy. (s) | Coups gardés | Parades réussies | Spéciaux lancés | Gardes décidées | Parades tentées | Ripostes | Erreurs |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| classique | 20 | 0 | 0 | 100.0 | 72.5 | 9.5 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| easy | 0 | 20 | 0 | 27.3 | 100.0 | 8.5 | 4 | 1 | 4 | 15 | 0 | 1 | 82 |
| normal | 8 | 12 | 0 | 85.7 | 91.8 | 10.9 | 5 | 2 | 11 | 7 | 1 | 1 | 112 |
| hard | 20 | 0 | 0 | 100.0 | 67.3 | 9.4 | 2 | 7 | 14 | 11 | 6 | 2 | 21 |

**IA contre IA (mode `mirror`).** Cinder Warden, au niveau indiqué, affronte Frost au niveau Normal. 10 combats par niveau :

```
... -s tools/sim_ai_matches.gd -- --matches=10 --mode=mirror --opponent=normal --levels=easy,normal,hard --seed=1
```

| Niveau (Cinder) | Victoires | Défaites | Nuls | Dégâts infligés | Dégâts reçus | Durée (s) | Coups gardés | Parades réussies | Spéciaux | Gardes décidées | Parades tentées | Ripostes | Erreurs |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| easy | 0 | 10 | 0 | 51.7 | 100.0 | 13.1 | 2 | 13 | 4 | 19 | 0 | 0 | 57 |
| normal | 3 | 7 | 0 | 62.7 | 94.4 | 11.9 | 0 | 0 | 6 | 1 | 0 | 0 | 59 |
| hard | 10 | 0 | 0 | 100.0 | 57.2 | 10.5 | 11 | 1 | 8 | 12 | 0 | 0 | 9 |

Lecture :
- **Objectif indicatif atteint** (PROPOSITION) : Facile perd nettement contre le joueur scripté (0/20, 27 PV infligés en moyenne), Difficile le bat (20/20) avec moins de dégâts reçus que l'IA classique (67 contre 72,5). Normal est proche de l'équilibre (8/20).
- L'**IA classique** (comportement actuel du Bot) bat 20 fois sur 20 un joueur qui martèle. C'est cohérent avec le retour « je perds plus quand j'attaque » : elle martèle aussi, mais avec un marteau plus lourd.
- En miroir Normal contre Normal, Cinder ne gagne que 3 fois sur 10. Cela concerne l'équilibrage des personnages (BAL-07, 45 à 55 % visés), à mesurer sur 200 combats. Ce point n'est pas propre à l'IA.
- Durées de 9 à 13 s, très en dessous de BAL-01 (45 à 75 s, Survival). Ces combats sont une seule manche à 100 PV sans recul de Smash, et l'IA comme le joueur scripté sont très offensifs.

Limites : un seul joueur scripté, 20 combats par niveau (l'écart-type reste large), arène unique et rendu headless. Ce n'est pas une validation sur téléphone. Les ressentis réels restent à confirmer sur appareil (TEST_MATRIX INP-10, parade en tactile).

## 5. Décisions ouvertes (propriétaire et orchestrateur)

1. **Niveau par défaut du Bot** : **Normal** (scène et écran de sélection #14, PROPOSITION). Le joueur choisit Facile, Normal ou Difficile avant le match ; le choix est enregistré (`MODES.md` §6).
2. Faut-il garder l'IA classique comme niveau « Expert », ou la retirer ?
3. Valeurs des niveaux, en particulier le temps de réaction de Difficile (150 ms) et l'absence de chaînes complètes en Facile et Normal.
