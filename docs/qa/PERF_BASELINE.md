# Référence de performance — physique CPU headless (hôte aarch64)

> Issues : #5, #20. Mesure du 2026-12-12 sur `main` `8b5bb06`, avec l'outil `tools/bench_physics.gd`.
>
> **Ce document ne mesure ni le GPU, ni le rendu, ni un téléphone.** Il donne le coût CPU de la logique et de la physique d'un tick de jeu sur un serveur ARM. Le mode headless utilise un rendu factice. Le FPS et la chauffe sur téléphone relèvent de `DEVICE_VALIDATION.md` (DEV-36 à DEV-38). Ils ne sont **pas encore mesurés**.

## 1. Machine et commande

| Élément | Valeur |
|---|---|
| Hôte | VM Oracle Cloud, CPU ARM **Neoverse-N1** (Ampere, `CPU part 0xd0c`), **2 vCPU**, 11 Gio de RAM, noyau Linux 6.17.0-1011-oracle |
| Moteur | Godot **4.4.1-stable** officiel, `linux.arm64`, `--headless` (rendu factice, aucun GPU) |
| Charge pendant la mesure | **loadavg 14,6 à 17,7 pour 2 vCPU**. La machine était partagée avec d'autres agents et un émulateur Android : elle était fortement surchargée |
| Scène | `scenes/arena_3d.tscn` complète : forêt, plateformes, champignons, HUD, commandes tactiles |
| Charge simulée | Frost et Cinder Warden pilotés tous deux par l'IA (poursuite, attaques) + sauts et doubles sauts scriptés par la source d'entrée `&"bench"`. Les manches terminées sont relancées |
| Durée | 120 s de jeu = 7 200 ticks à 60 Hz, après 120 ticks de chauffe |

```bash
GODOT_BIN=/home/ubuntu/scripts/tools-cache/godot/Godot_v4.4.1-stable_linux.arm64
timeout 300 $GODOT_BIN --headless --fixed-fps 60 --path . -s tools/bench_physics.gd -- --seconds=120
```

`--fixed-fps 60` est obligatoire : un tick physique par image, avec un delta fixe. La simulation est **déterministe**. Les six passes ont produit exactement la même activité :
- 5 manches terminées ;
- 968 PV infligés ;
- 279 impulsions de saut ;
- 12 272 ticks-combattant en l'air.

La charge mesurée est donc identique d'une passe à l'autre ; seul l'hôte varie.

## 2. Résultats (3 passes de référence, après la version finale du script)

Temps par tick physique : écart entre `SceneTree.physics_frame` et `process_frame`. Il couvre les `_physics_process` des nœuds et le pas du `PhysicsServer3D`. C'est du temps **mural** du thread principal.

| Passe | p50 (µs) | Moyenne (µs) | p95 (µs) | p99 (µs) | Max (µs) | CPU processus / tick (µs) | Total des ticks (s) | Boucle (s) | loadavg |
|---|---|---|---|---|---|---|---|---|---|
| 1 | 175 | 1 603 | 2 912 | 6 213 | 1 265 865 | 236 | 11,54 | 12,38 | 14,6 |
| 2 | 162 | 1 142 | 1 395 | 3 395 | 929 049 | 218 | 8,22 | 10,48 | 16,1 |
| 3 | 158 | 1 193 | 1 580 | 5 656 | 994 130 | 215 | 8,59 | 9,44 | 17,7 |

Trois passes précédentes, faites avec une version du script sans relevé CPU par tick et à charge comparable (loadavg ≈ 15) :
- p50 de 157 à 168 µs ;
- moyenne de 633 à 3 296 µs ;
- temps CPU processus de 1,51 à 1,68 s pour 7 200 ticks.

### Lecture

- **Chiffres fiables** : la **médiane, environ 160 à 175 µs par tick**, et le **temps CPU du processus, environ 215 à 236 µs par tick** (tous threads, `utime + stime` lu dans `/proc`, résolution 10 ms, image complète comprise). Ils représentent **environ 1,0 à 1,4 % du budget de 16 667 µs** d'un tick à 60 Hz.
- **Chiffres non fiables sur cet hôte** : la moyenne, le p95, le p99 et le max. Ils mesurent du temps mural et intègrent la préemption par les autres processus. Les pics de 0,9 à 1,3 s sont des suspensions du processus, pas du calcul. Le temps CPU réel (environ 1,6 s) est très inférieur au temps mural (9 à 12 s). Le script affiche un avertissement quand le loadavg dépasse le nombre de vCPU.
- Pour une référence p95/max exploitable, relancez la mesure **sur un hôte au repos**, avec un loadavg inférieur à 1. Ajoutez alors une ligne au tableau ci-dessus, avec la charge.

