# Bible narrative — Battle Legends

> Issue de référence : #3 « [S0][P1] Formaliser la bible narrative et les contrats de cohérence ».
> Règles vérifiables, glossaire et incohérences détectées : [`CONTRATS_COHERENCE.md`](CONTRATS_COHERENCE.md).
> Audit réalisé le 2026-12-11 sur `main` (`50d0b4b`) et les issues #1 à #21.

## 0. Mode d'emploi

Ce document sépare strictement trois niveaux. Tout agent qui écrit un texte, un nom, une couleur ou une scène doit savoir à quel niveau il puise.

| Niveau | Marqueur | Signification | Utilisable en jeu / README ? |
|---|---|---|---|
| Canon approuvé | **[CANON]** | Écrit par le propriétaire dans le dépôt ou dans une issue. Source citée pour chaque élément. | Oui, dans la limite de ce que la source dit. |
| Proposition | **[PROPOSITION]** | Développement ajouté par l'agent narrative. Rien n'est figé : le propriétaire peut tout renommer, modifier ou rejeter. | Non, tant que le propriétaire ne l'a pas validé (sauf texte provisoire explicitement marqué comme tel). |
| Secret / spoiler | **[SECRET]** | Révélations cachées. Section 3 uniquement. | **Jamais** dans l'UI, le README, les notes de version ou les titres de scène publics avant le déblocage correspondant. |

Nuance importante sur le canon : la roadmap qualifie elle-même l'univers (Aetheria, Éther, Cœur des Légendes, les cinq royaumes, Zephyr, Terra, Luna, Legend/Auren, Néant) de **« Canon narratif proposé à formaliser en S0 »** (`docs/production/ROADMAP_CODEX.md`), et `AGENTS.md` précise que « les nouveaux noms […] sont des propositions à valider ». La section 1 distingue donc :

- **[CANON-LIVRÉ]** : présent dans le jeu ou décrit comme livré (code, scènes, README actuel) ;
- **[CANON-NOMMÉ]** : nom ou intention écrit par le propriétaire, mais dont le propriétaire indique lui-même qu'il reste à confirmer.

Les deux relèvent du canon (le propriétaire les a écrits) ; aucun agent ne doit en inventer le contenu au-delà de la source citée.

---

## 1. CANON APPROUVÉ

### 1.1 Identité du jeu

| Élément | Ce que dit la source | Source | Statut |
|---|---|---|---|
| Titre | « Battle Legends » | `README.md`, `scripts/arena.gd` (`"BATTLE LEGENDS"`), `scenes/arena_3d.tscn` (`"BATTLE LEGENDS • FROST"`) | CANON-LIVRÉ |
| Genre | Jeu de combat 2,5D, Android prioritaire, combats 1 contre 1, commandes tactiles | `ROADMAP_CODEX.md` (Vision), README initial `ee9a09d` | CANON-LIVRÉ |
| Ton | « fantasy mystérieux et épique » ; univers original, aucun asset ni nom copié | `ROADMAP_CODEX.md`, `AGENTS.md` (« bible fantasy mystérieuse et épique ») | CANON-NOMMÉ (ton imposé) |
| Univers | Aetheria | `ROADMAP_CODEX.md` | CANON-NOMMÉ |
| Énergie / magie | Éther | `ROADMAP_CODEX.md` | CANON-NOMMÉ |
| Objet / lieu central | Cœur des Légendes | `ROADMAP_CODEX.md` | CANON-NOMMÉ |
| Royaumes | Nivareth, Vulkhar, Aeralis, Thaloria, Elyndor (cinq) | `ROADMAP_CODEX.md` | CANON-NOMMÉ (aucun élément ni description fournis) |
| Antagoniste / force | Néant | `ROADMAP_CODEX.md` | CANON-NOMMÉ (aucune description) |
| Quête | « Quête secrète des Quatre Sceaux » : défis des royaumes, gardiens, sanctuaire, épreuve finale ; déblocage **garanti** de Legend, progression persistante, sans RNG obligatoire | Issue #18, `ROADMAP_CODEX.md` | CANON-NOMMÉ |
| Rareté | « Personnages de différentes raretés » | README initial `ee9a09d` (retiré du README actuel) | CANON-NOMMÉ, à reconfirmer (voir contrats, I-13) |

