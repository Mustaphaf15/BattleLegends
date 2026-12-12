# Validation sur téléphone Android réel — procédure testeur

> Issues : #5 (physique et sauts), #6 (commandes tactiles multitouch), #20 (validation Android).
> Public : testeur **non développeur**. Durée : environ 45 min par téléphone, chauffe de 10 min comprise.
> Rédigée le 2026-12-12 par l'agent QA. **Aucune validation sur téléphone n'a encore été faite.**
> Les tests automatiques (headless) et l'émulateur redroid (profil TV, sans écran tactile) ne remplacent pas ce document.

Les identifiants `INP-xx` et `MOV-xx` renvoient à `docs/design/TEST_MATRIX.md`.
Les identifiants `DEV-xx` sont propres à ce document : un `DEV` sans équivalent dans la matrice s'écrit « — ».

---

## 0. Matériel et matrice d'appareils cible

Au minimum deux téléphones. Les modèles cités sont des **exemples** : n'importe quel modèle équivalent convient.

| Profil | Critères | Exemples indicatifs | Obligatoire |
|---|---|---|---|
| **P1 — milieu de gamme récent** | écran **20:9** (ou 19,5:9), Android 13 ou plus, 6 Go de RAM ou plus, sorti en 2023 ou après | Samsung Galaxy A35/A55, Redmi Note 13, Pixel 7a | **oui** |
| **P2 — bas de gamme** | Android **10 ou plus**, **2 à 3 Go** de RAM, processeur **64 bits** | Samsung Galaxy A03/A04e, Redmi 10A, Nokia C21 Plus | **oui** |
| P3 — tablette ou 16:9 | 16:9 ou 16:10, n'importe quelle version d'Android 10 ou plus | tablette Android d'entrée de gamme | facultatif |

Attention, l'APK ne contient que du code **arm64-v8a** (et x86_64). Certains téléphones d'entrée de gamme sous « Android Go » sont en 32 bits seulement (`armeabi-v7a`). L'installation y échoue. Vérifiez le téléphone avant de l'acheter ou de l'emprunter :

```bash
adb shell getprop ro.product.cpu.abilist   # doit contenir arm64-v8a
```

Relevez pour chaque téléphone :
- le modèle ;
- la version d'Android ;
- la RAM ;
- la définition d'écran (`adb shell wm size`) ;
- la fréquence d'affichage (60, 90 ou 120 Hz, dans Paramètres > Affichage).

Le modèle de rapport du §6 reprend ces champs.

## 1. Préparer le téléphone

1. Activez les **options pour les développeurs** : Paramètres > À propos du téléphone > appuyez 7 fois sur « Numéro de build ».
2. Dans Options pour les développeurs :
   - activez **Débogage USB** ;
   - activez **Afficher les appuis** (*Show taps*), indispensable pour prouver le multitouch en vidéo. Par adb : `adb shell settings put system show_touches 1`.
3. Chargez la batterie au-dessus de 50 %, désactivez l'économiseur d'énergie et laissez la luminosité en automatique.
4. Fermez les autres applications.

Sur l'ordinateur, il faut `adb` (paquet Android *platform-tools*). Branchez le téléphone en USB et acceptez l'empreinte RSA sur l'écran.

```bash
adb devices                  # le téléphone doit apparaître « device » (pas « unauthorized »)
```

Si plusieurs appareils sont branchés, ajoutez `-s <numéro_de_série>` à chaque commande `adb`.

## 2. Installer l'APK

L'APK s'appelle `BattleLegends-v0.2.apk`. Identifiant du paquet : `com.battlelegends.prototype`. Il est signé en debug (prototype).

**Option A, avec adb (recommandé)** :

```bash
adb uninstall com.battlelegends.prototype      # ignorer l'erreur si absent
adb install -r BattleLegends-v0.2.apk          # doit afficher « Success »
adb shell am start -n com.battlelegends.prototype/com.godot.game.GodotApp
```

**Option B, sans ordinateur** :
1. Copiez le fichier `.apk` sur le téléphone (câble, Drive, mail…).
2. Ouvrez-le avec le gestionnaire de fichiers.
3. Autorisez « Installer des applications inconnues » pour cette application.
4. Installez, puis lancez **Battle Legends**.

