# Contrat de combat S2 — Battle Legends

Statut : **figé pendant S2**. Toute évolution passe par l'orchestrateur.
Rattachement : #8 (partie 1), préalable à #8, #9 et #10.
Références : `docs/design/COMBAT_SPEC.md` §4–§9, `docs/architecture/INPUT_CONTRACT.md`, `docs/architecture/MODULAR_PLAN.md`.

But : permettre aux trois agents gameplay de S2 de travailler **en parallèle** sans modifier les mêmes fichiers. Le contrat fixe les types de données, le **pipeline unique des coups** et les points d'extension. Il ne change aucun comportement existant : une trace déterministe de 1 500 ticks (coups, sauts, garde, spéciaux, redémarrage) est identique avant et après.

## 1. Composants

```
Fighter (CharacterBody3D)   scripts/fighter_3d.gd        façade (orchestrateur)
├── Motor                   scripts/fighter/fighter_motor.gd     #5 (physique)
└── Combat                  scripts/fighter/fighter_combat.gd    #8
    ├── Guard               scripts/fighter/fighter_guard.gd     #9
    └── Specials            scripts/fighter/fighter_specials.gd  #10
```

`Guard` et `Specials` sont livrés en **stubs**. Ils reproduisent le comportement S1 : B maintenu = pose Block, Y = pose provisoire avec `special_started`. Leurs agents remplacent les **corps** des fonctions, jamais les **signatures**.

## 2. Types partagés (`scripts/combat/`, figés)