### 1.2 Personnages

#### Frost — [CANON-LIVRÉ]
- Personnage du joueur dans les deux prototypes (`scripts/arena.gd` « FROST VS BOT », `scenes/arena_3d.tscn` « FROST VS CINDER WARDEN »).
- « Original procedural ice sentinel » : sentinelle de glace (`scripts/frost_visual.gd`, l. 3).
- Visuel : armure bleue, cristaux, couronne de trois cristaux, visière, cristaux dorsaux « qui le rendent reconnaissable en silhouette », éclats de glace (`frost_visual.gd`, `docs/SPRINT-v0.2.md` tâche 03, `README.md`).
- Style : « Frost agile/contrôle » (issue #10). Effets « glace » (issue #12).
- Animations : Idle, Run, Jump, Fall, Attack, Block, Parry, Hit, KO (`README.md`, `frost_visual.gd`).

#### Cinder Warden — [CANON-LIVRÉ]
- Adversaire bot de la scène 3D (`scripts/arena_3d.gd`, `scenes/arena_3d.tscn`).
- « Original copper/charcoal construct, horned helmet and forge hammer » : construct cuivre/charbon, casque à cornes, marteau de forge, noyau ardent (`scripts/bot_visual.gd`, `README.md`).
- Style : « Cinder lent/puissant » (issue #10). Effets « feu » (issue #12).
- Partage le squelette et le vocabulaire d'animation de Frost (`bot_visual.gd`).

#### Zephyr — [CANON-NOMMÉ]
- Personnage à venir, élément **vent** ; moveset et silhouette distincts, fiche lore, pas de personnage dominant (issue #16).

#### Terra — [CANON-NOMMÉ]
- Personnage à venir, élément **terre** ; mêmes exigences que Zephyr (issue #16).

#### Luna — [CANON-NOMMÉ]
- Liée à la forêt : « Forêt enchantée et Luna prototype » ; « sauvetage unique paramétrable, désactivable en compétition ; éviter avantage aléatoire injuste » (issue #13).
- « Sauvetages Luna » (tâche 09, `docs/SPRINT-v0.2.md`).
- Liée à la quête : « Quête secrète des Quatre Sceaux et Luna » (issue #18).
- Sa nature (personnage jouable, esprit, PNJ, mécanique d'arène) n'est **pas** définie.

#### Legend (Auren) — [CANON-LIVRÉ pour le prototype, CANON-NOMMÉ pour le reste]
- « Personnage extrêmement rare » (README initial `ee9a09d`).
- Nom double « Legend/Auren » (`ROADMAP_CODEX.md`) : la relation entre les deux noms n'est pas précisée.
- Déblocage — **[CANON] décision du propriétaire du 2026-12-12** : la quête secrète des Quatre Sceaux débloque Legend **de manière garantie** ; un tirage aléatoire de **1/100 000** (par victoire éligible, valeur configurable) est une **possibilité supplémentaire**, jamais un remplacement de la quête. La voie « 1 000 000 de kills » du README initial est **définitivement abandonnée** (I-02, I-04). La référence 2D historique (`scripts/arena.gd`) conserve son ancien tirage 1/600 000 et ne fait pas référence.
- Présentation : cinématique de 2 minutes / 120 s, bande-son intense **sans voix chantée** (README initial) ; **[CANON] décision du propriétaire du 2026-12-16 : durée ≈ 2 minutes, aucune voix parlée et aucune parole chantée ; des chœurs sans paroles sont permis s'ils servent l'ambiance mystérieuse et épique**, apparition de Legend, **inclinaison de tête à 45°**, message « LEGEND UNLOCKED » (README initial `ee9a09d`) ; « cinématique ~120 s avec Hello Master et audio original ; fallback skip/replay » (issue #19).
- Prototype livré (`scripts/legend_unlock.gd`, `scenes/legend_unlock.tscn`) : fond `#090613`, séquence de textes « LEGEND - THE AWAKENING » → « HELLO, MASTER. » → « THE FINAL BATTLE » → « PERFECT PUNISH » → « LEGEND » → « LEGEND UNLOCKED! », bouton « RETOUR AU COMBAT ».
- « Équilibrage Legend » exigé (issue #19) ; aucune statistique pay-to-win (issue #17).

#### Néant — [CANON-NOMMÉ]
- Nom seul (`ROADMAP_CODEX.md`). Aucune description.

### 1.3 Lieux livrés

#### La forêt magique (arène 3D actuelle) — [CANON-LIVRÉ]
- Arbres, plantes, rochers, cristaux, particules, une lumière magique bleutée, deux champignons rebondissants de récupération aux bords, trois plateformes hautes traversables par dessous (`README.md`, `scripts/forest_arena.gd`, `scripts/mushroom.gd`, `docs/SPRINT-v0.2.md` tâche 05).
- Appelée « forêt magique » (README, SPRINT) et « Forêt enchantée » (issue #13).
- Aucun royaume ne lui est rattaché par le propriétaire.

### 1.4 Palettes relevées dans le jeu — [CANON-LIVRÉ]

| Sujet | Couleurs (hex) | Source |
|---|---|---|
| Frost | armure `#287dba`, sombre `#123e69`, glace lumineuse `#a2f2ff`, pâle `#d0eaff` | `scripts/frost_visual.gd` |
| Cinder Warden | cuivre `#b65e30`, charbon `#252734`, feu `#ff9e46` | `scripts/bot_visual.gd` |
| Forêt magique | écorce `#29383d`, feuillage `#174742`, pierre `#3d4f5c`, fougère `#297557`, cristal `#4c5ccc`, lucioles `#6bcca3`, lumière magique `#73a6ff`, chapeau de champignon `#b2249e`, pied `#a8cca6` | `scripts/forest_arena.gd`, `scripts/mushroom.gd` (convertis depuis `Color(r,g,b)`) |
| Ciel/fond 3D | fond `#091221`, ambiance `#8cb2e6`, soleil `#cce6ff` | `scenes/arena_3d.tscn` |
| Écran Legend | fond `#090613` | `scenes/legend_unlock.tscn` |
| Référence 2D | Frost `#68dfff`/`#a5f0ff`, adversaire `#ec6479`/`#ffb0b8`, plateformes `#9475b5`, fond `#13223c` | `scripts/arena.gd` |

### 1.5 Mécaniques à portée narrative — [CANON-NOMMÉ]
- Contrôles cible — **[CANON] confirmés par le propriétaire le 2026-12-12** : A saut/double saut, X attaque et combos, **Y attaque spéciale**, **B garde maintenue et parade au timing** (`ROADMAP_CODEX.md`, #4). Le « parry (Y) » de la référence 2D est historique.
- « Perfect Punish » : punition après parade parfaite (issue #9 ; `scripts/arena.gd` « PERFECT PUNISH x2! »).
- Modes : Survival = PV, Smash = éjection (`ROADMAP_CODEX.md`, #14).
- Progression : niveaux de maîtrise cosmétiques, victoires éligibles, aucune statistique pay-to-win (issue #17).
- Ambitions hors MVP : 20 personnages, 6 joueurs (`ROADMAP_CODEX.md`, Risques).

---

## 2. PROPOSITION (à valider par le propriétaire)

> Tout ce qui suit est **[PROPOSITION]**. Rien n'est figé. Les noms nouveaux introduits ici sont signalés par *italique* et listés dans `CONTRATS_COHERENCE.md` (§2.3) pour validation. Aucun chiffre de combat : la spécification relève de l'issue #4.

### 2.1 Aetheria

Aetheria est un monde que l'on dit plus ancien que ses cartes. Ses cinq royaumes ne se touchent pas tout à fait : entre eux, la brume, le vide et des routes qui n'existent qu'à certaines heures. Ce qui les relie n'est pas la terre mais l'Éther.

Ton recherché : peu d'explications, beaucoup d'indices. Le joueur comprend Aetheria par les arènes, les silhouettes et quelques phrases, jamais par un long texte d'exposition.

### 2.2 L'Éther

- Courant invisible qui traverse Aetheria. Chaque royaume le « filtre » à sa manière, ce qui donne son élément (givre, braise, souffle, roche, sève-lumière).
- Les combattants n'*utilisent* pas l'Éther comme une réserve : ils s'*accordent* à lui. Un combat est un dialogue entre deux accords.
- Lecture visuelle : l'Éther n'a pas de couleur propre ; il prend la teinte de celui qui le canalise. Il se manifeste par des **particules lentes** et des **lignes fines lumineuses** (cohérent avec les particules et la lumière magique de la forêt livrée).
- Lien gameplay (sans chiffres) : la jauge, les spéciaux Y et les effets élémentaires peuvent être présentés comme de l'Éther canalisé. Décision technique laissée à #4 et #10.

### 2.3 Le Cœur des Légendes (face publique)

- Ce que tout le monde croit savoir : un lieu — ou une chose — où l'Éther des cinq royaumes converge. Les plus grands combattants y laisseraient une empreinte, et c'est ce que l'on appelle une « légende ».
- Usage public possible : nom de la salle des trophées / galerie de maîtrise (#17), sans révéler sa nature réelle (voir §3).
- Ce que l'on ne dit jamais en public : où il se trouve, qui le garde, ce qui le menace.

### 2.4 Les cinq royaumes

Le propriétaire a nommé cinq royaumes sans leur attribuer d'élément. L'association ci-dessous est la plus économique au regard de l'existant (Frost = glace, Cinder Warden = feu/forge, Zephyr = vent, Terra = terre, forêt magique + Luna).

| Royaume | Élément proposé | Ambiance proposée | Champion proposé | Palette proposée |
|---|---|---|---|---|
| Nivareth | Givre / glace | Plateaux blancs silencieux, aurores pâles, cristaux qui gardent la mémoire des sons | Frost | `#0d2a47` nuit glacée, `#123e69`, `#287dba`, `#a2f2ff`, `#d0eaff`, accent `#f4fbff` |
| Vulkhar | Braise / forge | Forges creusées dans la roche, chaleur sourde, enclumes dressées comme des autels | Cinder Warden | `#1a1a22` suie, `#252734`, `#5a2416` braise éteinte, `#b65e30`, `#ff9e46`, accent `#ffd27a` |
| Aeralis | Souffle / vent | Îles suspendues, ponts tendus, carillons, ciel immense et lumière dorée | Zephyr | `#2f4f6a` ciel haut, `#5fa8b8`, `#9fd8cf`, `#e8f1ee`, accent or pâle `#f2d88f` |
| Thaloria | Roche / terre | Canyons, monolithes gravés, racines minérales, poussière ocre dans la lumière | Terra | `#3a2e25`, `#7a5a3a`, `#b89a62`, `#6f8a4a` mousse, accent `#d9c9a3` |
| Elyndor | Sève-lumière (forêt, lune) | Forêt enchantée, lucioles, champignons qui respirent, clarté bleue sous les feuillages | Aucun champion combattant ; terre de Luna | reprise de la forêt livrée : `#174742`, `#297557`, `#4c5ccc`, `#6bcca3`, `#73a6ff`, accent `#b2249e` |

Notes :
- *Alternative à arbitrer* : « Thaloria » peut évoquer la mer à certaines oreilles. Si le propriétaire préfère un royaume des eaux, Terra devrait alors être rattachée à un autre royaume, et un royaume reste sans élément terre.
- Rattacher **l'arène actuelle (forêt magique) à Elyndor** permet de ne rien changer à l'existant.
- **Règle visuelle des décors (décision du 2026-12-13, #11, remplace l'ancienne règle « fond sombre `#091221` pour chaque royaume »)** : chaque royaume a sa palette propre ; le décor reste moins saturé que les combattants ; une bande sombre en haut de l'écran garde l'interface lisible (titre, barres de vie). Une seule couleur d'accent lumineuse par royaume reste la règle. Détail et exemple appliqué (Elyndor suspendue) : `docs/design/ART_DIRECTION_ARENES.md`.

### 2.5 Personnages : royaume → rôle → style de combat (sans chiffres)

| Personnage | Royaume proposé | Épithète proposée | Style de combat (qualitatif) | Silhouette (à respecter) |
|---|---|---|---|---|
| Frost | Nivareth | *La Sentinelle du Givre* | Agile, contrôle (canon #10) : ralentir, figer brièvement, tenir la distance moyenne, punir les erreurs | Couronne de trois cristaux, cristaux dorsaux, visière, épaulières pointues (canon) |
| Cinder Warden | Vulkhar | *Le Gardien de la Forge* | Lent, puissant (canon #10) : coups lourds au marteau, pression, armure ; vulnérable après ses grands coups | Casque massif à cornes, marteau à noyau ardent, carrure large (canon) |
| Zephyr | Aeralis | *Le Souffle Errant* | Mobilité aérienne, repositionnement, poussées et éjections (atout en Smash), fragile au corps à corps prolongé | Lignes longues et flottantes (voile, écharpe ou ailerons), silhouette fine, jamais de cristaux |
| Terra | Thaloria | *L'Ancre de Pierre* | Défense et contrôle du sol : garde solide, ondes et piliers, peu mobile en l'air. Se distingue de Cinder : Cinder **frappe fort**, Terra **tient le terrain** | Formes massives mais basses, plaques de roche, lignes horizontales, pas de cornes |
| Luna | Elyndor | *La Veilleuse* | Pas de style de combat proposé : intervention unique de sauvetage, paramétrable et désactivable (canon #13). Rôle jouable : décision du propriétaire | Silhouette lumineuse et légère, halo lunaire, phalènes de lumière ; ne doit jamais se confondre avec un combattant |
| Legend | Aucun royaume (public) | Aucune épithète publique | Polyvalent, maîtrise des fondamentaux (garde, parade, Perfect Punish) plutôt qu'une puissance brute ; ne doit pas dominer (canon #17, #19) | Posture calme, inclinaison de tête à 45° (canon README initial) ; palette sombre `#090613` reprenant l'écran Legend + un liseré pâle ; à définir par #11/#19 |

Règle de diversité : quatre silhouettes lisibles en ombre chinoise à la taille d'un écran de téléphone (cristaux pointus / cornes et marteau / lignes flottantes / masse basse).

### 2.5 bis Fiches gameplay de Zephyr et Terra — [PROPOSITION] (#16)

> Fiches de **gameplay** uniquement : style de combat, silhouette, palette. Aucun fait narratif nouveau (origine, histoire, relations) : le canon reste celui du §1.2 (Zephyr = vent, Terra = terre, #16) et le rattachement aux royaumes celui du §2.4 (lui-même PROPOSITION). Les noms de coups sont **provisoires** (COMBAT_SPEC §12, décision n° 5). Valeurs chiffrées et équilibrage : `docs/design/ROSTER_BALANCE.md`.

#### Zephyr — vent, Aeralis

| Rubrique | Fiche |
|---|---|
| Style de combat | Rapide et aérien. Poids léger (éjecté plus tôt en Smash), double saut fort, chute lente. Coups normaux à **longue portée mais faibles** : il harcèle à distance et repousse plus qu'il n'écrase. Fragile au corps à corps prolongé (jauge de garde plus courte, PV légèrement réduits en Survival). |
| Spéciaux Y | Neutre : *Rafale*, projectile de vent qui repousse. Côté : *Sillage*, dash rapide. Haut : *Courant ascendant*, récupération verticale très haute. Bas : *Bourrasque*, poussée circulaire qui écarte l'adversaire des deux côtés. |
| Silhouette | Fine et élancée ; lignes longues et flottantes : écharpe à deux pans qui flotte derrière lui, deux ailerons dorsaux inclinés, capuchon effilé vers l'arrière, brassards en rubans. **Aucun cristal** (règle §2.5). |
| Palette (Aeralis, §2.4) | Corps `#5fa8b8`, armure sombre `#2f4f6a`, visage `#e8f1ee`, rubans et rafales `#9fd8cf`, écharpe et yeux or pâle `#f2d88f`. Couleur de HUD : or pâle `#f2d88f`. Effets : traits de vent menthe pâle qui filent vers l'avant. |

#### Terra — terre, Thaloria

| Rubrique | Fiche |
|---|---|
| Style de combat | Lourde et défensive : elle **tient le terrain** (ce qui la distingue de Cinder, qui **frappe fort**). Lente au sol, faible mobilité aérienne, coups lents et puissants, plus de PV en Survival, jauge de garde plus grande, poids lourd en Smash. Armure sur certains coups (spéciaux). |
| Spéciaux Y | Neutre : *Pilier*, colonne de roche qui jaillit devant elle et projette vers le haut. Côté : *Onde tellurique*, onde qui court au ras du sol (à sauter). Haut : *Saut écrasant*, bond court en avant avec armure d'un coup. Bas : *Bouclier de pierre*, mur qui arrête les projectiles, et armure de deux coups pendant sa mise en place. |
| Silhouette | Masse large et basse ; tête enfoncée sous une dalle plate ; épaulières en dalles couvertes de mousse ; poings de pierre ; ceinture et plaque dorsale horizontales. **Ni cornes ni marteau** (Cinder), ni cristaux (Frost). |
| Palette (Thaloria, §2.4) | Roche `#7a5a3a`, sombre `#3a2e25`, ocre `#b89a62`, mousse `#6f8a4a`, veines lumineuses `#d9c9a3`. Couleur de HUD : mousse éclaircie `#8fae5a` (lisibilité sur fond sombre). Effets : poussière ocre et cailloux qui retombent. |

Lecture en ombre chinoise des quatre combattants : cristaux pointus (Frost) / cornes et marteau (Cinder) / lignes flottantes (Zephyr) / masse basse et plate (Terra).

### 2.6 Le Néant (face publique)

- Ce que les habitants en disent : là où l'Éther se retire, il ne reste rien — pas l'obscurité, mais l'absence. Les bords des cartes sont « mangés ».
- Représentation proposée : jamais un monstre classique. Des zones où la couleur disparaît, des silhouettes en négatif, un silence sonore. Palette : `#05040a`, `#14101f`, avec un liseré froid `#7b6cff` (à valider avec #11).
- En public, le Néant reste une rumeur. Aucun texte d'UI ne l'explique.

### 2.7 Ton et écriture

- Phrases courtes. Verbes forts. Pas d'humour méta, pas de jargon moderne dans le lore.
- Ce qui est dit est vrai ; ce qui est tu est important. Préférer l'indice à l'explication.
- Épique par la retenue : une seule phrase marquante par écran.
- Exemples de lignes provisoires (non figées) : « L'Éther s'éveille. », « La forêt se souvient. », « Un nom revient dans le vent. »
- Règles vérifiables de l'UI : voir `CONTRATS_COHERENCE.md` §4.

---

## 3. SECRET / SPOILER — retiré du dépôt public

> Décision du propriétaire (2026-12-12) : le dépôt étant public, les propositions de révélations (identité de Legend/Auren, nature du Néant, structure de la quête, rôle de Luna) sont **conservées hors dépôt**, dans un document privé tenu par l'orchestrateur.
> Aucun agent ne doit réintroduire ce contenu dans le dépôt, l'UI, le README, les notes de version, les titres de PR/issues publics ou les captures. Un agent qui en a besoin le demande à l'orchestrateur.
> Remarque : la version initiale de cette section reste visible dans l'historique de la branche (commit `8de45c5`). Sa purge exige une réécriture d'historique non autorisée à ce jour.

---

## 4. Décisions attendues du propriétaire

Liste consolidée dans `CONTRATS_COHERENCE.md` §6. En résumé : statut des noms de la roadmap, voie(s) de déblocage de Legend et probabilité, mapping royaume ↔ élément, nature de Luna, sens de « Legend/Auren », langue de l'UI, emplacement de la section secrète dans un dépôt public.
