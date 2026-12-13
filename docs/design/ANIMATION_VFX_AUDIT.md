# Audit animations, VFX et SFX de combat (#12)

Statut : audit réalisé sur `main` 4a93771 (S2 complet et arène « Elyndor suspendue »), suivi des changements apportés par la branche `codex/s3-issue-12-animations-vfx`.
Toutes les valeurs (angles, durées, couleurs, volumes) sont des **PROPOSITIONS** réglables : constantes en tête de fichier ou propriétés `@export`.

## 1. Existant avant #12

### 1.1 Production des poses

Les deux modèles sont **entièrement procéduraux** et construits par code :
- `scripts/frost_visual.gd` : Frost, une sentinelle de glace ;
- `scripts/bot_visual.gd` : Cinder Warden, qui hérite de Frost et change matériaux, casque, cornes et marteau.

Il n'y a ni maillage importé, ni squelette `Skeleton3D`. Le « rig » est une hiérarchie de `Node3D` : `Rig`, puis `ArmL`, `ArmR`, `LegL` et `LegR`.

Les poses viennent d'un `AnimationPlayer` généré dans `_build_animations()` :
- 9 animations, chacune à 3 clés seulement (début, milieu, fin) ;
- les pistes animent la rotation Z des bras, des jambes et du `Rig`, et la position Y du `Rig`.

La façade (`fighter_3d.gd → update_visual`) choisit l'état selon cet ordre de priorité :
1. KO ;
2. pose d'action du Combat (`action_state`) ;
3. Jump ou Fall, selon le signe de `velocity.y` ;
4. Run ;
5. Idle.

Elle appelle ensuite `play_state()`, avec un fondu de 0,08 s.

| Pose | Existe ? | Production | Écart constaté |
|---|---|---|---|
| Idle | oui | boucle de 1,2 s, léger balancement | correct |
| Run | oui | boucle de 0,65 s, bras et jambes alternés | correct |
| Jump | oui | bras levés, 1,2 s | aucune impulsion au décollage, aucun étirement |
| Fall | oui | bras écartés | **aucun atterrissage** : ni tassement, ni poussière, ni son |
| Attack (X1, X2, X3, Haut, Bas, aérien) | **une seule** pose « Attack » de 0,4 s, bras droit en avant | identique pour les 6 coups et les 2 personnages | **non synchronisée** avec les frames : X1 dure 21 ticks (0,35 s) et X3 de Cinder 43 ticks (0,72 s), mais l'animation fait toujours 0,4 s et frappe à 0,2 s quel que soit le coup. Résultat : la frappe affichée ne correspond pas aux ticks actifs de la hitbox, ce qui gêne la lecture de « qui touche qui ». Pas d'anticipation |
| Spéciaux (Y) | réutilisent Attack ou Parry (`SpecialData.pose`) | idem | non synchronisés ; aucun effet glace ou braise au lancement, hors projectile |
| Block | oui (boucle) | bras croisés devant | aucun bouclier visible, aucun retour au coup gardé |
| Parry | oui, 0,4 s | bras levé | aucun éclat ni flash : parade et garde sont difficiles à distinguer |
| Hit | oui, 0,4 s | buste incliné | recul visuel non orienté ; aucun retour pendant le hitstop |
| KO | oui | bascule du `Rig` | correct, sans son |

Autres effets présents avant #12 :
- `IceEffect` : 5 éclats qui tournent autour de Frost, plus vite en Attack et en Parry. Il est caché chez Cinder ;
- projectiles des spéciaux (`scripts/combat/projectile.gd`) : un maillage simple « crystal » ou « ember ». Ils ne sont pas modifiés par #12.

### 1.2 VFX et SFX

- **Aucune particule** de combat. Les deux `CPUParticles3D` de la scène appartiennent au décor de la forêt.
- **Aucun son**. Le projet n'avait ni bus audio ni `default_bus_layout.tres`.
- Le **hitstop**, géré par le contrat S2 (§3.4), gèle la simulation sans aucun signe visible. L'arrêt ressemble à une saccade plutôt qu'à un impact.
- Aucun tremblement de caméra.

### 1.3 Points d'accroche disponibles (contrat S2, inchangés)

- `combat.hit_resolved(defender, hit)` est émis par le **défenseur**, une fois `hit.result` renseigné : HIT, BLOCKED, PARRIED, ARMORED ou IGNORED. Le `hit` porte les dégâts, la direction, l'attaquant, la source (projectile éventuel), l'attaque, `is_special` et `is_finisher`.
- `combat.special_started` et `combat.defeated`.
- État lisible à chaque tick :
  - `combat.current_attack`, `attack_tick`, `attack_phase()` et `landing_lag_ticks` ;
  - `specials.active` et `specials.elapsed` ;
  - `hitstop_ticks` et `action_state`.

**Aucun signal n'a dû être ajouté** : #12 ne fait qu'écouter. `COMBAT_CONTRACT.md` n'est donc pas modifié.