Sans adb, les relevés de FPS et de logs du §5 ne sont pas possibles. Les items restent faisables à l'œil et en vidéo, avec l'enregistreur d'écran intégré.

Le jeu démarre directement dans l'arène :
- **Frost**, le joueur, est le personnage bleu ;
- **Cinder Warden** est le bot, qui attaque.

Si une manche se termine, appuyez sur **Rejouer**. Le bot ne peut pas être désactivé depuis le jeu : pour les items de saut, éloignez-vous de lui.

Repères de l'arène, en mètres (le personnage mesure environ 2 m) :
- **sol** ;
- **plateformes latérales** gauche et droite, 1,5 m au-dessus du sol ;
- **plateforme haute** centrale, 2,75 m au-dessus du sol ;
- **champignons** rebondissants aux deux extrémités, sous le niveau du sol.

Commandes (mode droitier par défaut) :
- joystick à gauche ;
- losange de boutons à droite :
  - **A** = saut (en bas) ;
  - **X** = attaque (à gauche) ;
  - **Y** = spécial (en haut) ;
  - **B** = garde (à droite) ;
- bouton **pause ‖** en haut au centre.

Un bouton appuyé s'éclaire en bleu.

## 3. Avant de commencer : lancer les preuves

Ouvrez **un terminal par commande** et laissez-les tourner pendant toute la session :

```bash
# Logs du moteur (le tag Android de Godot est « godot ») ; effacer d'abord l'historique.
adb logcat -c
adb logcat -v time -s godot:V > godot_<modele>.log

# Crashs natifs éventuels
adb logcat -v time -b crash > crash_<modele>.log
```

Captures et vidéos :

```bash
# Capture d'écran
adb exec-out screencap -p > DEV-xx_<modele>.png

# Enregistrement d'écran : 180 s maximum par fichier, sans son.
# Arrêter avec Ctrl+C, attendre 2 s, puis récupérer le fichier.
adb shell screenrecord --time-limit 120 /sdcard/DEV-xx.mp4
adb pull /sdcard/DEV-xx.mp4 .
adb shell rm /sdcard/DEV-xx.mp4
```

Sans ordinateur, utilisez l'enregistreur d'écran du téléphone (volet rapide), avec « Afficher les appuis » activé.

**Preuve minimale exigée** :
- une vidéo pour chaque item multitouch DEV-01 à DEV-08 (points blancs des doigts visibles) ;
- une vidéo pour DEV-11 à DEV-13 ;
- une capture pour DEV-21 à DEV-24.

Pour un KO, la vidéo est obligatoire.

## 4. Checklist

Règles :
- refaites chaque item le nombre de fois indiqué ;
- **OK** seulement si **tous** les essais sont conformes ;
- **KO** dès le premier écart : notez ce qui s'est passé et le numéro de l'essai dans « Remarque » ;
- ne sautez pas un item : notez « non fait » et la raison.

### 4.1 Multitouch (#6)

Le joystick se tient avec le pouce gauche, les boutons avec le pouce droit. Pour trois doigts, utilisez l'index droit.