| Fichier | Rôle |
|---|---|
| `combat_types.gd` | `enum Result { HIT, BLOCKED, PARRIED, ARMORED, IGNORED }`, `TICK_RATE = 60`, hurtbox 0,9 × 1,9 m centrée à +0,95 (spec §5), `seconds_to_ticks()`. |
| `attack_data.gd` (`AttackData`, Resource) | Données d'un coup en **ticks entiers** : startup, active, recovery, landing_lag ; damage, hitstun, blockstun, hitstop, knockback (x orienté par le facing), chip_ratio, is_special, is_projectile ; hitbox_center et hitbox_size (plan XY, depuis les pieds) ; cancel_into et cancel_window. Les `.tres` partagés sont en lecture seule. |
| `hit_info.gd` (`HitInfo`, RefCounted) | Un coup en vol, construit par `HitInfo.from_attack(attack, attaquant, facing, source)`. Champs modifiables par les composants avant la résolution. `defender` est renseigné par `deliver_hit` avant `modify_outgoing`. `combo_index` (rang dans la chaîne, 1 = premier coup) est renseigné par #8 et lu par le Perfect Punish (#9). `result` est fixé par le défenseur. Pour un coup hérité (`receive_hit`), `attacker` vaut `null` : les composants doivent le tester. |
| `hit_geometry.gd` | Détection **déterministe dans le plan XY**, évaluée dans le tick même (pas de retard de chevauchement d'`Area3D`) : `hurtbox(f)`, `attack_hitbox(f, attack, facing)`, `hitbox(origine, facing, centre, taille)`, `overlaps(box, cible)`. La hauteur compte (correctif #8). |

Les projectiles (#10) utilisent `HitGeometry.hitbox(position_du_projectile, …)` et livrent leurs coups par l'attaquant : `attaquant.combat.deliver_hit(cible, hit)`, avec `hit.source = projectile`.

## 3. Pipeline unique des coups

Tout coup passe par **`combat.deliver_hit(cible, hit) -> Result`** côté attaquant : normaux, spéciaux, projectiles, éjections.

1. **Attaquant** `hit.defender = cible`, puis `guard.modify_outgoing(hit)` : par exemple le multiplicateur ×1,5 du Perfect Punish (#9).
2. **Défenseur** `combat.receive_hit_info(hit)` :
   - KO, manche finie ou **intangible** (§9) : `IGNORED`, sans consulter la garde ;
   - sinon `result = guard.resolve_incoming(hit)` (#9 décide garde, parade ou coup ; il peut ajuster `hit`, par exemple `hit.hitstop = 8` sur une parade) ;
   - application par le corps :
     - `HIT` : dégâts, `hitstun` en ticks, pose Hit, annulation du windup ; puis `guard.on_damaged(hit)` et `specials.on_interrupted(hit)`, qui annulent garde et spécial en cours ;
     - `ARMORED` : dégâts, sans hitstun ;
     - `BLOCKED` : dégâts de garde `round(damage × chip_ratio)`, sans hitstun ; le **blockstun** et le recul en garde relèvent de l'état de garde (#9).
       - #9 les gère dans `resolve_incoming` : il garde `blocks_actions()` vrai pendant `hit.blockstun` ticks et maintient la pose Block.
       - Il pousse par `combat.body.motor.apply_recoil(…)`.
       - Il n'utilise **pas** `apply_stun` : un combattant étourdi reçoit une Frame vide, donc B ne serait plus vu ;
     - `PARRIED` et `IGNORED` : rien ;
   - signal `hit_resolved(fighter, hit)` sur le défenseur, avec `hit.result` renseigné.
3. **Attaquant**, selon le résultat :
   - `guard.on_hit_landed(hit)` pour HIT, BLOCKED ou ARMORED (compteur de combo, Perfect Punish) ;
   - `guard.on_parried(hit)` pour PARRIED : l'attaquant entre en Parry-Stunned (#9, via `combat.apply_stun`).
4. **Hitstop** : si le résultat n'est pas IGNORED et que `hit.hitstop > 0`, les **deux** combattants sont gelés (`combat.hitstop_ticks`, plafonné à `MAX_HITSTOP` = 30).
   - Chacun perd exactement ce nombre de **ses propres** ticks.
   - Un **projectile** ne gèle pas son tireur.
   - La façade saute le tick entier : pas de timers, de mouvement ni de consommation d'entrée.
   - Les fronts d'entrée restent mémorisés et s'appliquent au premier tick libre.
5. **Recul** : la façade applique `hit.knockback` au Motor sur HIT, en horizontal par `apply_recoil` et en vertical par `launch`.
   - Un HIT met fin à tout verrou `launch`, donc à un dash en cours.
   - Pendant un `launch` verrouillé, l'orientation (`facing`) ne change pas.

API héritée conservée : `fighter.receive_hit(dégâts, direction)` construit un `HitInfo` S1 (hitstun `stats.hitstun`, recul `direction × stats.recoil_speed`, sans hitstop). `resolve_attack()` (test de distance S1) passe par `deliver_hit`. #8 le remplace par la géométrie.

## 4. Ordre d'un tick (façade, figé)

```
hitstop ? → décrément, update_visual, FIN DU TICK
combat.tick_timers(delta)      cooldown, stun, specials.tick(delta), coup différé
can_act → IA (source &"ai") → input.consume() (Frame vide si !can_act)
combat.apply(intent)           guard.tick(intent) → guard.blocks_actions() ? FIN
                               X pressé et !specials.is_busy() → attaque (#8)
                               Y pressé → specials.try_start(intent) (#10)
motor.tick(intent, delta)
update_visual(delta)
```

## 5. API par composant

| Composant | Méthodes (signatures figées) | Appelé par |
|---|---|---|
| Guard (#9) | `tick(intent)`, `blocks_actions() -> bool`, `is_guarding() -> bool`, `resolve_incoming(hit) -> int`, `modify_outgoing(hit)`, `on_hit_landed(hit)`, `on_parried(hit)`, `on_damaged(hit)`, `reset()` | Combat uniquement |
| Specials (#10) | `try_start(intent) -> bool`, `tick(delta)`, `is_busy() -> bool`, `on_interrupted(hit)`, `reset()` | Combat uniquement |
| Combat (#8) | `deliver_hit(cible, hit) -> int`, `receive_hit_info(hit) -> int`, `apply_stun(ticks, pose)`, `request_pose(pose, durée)`, `hitstop_ticks`, signaux `hit_resolved`, `hit_received`, `health_changed`, `attack_started`, `special_started`, `defeated` | Façade, Guard, Specials |
| Motor (#5, gelé) | `launch(vitesse: Vector2, lock_ticks)` : vitesse imposée, horizontale tenue `lock_ticks` ticks (dash, éjection) ; `apply_recoil(vx)` ; `speed_multiplier()` : la vitesse de course est multipliée à chaque tick par `specials.move_speed_multiplier()` (statuts, par exemple ralenti de #10). `stats` n'est jamais modifié à l'exécution. | Façade, Specials |

**Règles complémentaires (intégration S2)** :
- **Filtrer l'intention** : `guard.tick(intent)` peut neutraliser `intent.move` et l'appui sur JUMP de la Frame du tick, pour rester immobile en garde. Le Motor lit la même Frame juste après.
- **Armure** : `guard.resolve_incoming` renvoie ARMORED quand `combat.specials.has_armor()` est vrai, avant la garde et la parade. Specials décompte le coup absorbé sur `hit_resolved`.
- **Coup final** : le dernier coup qui éjecte une chaîne est marqué `hit.is_finisher` (4e coup du Perfect Punish).

Les composants Guard et Specials accèdent au combattant par `combat.body` et à l'adversaire par `combat.body.opponent`. Ils écrivent l'état commun **uniquement** par l'API du Combat (`apply_stun`, `request_pose`, `deliver_hit`), jamais directement dans `health`.

## 6. Propriété des fichiers pendant S2

| Agent | Issue | Fichiers attribués |
|---|---|---|
| Gameplay A | #8 | `scripts/fighter/fighter_combat.gd` (machine d'états d'action en ticks, X1-X2-X3, haut/bas+X, aérien, annulations, anti-infini, hitstun decay, passage des timers en ticks, D5), `scripts/combat/hit_geometry.gd` (réglages), `data/attacks/**`, `tools/test_attacks*.gd` |
| Gameplay B | #9 | `scripts/fighter/fighter_guard.gd`, `data/guard/**`, `tools/test_guard*.gd` |
| Gameplay C | #10 | `scripts/fighter/fighter_specials.gd`, `scripts/combat/projectile.gd`, `scenes/combat/**`, `data/specials/**`, `tools/test_specials*.gd` |
| Orchestrateur | — | `scripts/fighter_3d.gd` (façade), `scripts/combat/combat_types.gd`, `attack_data.gd`, `hit_info.gd`, `fighter_motor.gd` et ce document |

Règles :
- **Champs de `FighterStats`** : un agent qui en a besoin ajoute ses champs dans un groupe `@export_group` à son nom (#8 « Attacks », #9 « Guard », #10 « Specials »), à la fin du fichier, et les valeurs dans `data/fighters/*.tres`. Ce sont les seuls fichiers partagés ; les conflits y restent triviaux et sont résolus par l'orchestrateur.
- **Visuel** : les poses existantes (`Attack`, `Block`, `Parry`, `Hit`, `KO`) suffisent pour S2. Aucune refonte artistique ; les effets visuels et sonores relèvent de #12.
- **Jusqu'à la fusion de #8** : #9 et #10 testent avec des `AttackData` construits dans leurs tests, sans dépendre des attaques de #8.

## 7. Garanties testées (`tools/test_combat_contract.gd`)

- Guard et Specials existent ; le stub de garde laisse passer tous les coups.
- L'API S1 `receive_hit` est inchangée : dégâts, hitstun, pose, recul et `hit_resolved`.
- Ordre des hooks : modify (attaquant), puis resolve (défenseur), puis landed ou parried (attaquant).
- HIT, BLOCKED (dégâts de garde), PARRIED, ARMORED et IGNORED (KO) produisent les effets décrits au §3.
- Le hitstop gèle les deux combattants ; les entrées mémorisées s'appliquent au premier tick libre.
- La géométrie XY tient compte du facing, de la hauteur et de la portée.
- `launch()` tient la vitesse horizontale contre l'entrée pendant `lock_ticks`.
- `blocks_actions()` refuse X et Y, y compris par l'API héritée `request_attack()` ; Y atteint Specials.
- `apply_stun(ticks, pose)` étourdit en ticks, annule le windup et ne raccourcit jamais un étourdissement plus long.
- Un projectile ne gèle pas son tireur ; le hitstop est plafonné.
- Un HIT met fin au verrou de `launch()` ; un dash arrière ne retourne pas le combattant.

## 8. Extension monde S3 : sauvetage de Luna (#13)

Mécanique d'arène, **hors** des composants du combattant : `scripts/world/luna_rescue.gd`
(nœud `LunaRescue` de `scenes/arena_3d.tscn`, après les combattants dans l'arbre). Aucune
signature de ce contrat ne change. Détail et valeurs : `docs/design/WORLD_AUDIT_S3.md` §3.

- **Signaux** (sur `LunaRescue`, pas sur le combattant) : `rescue_started(fighter)` quand un
  combattant passe sous le seuil de chute et est saisi ; `rescue_finished(fighter)` quand il a
  retrouvé le sol et redevient actif.
- **API publique utilisée**, sans modification : `fighter.match_active` (faux pendant le
  portage et la descente : tout coup reçu est IGNORED, §3, et le combattant n'a pas de
  commande), `fighter.defeated_state`, `combat.apply_stun(1, "Fall")` (annule une attaque en
  cours au déclenchement, sans dégâts), `motor.launch(Vector2.ZERO, 0)` au lâcher.
- **Remontée** par repositionnement (`global_position`, vitesse nulle) le long d'un chemin fixe ;
  le Motor du combattant tourne avant `LunaRescue` à chaque tick, la position portée l'emporte.
- **Arène** (`scripts/arena_3d.gd`) : `setup([player, bot])` au démarrage, `cancel_all()` au KO,
  `reset_match()` dans `restart_match()` avant `reset_fighter()`.
- Le filet de sécurité du Motor (sous y = −8) s'applique quand aucun sauvetage ne reste ; depuis
  #14, il suit la règle du mode (§9, `motor.fall_handler`).
- **#48** : au retour (`rescue_finished`), `combat.set_intangible_ticks(release_intangible_ticks)`
  (30 ticks) : jouable mais intouchable, l'adversaire ne peut plus attendre au point de lâcher.

## 9. Extension S4 : modes de jeu (#14) et intangibilité (#48)

Détail, formules et valeurs : `docs/design/MODES.md`. Aucune signature existante ne change ;
ajouts minimaux et rétrocompatibles (sans mode, comportement d'avant #14).

**Combat (`fighter_combat.gd`)**

| Ajout | Rôle |
|---|---|
| `set_intangible_ticks(n)`, `is_intangible()`, `intangible_ticks` | Intangibilité : tant que > 0, `receive_hit_info` renvoie **IGNORED** (pas de dégâts, de hitstop, de hooks de garde ; `hit_resolved` émis avec IGNORED). Le combattant reste jouable (`can_act()` inchangé). Décomptée en ticks propres dans `tick_timers` (pas pendant le hitstop). Ne raccourcit jamais une intangibilité plus longue. S'arrête dès qu'il lance une attaque ou un spécial. Remise à 0 par `reset()`. |
| `match_rules` (MatchRules ou null), `damage_percent` | Écrits par l'arène. En Smash, les dégâts montent `damage_percent` au lieu de baisser `health` ; sur HIT, `hit.knockback` est remplacé par l'éjection (formule de MODES.md §5.2) **avant** `hit_resolved`, puis `motor.launch(éjection, verrou)` est appelé après. |
| `apply_environment_damage(n)` | Règle de mode : dégâts hors coup (pénalité de chute), sans garde ni hitstun ; KO à 0 PV. |
| `knock_out()` | Règle de mode : KO immédiat (dernière vie perdue en Smash). Émet `defeated`. |

**Motor (`fighter_motor.gd`)** : `fall_handler: Callable` et `FALL_LIMIT_Y = −8`. Sous ce seuil, si
`fall_handler` est valide, il est appelé avec le combattant (il doit le replacer) ; sinon,
réapparition gratuite comme avant.

**Arène** : `MatchController` (`scripts/modes/match_controller.gd`) pose `match_rules` et
`fall_handler` sur les deux combattants, règle Luna (`rescues_per_fighter`,
`release_intangible_ticks`), surveille les zones d'éjection en Smash et gère vies,
réapparition (`set_intangible_ticks(90)`) et KO. Tests : `tools/test_intangible.gd`,
`tools/test_modes_*.gd`.