## 2. Ce que #12 ajoute

### 2.1 Animations procédurales (`scripts/frost_visual.gd`)

Le modèle et ses 9 animations de base ne changent pas. Une **couche procédurale** s'applique par-dessus :

- **Ordre déterministe.** L'`AnimationPlayer` passe en mode `MANUAL` et est avancé dans `_process`. La couche procédurale est appliquée ensuite, ainsi qu'à chaque tick, par `sync_fighter(fighter)` que la façade appelle depuis `update_visual`.
- **Attaques synchronisées sur les frames de l'`AttackData` en cours.** `pose_phase` suit `attack_phase()` :

  | Phase du coup | `pose_phase` | Pose |
  |---|---|---|
  | startup | `windup` | anticipation : bras armé en arrière, buste en retrait |
  | active | `strike` | frappe : bras tendu, fente vers l'avant, étirement au premier tick actif. Uniquement pendant ces ticks |
  | recovery | `recover` | retour progressif à la pose de base |
  | landing lag | `landing` | tassement |

  Chaque coup a sa pose (table `ATTACK_POSES`) :
  - X1 : bras droit ;
  - X2 : bras gauche ;
  - X3 : les deux bras, armé au-dessus de la tête puis frappe en avant, avec fente et tassement ;
  - Haut : frappe vers le ciel ;
  - Bas : balayage bas, accroupi ;
  - aérien : les deux bras.

  Les durées viennent des données (`startup`, `active` et `recovery`) : Cinder, plus lent, arme donc plus longtemps.
- **Spéciaux** : même découpage, à partir de `SpecialData` et de `specials.elapsed`.
- **Squash et stretch** : étirement au décollage (saut, double saut, rebond), tassement à l'atterrissage proportionnel à la vitesse de chute, retour amorti.
- **Recul au coup encaissé** : inclinaison et décalage dans le sens du coup, amortis.
- **Hitstop visible** : le défenseur tremble de ±0,05 m pendant les ticks gelés, puis revient à 0. L'attaquant reste figé dans sa pose de frappe.
- **Garde** : posture abaissée et légèrement reculée, plus le bouclier (VFX).
- **Parade** : flash d'émission cyan et blanc sur tout le modèle pendant 10 ticks. L'émission est active d'avance sur tous les matériaux, ce qui évite toute recompilation de shader en plein combat.
- **KO** : la pose KO existante, plus un tassement.

### 2.2 VFX (`scripts/vfx/combat_vfx.gd`, nœud `CombatVfx` de chaque combattant)

| Évènement | Effet |
|---|---|
| HIT | Étincelle en étoile **orientée** dans le sens du coup. Sa **taille est proportionnelle aux dégâts** (0,5 + 0,08 × dégâts, bornée à [0,6 ; 1,6], agrandie après une première capture où elle était trop discrète). Sa **couleur est celle de l'attaquant** : cyan glacé pour Frost, braise orange pour Cinder. Le joueur voit ainsi qui a touché qui. L'étincelle apparaît du côté de l'attaquant, reste pleine taille pendant le hitstop, puis s'accompagne d'une rafale de particules |
| BLOCKED | Petite étincelle acier neutre et bouclier hexagonal qui s'illumine |
| PARRIED | Anneau qui s'élargit, rafale radiale blanche et flash du modèle |
| ARMORED | Étincelle de braise |
| Spécial | Éclats de glace qui retombent (Frost) ou braises qui montent (Cinder) |
| Atterrissage | Poussière, proportionnelle à la vitesse de chute |
| KO | Poussière |
| X3, finisher, parade | Tremblement de caméra, voir le §2.4 |

### 2.3 SFX (`scripts/audio/sfx_bank.gd`)

Sept sons sont **synthétisés par code** en `AudioStreamWAV` mono 16 bits à 22 050 Hz, avec une graine fixe. Rien n'est téléchargé ni importé.

| Son | Évènement |
|---|---|
| `hit_light` | coup léger |
| `hit_heavy` | X3, finisher, spécial ou dégâts ≥ 9 |
| `guard` | coup gardé |
| `parry` | parade |
| `jump` | saut |
| `land` | atterrissage |
| `ko` | KO |

Réglages de volume :
- crête à −6 dBFS ;
- lecteurs à −6 dB ;
- bus **« SFX »** à −4 dB, déclaré dans `default_bus_layout.tres`, avec un repli à l'exécution.

En headless (tests, CI), le son est choisi et journalisé, mais pas joué : jouer sans sortie audio laisserait des lectures en cours dans l'AudioServer à la fermeture.

### 2.4 Tremblement de caméra (`scripts/vfx/camera_shake.gd`)

