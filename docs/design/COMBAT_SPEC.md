# Spécification combat et mouvement — Battle Legends

Statut : **PROPOSITION** (issue #4, sprint S0). Aucune valeur de ce document n'est validée par le propriétaire. Toutes les valeurs proposées doivent être exposées comme paramètres (`@export` ou `Resource` par combattant, cf. #7/#10) et non codées en dur.

- Scène de référence : `scenes/arena_3d.tscn` (la scène 2D `scenes/arena.tscn` n'est qu'une référence historique).
- Unités : mètres (m), secondes (s), **frames à 60 Hz** (`physics_ticks_per_second` = 60, valeur par défaut, vérifiée par `tools/test_spec_contract.gd`). 1 f = 16,7 ms.
- Convention : l'origine d'un combattant est à ses **pieds** (capsule `r = 0,5`, `h = 2,0`, décalée de +1,0 en Y).
- Issues consommatrices : #5 (mouvement/plateformes), #6 (entrées tactiles), #8 (normaux/combos), #9 (garde/parade), #10 (spéciaux), #14 (modes).

---

## 1. Audit de l'existant (main, commit `50d0b4b`)

### 1.1 Mouvement (`scripts/fighter_3d.gd`)

| Paramètre | Frost | Cinder (Bot) | Remarque |
|---|---|---|---|
| `move_speed` | 7,0 m/s | 4,4 m/s | vitesse appliquée instantanément (aucune accélération) |
| `jump_speed` | 11,0 m/s | 11,0 m/s | saut uniquement si `is_on_floor()` |
| `gravity` | 26,0 m/s² | 26,0 m/s² | identique en montée et en descente, pas de vitesse de chute max |
| Hauteur de saut max `v²/2g` | **2,327 m** | 2,327 m | pic mesuré en headless : +2,37 m depuis le sol (OK) |
| Temps de montée `v/g` | 0,423 s (25 f) | idem | temps de vol sol→sol : 0,846 s (51 f) |
| Portée horizontale d'un saut sol→sol | 5,92 m | 3,72 m | |
| Double saut / coyote / buffer / descente volontaire | absents | absents | `jump_requested` est effacé à chaque frame : une pression en l'air est perdue |
| Réinitialisation hors-zone | `y < -8` → respawn | idem | provisoire, à remplacer par les règles de mode (§10) |

### 1.2 Plateformes (`scenes/arena_3d.tscn`, `scripts/one_way_platform.gd`)

Le mesh et la `BoxShape3D` font 1×1×1 ; **les dimensions viennent de l'échelle non uniforme du nœud**. Bornes calculées (surface supérieure = `y + scale.y / 2`) :

| Plateforme | Position | Échelle | X min / X max | Dessus | Dessous | Type |
|---|---|---|---|---|---|---|
| MainPlatform | (0, 0, 0) | (18, 1, 4) | −9,0 / +9,0 | **0,50** | −0,50 | pleine |
| LeftPlatform | (−5,5, 1,8, 0) | (3, 0,4, 2) | −7,0 / −4,0 | **2,00** | 1,60 | traversable |
| RightPlatform | (5,5, 1,8, 0) | (3, 0,4, 2) | +4,0 / +7,0 | **2,00** | 1,60 | traversable |
| UpperPlatform | (0, 3, 0) | (4, 0,5, 2) | −2,0 / +2,0 | **3,25** | 2,75 | traversable |
| Champignons (×2) | (±9,8, −0,9, 0) | — | ±9,2 / ±10,4 | −0,21 | — | rebond 14,5 m/s, délai 0,8 s |

Règle traversable actuelle : collision **désactivée** pour un combattant si `pieds < dessus − 0,08` **ou** `velocity.y > 0,1`. Les plateformes précèdent les combattants dans l'arbre, donc l'exception est mise à jour avant `move_and_slide()` du même tick.

Accessibilité (saut simple, 2,327 m, marge 0,1 m) :

| Depuis → vers | Dénivelé | Marge | Accessible ? |
|---|---|---|---|
| Sol (0,50) → Left/Right (2,00) | 1,50 m | 0,83 m | oui |
| Sol (0,50) → Upper (3,25) | 2,75 m | −0,42 m | **non** |
| Left/Right (2,00) → Upper (3,25) | 1,25 m | 1,08 m | oui (écart horizontal 2,0 m, portée 4,98 m) |
| Champignon (−0,21) → pic | +4,04 m (pic 3,83) | — | revient au-dessus du sol |

Conséquence : l'Upper n'est atteignable qu'en passant par une plateforme latérale (l'IA le fait déjà via `ai_step_platform`). Avec le double saut proposé (§3), il devient accessible depuis le sol.