### Ce qu'on peut en déduire, et ce qu'on ne peut pas

- La physique et la logique de deux combattants ne sont **pas** un risque de performance identifiable sur ce type de cœur ARM. Un cœur Neoverse-N1 est comparable à un Cortex-A76 ; un téléphone bas de gamme (Cortex-A53 ou A55) peut être 3 à 5 fois plus lent par cœur, ce qui donnerait encore **moins de 10 % du budget**. Il s'agit d'une estimation, **pas d'une mesure**.
- Rien ici ne renseigne sur le rendu GL Compatibility, le fill-rate en 20:9, les ombres, les particules de la forêt ou la chauffe. Sur téléphone, c'est le rendu qui coûtera le plus. Il faut le mesurer sur appareil (`DEVICE_VALIDATION.md` §5.1).

## 3. Utiliser le benchmark

- **Hors suite** : `tools/run_tests.sh` ne lance que `tools/test_*.gd`. Le benchmark n'a pas de seuil PASS/FAIL.
- **Options** : `--seconds=N` (30 par défaut), `--warmup=N` (120 ticks par défaut).
- **Contrôles intégrés** : la ligne « Activité » signale par un `ATTENTION` une simulation sans aucun coup porté. Une autre alerte apparaît si une image contient plusieurs ticks (`--fixed-fps` oublié).
- **Comparaison avant/après une PR** : même commande, même hôte, charge notée. Comparez le p50 et le CPU par tick. Une hausse de plus de 30 % mérite une explication dans la PR (PROPOSITION).

## 4. Compteur FPS de debug (non ajouté)

Ce compteur n'a **pas** été ajouté dans cette PR, faute de pouvoir le faire proprement dans le périmètre attribué :
- il faut soit un autoload, qui modifie `project.godot` ;
- soit un nœud dans `scenes/arena_3d.tscn` ou dans `scenes/ui`, qui appartiennent à d'autres agents ;
- or `arena_3d.gd` et `scenes/ui` sont exclus de mon périmètre, et `project.godot` n'est pas attribué.

Mode d'ajout proposé (PROPOSITION, à confier au propriétaire de `project.godot` et de l'UI) :

1. Créer `scripts/debug/fps_overlay.gd`, un `CanvasLayer` (`layer = 128`, `process_mode = PROCESS_MODE_ALWAYS`) contenant un `Label` en haut à gauche, dans la zone sûre. Toutes les 0,5 s, il affiche :
   - `Engine.get_frames_per_second()` ;
   - `Performance.get_monitor(Performance.TIME_PROCESS)` et `TIME_PHYSICS_PROCESS`, en ms ;
   - `Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)`.

   Toutes les 5 s, il écrit aussi une ligne `print()` lisible dans `adb logcat -s godot`, ce qui donne un relevé de FPS sans SurfaceFlinger.
2. **Désactivé par défaut** :
   - le script vérifie `OS.is_debug_build()` et une clé `debug/show_fps=true` dans `user://debug.cfg` ;
   - sinon, il appelle `queue_free()` dès `_ready()`.

   Activation sur téléphone sans recompiler :

   ```bash
   adb shell "run-as com.battlelegends.prototype sh -c 'mkdir -p files && printf \"[debug]\nshow_fps=true\n\" > files/debug.cfg'"
   ```

   Ce chemin vaut pour un APK debuggable : il **reste à vérifier** que `user://` correspond bien à `files/` sur l'APK du projet.
3. L'enregistrer en autoload (`[autoload] FpsOverlay="*res://scripts/debug/fps_overlay.gd"` dans `project.godot`). Il ne touche ni `arena_3d.gd` ni `scenes/ui`, et ne coûte rien quand il est désactivé.
4. Ajouter un test headless vérifiant qu'il est absent par défaut.