- **Déclenchement** : X3 ou finisher qui touche (0,07 m), parade (0,09 m), pendant 10 ticks.
- **Bornes** : amplitude d'au plus 0,12 m, soit moins de 1 % de la hauteur de vue (15 m), et 20 ticks au plus.
- **Ce qui bouge** : seuls `h_offset` et `v_offset` de la caméra. Ils sont restaurés à la fin ; le cadrage de l'arène et sa transformation restent intacts.
- **Désactivation** : par combattant avec `CombatVfx.effects_shake = false`, ou globalement avec le mode « effets réduits ».

### 2.5 Option « effets réduits » et réglage « secousses » (branchés)

```gdscript
CombatVfx.set_reduced_effects(true)   # statique : vaut pour tous les combattants
CombatVfx.is_reduced_effects()        # lecture
```

Effet de l'option :
- tremblement de caméra coupé ;
- particules divisées par deux ;
- budget ramené à 2 émetteurs ;
- tremblement du hitstop réduit de moitié.

La méthode est statique : on peut l'appeler sur la classe (`class_name CombatVfx`), sur le script préchargé ou sur n'importe quel nœud `CombatVfx`.

Branchement réalisé dans `scripts/arena_3d.gd`, `_apply_settings()`, rappelée à chaque `settings_changed` :
- `GameSettings.reduced_effects` appelle `CombatVfx.set_reduced_effects()` ;
- `GameSettings.screen_shake = false` met `effects_shake = false` sur le `CombatVfx` de chaque combattant.

Le liseré de l'arène est reposé quand on revient aux effets complets. Un VFX visible à cet instant ne le garde pas : `CombatVfx` remet le `material_overlay` de ses maillages à `null` à chaque tick.

## 3. Budget mobile (GL Compatibility)

- **Émetteurs** : 2 `CPUParticles3D` par combattant. Un **registre global** limite à **3 le nombre d'émetteurs en émission** dans toute la scène (2 en effets réduits) ; au-delà, le plus ancien est coupé. Chaque rafale compte au plus 6 + dégâts particules, en petits cubes opaques et non éclairés, sans transparence.
- **Maillages animés** : étincelle, anneau et bouclier, cachés au repos. Seul le bouclier est transparent.
- **Liseré** : aucun `material_overlay`, qui reste réservé au liseré de l'arène (`sky_island.gd`). Les nœuds VFX sont cachés au moment où le liseré est posé et ne le reçoivent pas.
- **Mesures** : `tools/measure_arena_render.gd` donne une estimation headless, et `tools/test_combat_vfx.gd` mesure le pic des VFX.

  | | Avant #12 | Après #12 |
  |---|---|---|
  | Appels de dessin au repos (scène complète) | 138 | 138 (VFX cachés : +0) |
  | Pic VFX, toutes les sources visibles à la fois | — | +9 : 2 étincelles, 2 anneaux, 2 boucliers et 3 émetteurs |
  | Nœuds de scène | 175 | 193 (+18), 207 après la fusion de #44 |

## 4. Tests (`tools/test_combat_vfx.gd`)

- **Synchronisation** : pour les 6 coups de Frost et de Cinder et pour un spécial, la pose `strike` (bras complètement tendu) est affichée sur **exactement** les `active` ticks, et seulement eux ; `windup` couvre la startup et `recover` la recovery. Le coup touche pendant les frames actives, et la pose de frappe reste figée pendant le hitstop.
- **Déclenchements par résultat** :
  - HIT : étincelle orientée, couleur de l'attaquant, taille selon les dégâts, son léger ou lourd, recul, tremblement du défenseur seul pendant le hitstop ;
  - BLOCKED : bouclier et son de garde ;
  - PARRIED : anneau, flash, son de parade, tremblement de caméra borné puis restauré ;
  - aussi : tremblement de caméra sur X3, `effects_shake = false`, IGNORED (aucun effet) et KO.
- **Budget** : 3 émetteurs au plus sous charge (le pic atteint exactement 3), 2 en effets réduits avec moitié moins de particules ; aucun VFX visible au repos ; liseré intact dans l'arène.
- **Saut et atterrissage** : sons, poussière, étirement puis tassement, retour à l'échelle 1.
- **Sons** : 7 flux générés, courts, crête modérée, bus SFX présent.
- **Réglages** : `reduced_effects` et `screen_shake` de `GameSettings` atteignent `CombatVfx` par `arena_3d._apply_settings()`.

## 5. Écarts restants et suites proposées

- Les poses restent des **rotations de segments rigides**, sans déformation : c'est voulu, pour ne pas refondre les modèles.
- Pas de traînée d'arme (*trail*) sur les coups : ce serait un appel de dessin transparent de plus, à évaluer sur téléphone.
- Les sons sont des **placeholders synthétiques** (PROPOSITION). Un vrai sound design et un réglage de volume dans le menu restent à faire.
- La lisibilité réelle (taille des étincelles, couleurs, amplitude du tremblement) **doit être validée sur téléphone**. Les captures redroid (Google TV, rendu logiciel) et les tests headless ne valent pas validation sur appareil.