**Écart mesuré (bord de plateforme traversable)** — sonde headless : un combattant immobile posé au-delà du bord de LeftPlatform s'enfonce (`0,5 − √(0,25 − d²)`) puis tombe :

| Dépassement du bord `d` | 0,00 | 0,10 | 0,20 | 0,30 |
|---|---|---|---|---|
| Y pieds | 2,000 | 1,990 | 1,959 | chute au sol |

L'enfoncement atteint 0,08 m pour `d ≈ 0,27 m` ; la plateforme désactive alors la collision (`pieds < dessus − 0,08`) et le combattant **traverse**. C'est une cause plausible de « chute injustifiée » (#5). Sur le sol plein, la limite est la pente max (45°) → `d ≈ 0,35 m`.

### 1.3 Combat (`scripts/fighter_3d.gd`)

| Élément | Frost | Cinder | Équivalent frames |
|---|---|---|---|
| Attaque X : délai avant impact (`attack_windup`) | 0,14 s | 0,14 s | impact au **9e** tick, 1 seule frame active |
| Durée de pose `Attack` (bloque une nouvelle attaque) | 0,40 s | 0,40 s | 24 f |
| Cooldown (`attack_interval`) | 0,65 s | 0,90 s | 39 f / 54 f |
| Dégâts (`attack_damage`) | 12 | 9 | — |
| Portée (test de distance, pas de hitbox) | `|dx| ≤ 1,7`, `|dy| ≤ 0,9`, derrière ≤ 0,15 | idem | distance entre pieds |
| IA : distance de déclenchement | — | `|dx| ≤ 1,5`, `|dy| ≤ 0,9` | |
| Stun victime | 0,35 s | 0,35 s | 21 f ; l'attaque en préparation de la victime est annulée |
| Recul victime | 3,0 m/s, amorti 18 m/s² | idem | ≈ 10 f, ≈ 0,25 m |
| PV | 100 | 100 | |
| DPS théorique max | 18,5 PV/s | 10 PV/s | KO en 9 coups ≥ **5,3 s** (Frost) / 12 coups ≥ 10,0 s (Cinder) |
| B / Y | poses visuelles uniquement (`Block` 0,5 s, `Parry` 0,4 s) | — | aucune garde, parade, spécial |

Avantage de frame actuel sur coup réussi : l'attaquant est libre à 39 f, la victime à 9 + 21 = 30 f → **−9 f** pour l'attaquant : aucun combo possible, mais la manche dure ~5 s, bien trop court.

### 1.4 Entrées (`scripts/arena_3d.gd`)

- Boutons `Button` ◀ ▶ SAUT X ; pas de joystick analogique, pas de B/Y tactiles.
- SAUT et X sont connectés au signal `pressed`, émis **au relâchement** avec le mode d'action par défaut de `BaseButton` → latence tactile égale à la durée d'appui.
- Les `Control` reposent sur l'émulation souris du premier contact : la simultanéité de plusieurs doigts n'est **pas garantie** (à confirmer sur appareil réel, #6).
- Perte de focus / pause : `move_input` et `jump_requested` sont remis à zéro (OK) ; rien pour B maintenu (inexistant).

### 1.5 Référence 2D (`scripts/arena.gd`) — intentions de gameplay

Saut 950 px/s, gravité 1500 px/s² (hauteur 301 px), vitesse 330 px/s, tolérance plateforme 5 px. X : 7 dégâts, portée 110 px, cooldown 0,17 s. Y : parade 0,32 s ; si le bot frappe pendant la parade → bot étourdi 1,5 s et fenêtre combo 1,5 s ; 4 X pendant ce stun → 28 dégâts « PERFECT PUNISH ». B maintenu → aucun dégât. Bot : 8 dégâts, cooldown 0,9 s. Ces mécaniques sont reprises ci-dessous, mais B devient garde **et** parade (Y passe aux spéciaux).

---

## 2. Contrôles cibles

| Entrée | Action | Détail |
|---|---|---|
| Joystick analogique (gauche) | déplacement, direction des attaques | zone morte radiale **0,20** ; vitesse = `move_speed × ((|x| − 0,20) / 0,80)`, saturée à 1 ; seuil « direction franche » pour haut/bas/côté : **0,55** sur l'axe, avec dominance (axe > 1,2 × autre axe) |
| A | saut / double saut | sur pression (pas au relâchement) ; bas + A sur traversable = descente (§3.4) |
| X | attaque normale | X, X-X-X, haut+X, bas+X, X aérien (§6) |
| Y | spécial directionnel | Y, côté+Y, haut+Y, bas+Y (§9) |
| B | garde (maintien) / parade (timing) | §8 |
| Clavier (debug PC) | ← → / Q D, Espace/A, X, Y, B | conservé pour les tests |

Exigences d'entrée (à implémenter dans #6) :
- Tous les boutons agissent **sur pression** (`button_down` ou `InputEventScreenTouch` direct), jamais au relâchement.
- Multitouch réel : joystick + A + X simultanés, B maintenu pendant le déplacement. Gestion par index de doigt.
- À la perte de focus / pause / suspension : relâcher joystick, B, buffers. Aucune action ne doit rester « collée ».
- Latence cible entrée → changement d'état : **≤ 1 frame** de jeu (hors latence matérielle).
- Remappage et mode gaucher (miroir de la disposition) : configurables, hors champ de ce document.

---

## 3. Mouvement et plateformes (prioritaire — prêt pour #5)

Toutes les valeurs sont des **PROPOSITIONS** paramétrables.

### 3.1 Tableau de paramètres

| Paramètre | Valeur actuelle | Valeur proposée Frost | Valeur proposée Cinder | Justification |
|---|---|---|---|---|
| Vitesse max sol | 7,0 m/s | 7,0 m/s | 5,6 m/s | Cinder lent mais pas injouable (4,4 actuel = IA) |
| Accélération sol | instantanée | 70 m/s² (≈ 6 f jusqu'au max) | 50 m/s² | inertie lisible, réactivité conservée |
| Décélération sol | instantanée | 90 m/s² | 70 m/s² | |
| Contrôle aérien | 100 % | 80 % de l'accélération sol | 70 % | |
| `jump_speed` (1er saut) | 11,0 m/s | 11,0 m/s | 10,5 m/s | 2,33 m / 2,12 m de haut |
| `gravity` montée | 26,0 m/s² | 26,0 m/s² | 26,0 m/s² | inchangé pour ne pas casser l'accessibilité |
| Multiplicateur gravité en descente | 1,0 | 1,0 (option 1,3) | 1,0 | à tester ; >1 raccourcit les sauts |
| Saut court (relâchement A pendant la montée) | absent | `velocity.y ×= k` (k ajusté par #5, ≈ 0,4–0,5) | idem | **cible validée : ≈ 0,6 m** |
| Vitesse de chute max | aucune | 16 m/s | 17 m/s | ≤ 0,27 m/tick, très inférieur à l'épaisseur min. des plateformes (0,40 m) |
| Sauts aériens | 0 | **1** | 1 | double saut |
| `double_jump_speed` | — | 9,5 m/s (1,74 m) | 9,0 m/s (1,56 m) | |
| Coyote time | 0 f | **6 f** (0,10 s) | 6 f | |
| Jump buffer | 0 f (perdu) | **6 f** (0,10 s) | 6 f | |
| Tolérance d'atterrissage traversable | 0,08 m fixe | `max(0,10 ; |vy|·dt + 0,02)` | idem | évite de rater un atterrissage à grande vitesse |
| Seuil « montée » traversable | `vy > 0,1` | inchangé | | |
| Tolérance de bord (appui) | ≈ 0,27 m traversable / 0,35 m plein (involontaire) | **0,25 m** sur tous les supports, sans enfoncement | | §3.5 |
| Durée descente volontaire | — | 12 f ou jusqu'à `pieds < dessus − 0,30 m` | | §3.4 |
| Rebond champignon | 14,5 m/s, délai 0,8 s | inchangé ; restaure le saut aérien | | récupération |
| Hors-zone | `y < −8` → respawn | selon mode (§10, implémenté #14 : `docs/design/MODES.md` §4) | | |

Hauteurs résultantes (Frost, valeurs proposées) : saut simple 2,33 m ; double saut au sommet 2,33 + 1,74 = **4,07 m** ; saut court ≈ 0,58 m (relâché au 1er tick, k = 0,5) ; **cible validée 2026-12-12 : ≈ 0,6 m ± 0,1**, le multiplicateur k est réglé par #5 pour l'atteindre sur la chaîne d'entrée réelle.

### 3.2 Hauteur de saut vs plateformes (invariant à préserver)

| Trajet | Dénivelé | Saut simple (2,33) | Double saut (4,07) |
|---|---|---|---|
| Sol → Left/Right | 1,50 | oui (+0,83) | oui |
| Sol → Upper | 2,75 | **non** (−0,42) | oui (+1,32) |
| Left/Right → Upper | 1,25 | oui (+1,08) | oui |

Règle de level design proposée : tout dénivelé entre surfaces adjacentes ≤ **hauteur de saut simple − 0,30 m** pour les chemins « principaux », ou ≤ hauteur double saut − 0,50 m pour les chemins « avancés ». Vérifié automatiquement (simple saut) par `tools/test_spec_contract.gd`.

### 3.3 Saut, coyote time, buffer, double saut

- **Saut au sol** : si A pressé (ou présent dans le buffer) et (au sol **ou** coyote actif) → `vy = jump_speed`, coyote et buffer consommés, `air_jumps` = max.
- **Coyote** : démarre quand le combattant quitte un support **sans avoir sauté** (marche hors bord, plateforme qui se dérobe). Durée 6 f. Ne s'applique pas après une descente volontaire (§3.4) ni pendant hitstun.
- **Buffer** : une pression A en l'air est mémorisée 6 f ; si le combattant atterrit dans ce délai, il saute à l'atterrissage. Priorité : si un saut aérien est disponible **et** qu'aucun atterrissage n'est prévu dans le buffer, le double saut est consommé immédiatement (pas de délai artificiel). PROPOSITION : on privilégie le double saut immédiat ; le buffer ne sert que si `air_jumps == 0`.
- **Double saut** : en l'air, A → `vy = double_jump_speed` (remplace la vitesse verticale, même en chute), `air_jumps -= 1`. Réinitialisé à l'atterrissage, au rebond champignon, et (mode Smash) après avoir été touché.
- Saut interdit pendant : stun, hitstun, garde brisée, KO, recovery d'attaque au sol (sauf annulation autorisée, §6).

### 3.4 Plateformes traversables

1. **Montée** : collision ignorée tant que `vy > 0,1` ou `pieds < dessus − tolérance`.
2. **Atterrissage** : collision active si `vy ≤ 0,1` et `pieds ≥ dessus − tolérance` (tolérance dynamique §3.1).
3. **Descente volontaire** : bas (axe Y ≤ −0,55) **+ A** sur une traversable → collision ignorée pour ce combattant pendant 12 f ou jusqu'à `pieds < dessus − 0,30` ; ne consomme pas le saut aérien. Sur la plateforme pleine, bas + A = saut normal. PROPOSITION alternative configurable : bas maintenu 10 f sans A.
4. Chaque plateforme gère les exceptions **par combattant** (déjà le cas), jamais en désactivant globalement la forme.
5. L'ordre de mise à jour plateforme → combattant doit être garanti (actuellement implicite par l'ordre de l'arbre). Recommandation #5 : centraliser la décision dans le combattant ou utiliser `process_physics_priority`.

### 3.5 Bords

- Exigence : un combattant immobile dont le centre dépasse le bord de **≤ 0,25 m** reste supporté, **sans enfoncement** visible (> 0,02 m) ; au-delà de 0,35 m il tombe.
- Piste #5 : forme de pieds plate (cylindre ou boîte basse sous la capsule) ou `floor_snap_length` + calcul de la tolérance traversable sur la base du point de contact plutôt que de `global_position.y`.
- Aucune chute dans le vide sans entrée joueur depuis une position initialement supportée (test MOV-12).

### 3.6 États de locomotion

`Idle`, `Run`, `Jump` (vy > 0), `DoubleJump`, `Fall` (vy ≤ 0), `Land` (4 f, annulable par saut/attaque), `DropThrough`. Les animations existantes (`Idle`, `Run`, `Jump`, `Fall`) restent valides ; `DoubleJump` peut réutiliser `Jump`.

---

## 4. États du combattant et transitions

| État | Entrée | Sortie | Peut bouger | Peut attaquer | Peut garder | Hurtbox |
|---|---|---|---|---|---|---|
| Neutral (Idle/Run/Air) | défaut | action | oui | oui | oui (sol) | active |
| Attack-Startup | X/Y | fin startup | non (sol) / dérive (air) | non | non | active |
| Attack-Active | — | fin active | idem | non | non | active |
| Attack-Recovery | — | fin recovery / annulation combo | non | annulation combo seulement | non | active |
| Guard | B maintenu (sol) | B relâché / jauge vide | non | non | — | active (bloque) |
| Parry-Window | pression B | 6 f écoulées → Guard | non | non | — | active (parade) |
| Blockstun | coup gardé | timer | non | non | oui (reste en garde) | active |
| Hitstun | coup reçu | timer | non (DI ±10 % en Smash) | non | non | active |
| Parry-Stunned | coup paré par l'adversaire | timer 45 f | non | non | non | active |
| Guard-Broken | jauge de garde à 0 | 60 f | non | non | non | active |
| Launched/Tumble | knockback ≥ seuil (Smash) | atterrissage / tech | DI | non | non | active |
| Landing-Lag | atterrissage pendant attaque aérienne | timer | non | non | non | active |
| Respawn-Invulnérable | respawn | 90 f ou action | oui | oui | oui | **inactive** |
| KO | PV = 0 / sortie de zone | fin de manche | non | non | non | inactive |

Transitions interdites : Hitstun → Guard ; Guard → Attack sans relâcher B (sauf Perfect Punish, §8.3) ; KO → tout état. Un seul état d'action à la fois ; les timers sont en **frames entières** (compteurs entiers, pas de soustraction flottante de `delta`).

---

## 5. Hitbox / hurtbox

- **Hurtbox** : `Area3D` sur couche dédiée, capsule r 0,45, h 1,9, centrée à +0,95 (légèrement plus petite que le corps physique). Variante accroupie / aérienne non nécessaire en S2.
- **Hitbox** : `Area3D` par coup, active uniquement pendant les frames actives, position relative au `facing`. Une cible ne peut être touchée **qu'une fois par activation** (registre de cibles touchées réinitialisé à chaque coup).
- Couches PROPOSÉES : 1 = monde, 2 = corps combattants, 3 = hurtbox, 4 = hitbox.
- Hauteur prise en compte (correctif #8) : une hitbox ne touche que si elle chevauche réellement la hurtbox en X **et** Y.
- Priorité (deux hitboxes actives le même tick) : échange de coups (les deux touchent) ; pas de « clash » en S2.
- Résolution le même tick que l'activation ; hitstop appliqué aux deux combattants (§7).

Boîtes proposées (relatives aux pieds, `x` dans le sens du `facing`) :

| Coup | Centre (x, y) | Taille (l × h) | Portée effective depuis le centre |
|---|---|---|---|
| X1 | (0,85 ; 1,2) | 0,9 × 0,6 | 1,30 m |
| X2 | (0,9 ; 1,1) | 1,0 × 0,7 | 1,40 m |
| X3 | (1,0 ; 1,0) | 1,2 × 0,9 | 1,60 m |
| Haut+X | (0,4 ; 2,1) | 1,0 × 1,0 | anti-aérien |
| Bas+X | (0,9 ; 0,25) | 1,2 × 0,5 | coup bas |
| X aérien | (0,6 ; 0,6) | 1,1 × 0,9 | sous/devant |

Valeur actuelle : test de distance `|dx| ≤ 1,7`, `|dy| ≤ 0,9`, pas de hitbox.

---

## 6. Attaques normales et combos (#8)

Frames à 60 Hz. **Avantage** = (hitstun ou blockstun) − (frames actives restantes après la 1re active + recovery). Valeurs Frost ; Cinder = startup ×1,3 (arrondi sup.), recovery ×1,2, dégâts ×1,35, hitstun +2 f.

| Coup | Startup | Active | Recovery | Dégâts | Hitstun | Blockstun | Av. hit | Av. garde | Annulable vers |
|---|---|---|---|---|---|---|---|---|---|
| X1 | 6 | 3 | 12 | 5 | 16 | 10 | +2 | −4 | X2 (sur hit/garde) |
| X2 | 7 | 3 | 14 | 6 | 18 | 11 | +2 | −5 | X3 |
| X3 (finisher) | 10 | 4 | 22 | 9 | 26 + éjection | 13 | +1 | −12 | — |
| Haut+X | 8 | 5 | 18 | 7 | 20 | 10 | −2 | −12 | — |
| Bas+X | 9 | 4 | 20 | 6 | 22 | 12 | −1 | −11 | — |
| X aérien | 6 | 6 | 10 (+6 landing lag) | 6 | 16 | 9 | variable | variable | — |

- **Fenêtre d'annulation** : X suivant accepté pendant les **10 premières frames de recovery**, uniquement si le coup précédent a touché ou été gardé. Buffer d'entrée X : 6 f.
- **Valeur actuelle** : un seul coup (startup 9 f, active 1 f, verrou 39 f, 12 dégâts, stun 21 f).
- Combo X-X-X complet Frost : 20 dégâts (garanti sur hit). Cinder : 27.
- **Anti-infini** : après X3, la cible ne peut pas être reprise dans une chaîne au sol avant d'avoir eu ≥ 10 f actionnables ; *hitstun decay* : chaque coup consécutif sans retour au neutre réduit le hitstun de 2 f (min. 8 f).
- Recul (hit) : 2,0 m/s (X1, X2), 4,0 m/s (X3) en Survival ; en Smash voir §10.2. Valeur actuelle : 3,0 m/s.
- Direction : le `facing` est verrouillé de startup à fin d'active.

---

## 7. Dégâts, stun, hitstop, feedback

| Paramètre | Actuel | Proposé |
|---|---|---|
| Hitstop (gel des deux combattants) | 0 | 4 f (normaux), 6 f (X3/spéciaux), 8 f (parade réussie) |
| Hitstun | 21 f fixe | par coup (§6) |
| Stun max cumulé | illimité | 90 f par fenêtre glissante de 3 s (hors Parry-Stunned) |
| Feedback | pose `Hit` | flash 2 f, particules, vibration Android 20 ms (option), son |

---

## 8. Garde, parade, Perfect Punish (#9)

### 8.1 Garde (B maintenu)

| Paramètre | Proposé |
|---|---|
| Activation | 2 f après pression B, au sol uniquement |
| Dégâts subis en garde | 0 (normaux), 15 % (spéciaux) |
| Jauge de garde | 100 ; coût = dégâts du coup × 3 ; regen 20/s après 45 f sans coup gardé |
| Garde brisée | jauge = 0 → Guard-Broken 60 f |
| Déplacement en garde | 0 |
| Relâchement | retour Neutral en 4 f |

### 8.2 Parade (B au timing)

- Les **6 premières frames** de garde après une pression B sont la Parry-Window. Un coup dont la première frame active tombe dans cette fenêtre est **paré** : 0 dégât, hitstop 8 f, attaquant en Parry-Stunned **45 f**.
- **Anti-spam** : une nouvelle fenêtre de parade n'est accordée que si B a été relâché ≥ 20 f ; sinon la pression donne une garde simple. Parade ratée (aucun coup reçu) : aucune pénalité supplémentaire au-delà de la garde.
- Projectiles : parables (renvoi : PROPOSITION non incluse en S2).

### 8.3 Perfect Punish

- Fenêtre : la durée du Parry-Stunned de l'adversaire (45 f).
- Combo X-X-X-X (4 X) dont tous les coups touchent : le 4e coup inflige **×1,5** et éjecte, mettant fin au stun. Dégâts totaux plafonnés à **25 PV** (Survival) / 30 % (Smash).
- Immunité : la victime ne peut plus être mise en Parry-Stunned pendant **3 s** après un Perfect Punish.
- Valeur de référence 2D : stun 1,5 s, 4 X → 28 dégâts.

---

## 9. Spéciaux Y (#10)

Ressource PROPOSÉE : cooldown individuel par spécial (pas de jauge en S2). Option configurable : jauge d'Éther 0–100 (+5 par coup donné, +3 par coup reçu).

| Spécial | Frost (agile/contrôle) | Cinder (lent/puissant) |
|---|---|---|
| Y neutre | Éclat de givre : projectile, startup 14, dégâts 6, ralentit 20 % pendant 90 f, CD 2,0 s | Braise lancée : projectile en cloche, startup 18, dégâts 9, CD 2,5 s |
| Côté+Y | Glissade de glace : dash 4 m, startup 8, dégâts 7, CD 3,0 s | Charge du marteau : startup 16, dégâts 12, armure 1 coup, CD 4,0 s |
| Haut+Y | Ascension cristalline : +3,5 m, dégâts 5, utilisable 1×/vol, CD 0 (récupération) | Éruption : +3,0 m, dégâts 8, 1×/vol |
| Bas+Y | Mur de glace : bloque projectiles 120 f, CD 6,0 s | Frappe sismique : onde au sol ±2,5 m, dégâts 10, CD 5,0 s |

Contraintes : aucun spécial ne doit permettre une boucle infinie (spécial → hitstun ≥ CD impossible) ; les effets de statut ne se cumulent pas.

---

## 10. Modes (#14)

> **Implémentation #14** : `docs/design/MODES.md` (ressource `MatchRules`, préréglages `data/modes/*.tres`, formule de knockback généralisée, règles de chute, écran de sélection). Minuterie et manches au meilleur des 3 non implémentées.

### 10.1 Survival (PV)

- 100 PV, manche au meilleur des 3, minuterie 99 s ; à expiration, victoire au % de PV restant (égalité → manche nulle).
- Sortie de zone : respawn au point de départ, **−15 PV**, 90 f d'invulnérabilité. Valeur actuelle : respawn sans pénalité si `y < −8`.
- Knockback faible et fixe (§6).

### 10.2 Smash (éjection)

- Pourcentage 0–999 %, 3 vies, minuterie 180 s.
- Vitesse d'éjection : `v = base + croissance × (pct / 100) × (100 / poids)` ; X3 Frost : base 4 m/s, croissance 9 m/s ; poids Frost 95, Cinder 115.
- Zones d'éjection PROPOSÉES : x ±14 m, y > +12 m, y < −6 m.
- KO = sortie de zone ; respawn plateforme haute + 90 f d'invulnérabilité.
- Presets compétitifs : champignons désactivables, aucun aléa.

---

## 11. Critères d'équilibrage mesurables

| ID | Critère | Cible | Mesure |
|---|---|---|---|
| BAL-01 | Durée moyenne d'une manche Survival, IA miroir | 45–75 s | 50 simulations headless |
| BAL-02 | DPS soutenu max sur 10 s contre cible passive (chaîne optimale + repositionnement après éjection, sans PP) | Frost ≤ 13 PV/s, Cinder ≤ 14 PV/s | headless (réf. calcul : X-X-X annulé = 55 f pour 20 PV, + ≈ 40 f de repositionnement → 12,6 PV/s) |
| BAL-03 | Temps minimal de KO (100 PV, cible passive, sans PP) | ≥ 7,5 s | headless |
| BAL-04 | Dégâts max d'un combo garanti | ≤ 30 PV (hors PP), PP ≤ 25 | headless |
| BAL-05 | Aucune boucle infinie | aucune séquence > 4 coups sans ≥ 10 f actionnables | headless |
| BAL-06 | Avantage de frame | sur hit ∈ [−2 ; +3] ; sur garde ∈ [−12 ; −2] pour tous les normaux | tableau + headless |
| BAL-07 | Winrate Frost vs Cinder, IA identique | 45–55 % | 200 simulations |
| BAL-08 | Temps de bris de garde sous spam X continu | ≥ 4 s | headless |
| BAL-09 | Smash : % de KO par X3 au centre | 110–160 % | headless |
| BAL-10 | Latence tactile action | ≤ 1 frame de jeu + latence matérielle | appareil réel |

Référence actuelle : KO minimal 5,3 s (Frost), avantage sur hit −9 f → BAL-03 et BAL-06 non respectés aujourd'hui (attendu : pré-S2).

---

## 12. Décisions du propriétaire

### Validées le 2026-12-12 (font référence)

- **Y = attaque spéciale** ; **B = garde maintenue et parade au timing** (le « parry (Y) » de la référence 2D est historique).
- **La plateforme supérieure (UpperPlatform) doit être accessible depuis le sol grâce au double saut** : invariant à tester en headless (#5). Avec les valeurs proposées (§3.1), 4,07 m disponibles pour un dénivelé de 2,75 m.
- **Saut court ≈ 0,6 m** (A relâché pendant la montée), tolérance ± 0,1 m (MOV-15).
- Legend : voie garantie par la quête + tirage 1/100 000 configurable par victoire éligible en possibilité supplémentaire ; la voie « million de kills » est **définitivement abandonnée** (hors périmètre de ce document, voir #18/#19).

### En attente

1. ~~Y spécial / parade sur B~~ — validé ci-dessus.
2. Descente volontaire : bas + A (proposé) ou bas maintenu.
3. Gravité de descente > montée (1,3) : oui/non après playtest.
4. Pénalité de sortie de zone en Survival (−15 PV).
5. Noms des spéciaux (provisoires, originaux).
6. Jauge d'Éther vs cooldowns seuls.