| # | Réf. matrice | Geste | Résultat attendu (mesurable) | Essais | OK/KO | Remarque |
|---|---|---|---|---|---|---|
| DEV-01 | INP-06 | Joystick poussé à fond à droite et **maintenu**, puis tapez A | Frost saute **sans s'arrêter de courir** : la course reprend dès l'atterrissage sans relâcher le joystick | 20 | | |
| DEV-02 | INP-07 (partiel) | Joystick maintenu, tapez X plusieurs fois | Frost attaque (bras qui frappe) **en continuant d'avancer** ; aucun coup ignoré quand le bouton s'éclaire | 20 | | |
| DEV-03 | — | Sans joystick : A et X touchés **en même temps** (deux pouces) | Saut **et** attaque dans le même geste ; les deux boutons s'éclairent | 20 | | |
| DEV-04 | INP-07 | **Trois doigts** : joystick maintenu, A, puis X pendant le saut | Saut + attaque aérienne, déplacement continu ; trois points blancs visibles sur la vidéo | 20 | | |
| DEV-05 | INP-08 | B **maintenu 5 s** pendant que le joystick va de gauche à droite | Pose de garde visible pendant les 5 s, sans clignoter ; B reste éclairé ; Frost se déplace | 5 | | |
| DEV-06 | — | Posez le doigt sur X, puis **glissez-le hors du bouton** vers une zone vide, sans lever | X s'éteint dès que le doigt sort ; pas d'attaque répétée ; rien ne reste « collé » après avoir levé le doigt | 10 | | |
| DEV-07 | — | Glissez de X vers Y sans lever le doigt | X s'éteint, Y s'éclaire ; au lever, tout est éteint | 10 | | |
| DEV-08 | INP-04 | **Ré-appui rapide** : tapez A deux fois très vite (sol, puis en l'air), puis X cinq fois en 1 s | Deux impulsions de saut (saut puis double saut) à chaque série ; l'attaque part **à l'appui**, pas au relâchement | 10 | | |
| DEV-09 | INP-11 | Filmez en **ralenti** (240 i/s si possible) un appui sur A | Comptez les images vidéo entre l'apparition du point blanc (dessiné par le système) et le premier mouvement du saut. Objectif : **≤ 8 images à 240 i/s** (≈ 33 ms, soit 2 images de jeu à 60 Hz), PROPOSITION. Notez le nombre mesuré à chaque essai | 5 | | |

### 4.2 Physique et sauts (#5)

Faites ces items loin du bot. Si le bot gêne, attendez la fin de la manche et appuyez sur Rejouer.

| # | Réf. matrice | Geste | Résultat attendu (mesurable) | Essais | OK/KO | Remarque |
|---|---|---|---|---|---|---|
| DEV-10 | MOV-01 | Saut simple depuis le sol, A **maintenu** | Les pieds montent **au-dessus des plateformes latérales** (1,5 m) mais **n'atteignent pas** la plateforme haute | 10 | | |
| DEV-11 | MOV-06 | Sous la plateforme haute, A puis A au sommet du saut (double saut) | Frost **atterrit sur la plateforme haute** et y reste | 10 | | |
| DEV-12 | MOV-06 (contre-test) | Même position, un seul saut | Frost **ne peut pas** atteindre la plateforme haute | 5 | | |
| DEV-13 | MOV-15 | Saut court : **effleurez** A (relâché aussitôt) | Hauteur ≈ **0,6 m**, soit environ le genou du personnage ou un tiers de sa taille, nettement plus bas que DEV-10. Un appui un peu plus long donne un saut intermédiaire | 10 | | |
| DEV-14 | MOV-09 | Debout sur une plateforme latérale : joystick **vers le bas** + A | Frost **traverse** la plateforme vers le bas **sans sauter** | 10 | | |
| DEV-15 | MOV-10 | Sur le sol : joystick vers le bas + A | Saut normal, pas de chute | 5 | | |
| DEV-16 | MOV-11 | Sur une plateforme latérale : joystick **légèrement** vers le bas (moins de la moitié) + A | Saut normal, pas de traversée | 5 | | |
| DEV-17 | MOV-12, MOV-13 | Marchez lentement jusqu'au **bord** de chaque plateforme, arrêtez-vous juste avant le vide, puis faites 10 allers-retours sans sauter | Frost ne s'enfonce pas dans la plateforme et ne tombe jamais tant que son corps est au-dessus ; il tombe seulement s'il dépasse clairement le bord | 3 par plateforme | | |
| DEV-18 | MOV-07, MOV-08 | Sautez **à travers** chaque plateforme depuis le dessous, puis tombez de la plateforme haute sur une latérale | La montée n'est jamais bloquée ; atterrissage net, sans rebond ni passage au travers | 5 par plateforme | | |
| DEV-19 | MOV-05, CON-04 | Tombez sur un **champignon** au bout de l'arène, après avoir utilisé le double saut | Rebond vers le haut, au-dessus du niveau du sol ; **le double saut est de nouveau disponible** après le rebond | 5 par champignon | | |
| DEV-20 | MOV-17 | Parcours sol → latérale gauche → haute → latérale droite → sol | Aucune chute ni saut perdu | 10 parcours | | |

### 4.3 Pause, interruptions, arrière-plan (#6)

Pour chaque item, tenez **joystick + B** au moment de l'interruption. Au retour, ne touchez rien pendant 3 s et observez.

| # | Réf. matrice | Geste | Résultat attendu (mesurable) | Essais | OK/KO | Remarque |
|---|---|---|---|---|---|---|
| DEV-21 | INP-13 | Joystick + B maintenus, appui sur **pause ‖** avec un 3e doigt ; levez tout ; **REPRENDRE** | Menu PAUSE affiché, jeu figé. Après reprise : Frost **immobile**, pas de garde, aucun bouton éclairé | 5 | | |
| DEV-22 | INP-13 | Pause **pendant un saut**, puis reprise | Le saut reprend où il en était ; aucun saut ni attaque fantôme | 5 | | |
| DEV-23 | INP-09 | Joystick + B maintenus, tirez le **volet de notifications**, refermez-le | Le menu pause s'ouvre (PROPOSITION) ; après REPRENDRE, rien n'est collé | 3 | | |
| DEV-24 | INP-09 | Joystick + B maintenus, bouton **Accueil**, attendez 10 s, revenez par les applis récentes | Retour sans crash, pause ouverte, rien de collé après reprise | 3 | | |
| DEV-25 | INP-09 | **Appel entrant** (appelez le téléphone depuis un autre ; sans SIM, utilisez une alarme ou un minuteur qui sonne) ; raccrochez, revenez | Idem DEV-24 ; le son et l'image reviennent | 2 | | |
| DEV-26 | INP-09 | Écran éteint (bouton marche) pendant 10 s, puis déverrouillage | Idem DEV-24 | 2 | | |

### 4.4 Disposition et réglages (#6)

Réglages dans le menu **PAUSE** : « Mode gaucher », « Taille des commandes », « Opacité des commandes ».

| # | Réf. matrice | Geste | Résultat attendu (mesurable) | Essais | OK/KO | Remarque |
|---|---|---|---|---|---|---|
| DEV-27 | INP-12 | Mode **droitier** (défaut), tenue paysage à deux mains | Joystick et 4 boutons atteignables au pouce **sans lâcher le téléphone** ; aucun bouton coupé par l'encoche ou les bords arrondis ; aucun chevauchement ; les champignons restent visibles | 1 + capture | | |
| DEV-28 | INP-12 | Activez **Mode gaucher**, reprenez, refaites DEV-01 et DEV-05 | Joystick à droite, boutons à gauche ; DEV-01 et DEV-05 conformes | 5 | | |
| DEV-29 | INP-12 | Taille des commandes au **minimum** puis au **maximum** | Les boutons changent de taille. Au minimum, ils restent touchables (≥ 1 cm environ). Au maximum, ils ne se chevauchent pas et ne sortent pas de l'écran | 1 + 2 captures | | |
| DEV-30 | — | Opacité au minimum puis au maximum | Au minimum, les commandes restent visibles sur le décor ; un bouton appuyé reste plus lumineux | 1 + 2 captures | | |
| DEV-31 | — | Quittez le jeu (forcer l'arrêt), relancez | Mode gaucher, taille et opacité **conservés** | 1 | | |
| DEV-32 | INP-01 | **Zone morte 0,20** : poussez le joystick très légèrement (dans le petit cercle intérieur), puis un peu plus, puis à fond | Dans le petit cercle : **aucun mouvement**. Juste au-delà : marche **lente**. À fond : course pleine vitesse. Aucune dérive au repos | 5 | | |
| DEV-33 | — | Ressenti du joystick sur 2 min de jeu | Notez de 1 à 5 : précision, zone morte (trop grande / trop petite / bonne), retour au centre quand le doigt est levé | 1 | | |

### 4.5 HUD et lisibilité

| # | Réf. matrice | Geste | Résultat attendu (mesurable) | Essais | OK/KO | Remarque |
|---|---|---|---|---|---|---|
| DEV-34 | — | Lisez le HUD à bout de bras, en intérieur puis près d'une fenêtre | Les deux barres de vie, le titre et le message de fin de manche (VICTOIRE ! / DÉFAITE !) sont lisibles ; aucun texte caché par les commandes ou l'encoche | 1 + capture | | |
| DEV-35 | — | Fin de manche | Le bouton **Rejouer** est visible et fonctionne au premier appui | 3 | | |

### 4.6 Fluidité et chauffe (#20)

| # | Réf. matrice | Geste | Résultat attendu (mesurable) | Essais | OK/KO | Remarque |
|---|---|---|---|---|---|---|
| DEV-36 | — | FPS ressenti pendant 2 min de combat (sauts, attaques) | Aucune saccade visible. Notez de 1 à 5. **Mesure** : FPS moyen relevé avec §5.1, objectif **≥ 55** sur P1 et **≥ 30** sur P2 (PROPOSITION, à confirmer par le propriétaire) | 1 | | |
| DEV-37 | — | **10 min** de jeu continu (manches enchaînées avec Rejouer) | Pas de crash. Relevé §5.2 à 0 et 10 min : température batterie **< 42 °C** (PROPOSITION) ; FPS à 10 min **≥ 90 %** du FPS à 0 min ; aucun avertissement de surchauffe du système | 1 | | |
| DEV-38 | — | Mémoire à 10 min (§5.3) | Notez le TOTAL PSS. Sur P2, aucun redémarrage de l'appli au retour d'arrière-plan | 1 | | |

## 5. Mesures avec adb

### 5.1 FPS : méthode à vérifier lors de la première session

Godot dessine dans sa propre surface OpenGL ES. Il ne passe pas par le rendu des vues Android (HWUI).

- **`adb shell dumpsys gfxinfo com.battlelegends.prototype`** ne compte probablement **que** les images de l'interface Android. Il y en a presque zéro ici. **Non représentatif, à vérifier** : si « Total frames rendered » reste proche de 0 pendant le jeu, ignorez cette méthode.
- **Méthode recommandée : SurfaceFlinger.** Elle donne les horodatages réels des 128 dernières images affichées par la surface du jeu.

```bash
# 1. Trouver le nom de la couche du jeu (le nom exact varie selon la version d'Android)
adb shell dumpsys SurfaceFlinger --list | grep -i battlelegends
# Exemple de résultat : SurfaceView[com.battlelegends.prototype/com.godot.game.GodotApp](BLAST)#123

# 2. Pendant le combat, relever les horodatages (remplacer la couche entre guillemets)
adb shell dumpsys SurfaceFlinger --latency "SurfaceView[com.battlelegends.prototype/com.godot.game.GodotApp](BLAST)#123" > fps_raw.txt

# 3. Calculer le FPS moyen : 2e colonne = instant d'affichage, en ns
awk 'NR>1 && NF==3 && $2>0 && $2<9e18 {t[n++]=$2} END {if (n>1) printf "FPS moyen sur %d images : %.1f\n", n, (n-1)*1e9/(t[n-1]-t[0])}' fps_raw.txt
```

Répétez l'étape 2 cinq fois pendant le combat et notez la moyenne et le minimum.

Si `--latency` ne renvoie que des zéros, dites-le dans le rapport : sur Android 13 et plus, certains constructeurs bloquent cette commande. Utilisez alors l'enregistrement vidéo et un compteur à l'œil.

- **Option de développement « Afficher la fréquence d'actualisation »** : elle donne la fréquence de **l'écran**, pas celle du jeu. Elle ne remplace pas la mesure.
- **Compteur FPS intégré au jeu** : absent pour l'instant (voir `PERF_BASELINE.md` §4 pour l'ajout prévu). Le passage de l'argument Godot `--print-fps` à un APK Android **n'est pas vérifié** : ne pas s'y fier.

### 5.2 Température et throttling

```bash
adb shell dumpsys battery | grep temperature        # en dixièmes de °C : 365 = 36,5 °C
adb shell dumpsys thermalservice | grep -i -A2 "Thermal Status\|Current temperatures"   # Android 10 et plus
```

Faites le relevé à 0 min, 5 min et 10 min. Un « Thermal Status » de 2 ou plus (MODERATE) signale un throttling probable : notez-le.

### 5.3 Mémoire

```bash
adb shell dumpsys meminfo com.battlelegends.prototype | grep -E "TOTAL( PSS)?:"
```

### 5.4 Après la session

```bash
adb shell am force-stop com.battlelegends.prototype
adb shell settings put system show_touches 0
```

Arrêtez les deux `logcat` avec Ctrl+C. Cherchez ensuite dans `godot_<modele>.log` les lignes `ERROR`, `SCRIPT ERROR` ou `WARNING`, et joignez le fichier au rapport.

## 6. Modèle de rapport à coller dans l'issue GitHub

Collez un rapport **par téléphone**, dans #6 pour les items DEV-01 à 09 et 21 à 35, dans #5 pour DEV-10 à 20, et dans #20 pour DEV-36 à 38. Vous pouvez aussi tout coller dans #20, avec un lien depuis #5 et #6.

```markdown
## Validation appareil réel — <modèle> (<P1|P2|P3>)

- Testeur : <nom> — date : <AAAA-MM-JJ>
- Téléphone : <marque modèle>, Android <version>, <RAM> Go, écran <largeur×hauteur> (<ratio>), <60|90|120> Hz
- ABI : <sortie de getprop ro.product.cpu.abilist>
- APK : <nom du fichier>, commit <sha court>, installé par <adb|fichier>
- Réglages : <droitier|gaucher>, taille <valeur>, opacité <valeur>

### Résultats
| # | Réf. | OK/KO | Essais conformes | Remarque / lien preuve |
|---|---|---|---|---|
| DEV-01 | INP-06 | | /20 | |
| DEV-02 | INP-07 | | /20 | |
| DEV-03 | — | | /20 | |
| DEV-04 | INP-07 | | /20 | |
| DEV-05 | INP-08 | | /5 | |
| DEV-06 | — | | /10 | |
| DEV-07 | — | | /10 | |
| DEV-08 | INP-04 | | /10 | |
| DEV-09 | INP-11 | | images à 240 i/s : | |
| DEV-10 | MOV-01 | | /10 | |
| DEV-11 | MOV-06 | | /10 | |
| DEV-12 | MOV-06 | | /5 | |
| DEV-13 | MOV-15 | | /10 | |
| DEV-14 | MOV-09 | | /10 | |
| DEV-15 | MOV-10 | | /5 | |
| DEV-16 | MOV-11 | | /5 | |
| DEV-17 | MOV-12/13 | | /12 | |
| DEV-18 | MOV-07/08 | | /15 | |
| DEV-19 | MOV-05 | | /10 | |
| DEV-20 | MOV-17 | | /10 | |
| DEV-21 | INP-13 | | /5 | |
| DEV-22 | INP-13 | | /5 | |
| DEV-23 | INP-09 | | /3 | |
| DEV-24 | INP-09 | | /3 | |
| DEV-25 | INP-09 | | /2 | |
| DEV-26 | INP-09 | | /2 | |
| DEV-27 | INP-12 | | | |
| DEV-28 | INP-12 | | /5 | |
| DEV-29 | INP-12 | | | |
| DEV-30 | — | | | |
| DEV-31 | — | | | |
| DEV-32 | INP-01 | | /5 | |
| DEV-33 | — | note /5 : | | |
| DEV-34 | — | | | |
| DEV-35 | — | | /3 | |
| DEV-36 | — | note /5 : | FPS moyen : / min : | méthode : <SurfaceFlinger|vidéo> |
| DEV-37 | — | | T° 0 min : / 10 min : ; FPS 0 / 10 min : | thermal status : |
| DEV-38 | — | | TOTAL PSS : Mo | |

### Anomalies
1. <DEV-xx> — <ce qui s'est passé>, essai n° <k>, reproductible <oui/non> — preuve : <vidéo/capture>

### Fichiers joints
- godot_<modele>.log, crash_<modele>.log
- vidéos DEV-01…08, 11, 13 ; captures DEV-21…24, 27, 29, 30, 34

Conclusion : <tous OK | KO bloquants : …>. Ce rapport porte sur un téléphone physique.
```

## 7. Critère de clôture proposé (PROPOSITION, décision de l'orchestrateur et du propriétaire)

- **#6** : DEV-01 à DEV-08 et DEV-21 à DEV-32 OK sur P1 **et** sur P2.
- **#5** : DEV-10 à DEV-20 OK sur au moins un téléphone, et DEV-11, DEV-13 et DEV-17 OK sur les deux.
- **#20** reste ouverte (sprint S6). Ce rapport fournit la première référence de FPS et de chauffe.
