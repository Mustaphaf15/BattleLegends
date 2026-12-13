# Mode entraînement — mannequin (issue #15)

> Ressource : `TrainingConfig` (`scripts/ai/training_config.gd`). Règles : `TrainingRules` (`scripts/ai/training_rules.gd`). Valeurs **PROPOSITION**.
> **#14** : l'écran de sélection propose « Entraînement » (`data/modes/training.tres`, mannequin `training_idle.tres`, chute gratuite, sans Luna). Sortie par menu pause > MODES. Voir `MODES.md`.

## 1. Comportements du mannequin

| Fichier | `behavior` | Comportement |
|---|---|---|
| `data/ai/training_idle.tres` | `IDLE` | Immobile, aucune action. |
| `data/ai/training_jump.tres` | `JUMP` | Saute sur place tous les `action_interval_ticks` (45). |
| `data/ai/training_guard.tres` | `GUARD` | Garde (B) maintenue en permanence. Pour s'entraîner à la garde, au bris de garde et au Perfect Punish. |
| `data/ai/training_attack.tres` | `ATTACK_LOOP` | Frappe X tous les `action_interval_ticks`, tourné vers le joueur, sans se déplacer. Pour s'entraîner à la garde et à la parade. |

Le mannequin passe par le **même `FighterInput`** que l'IA (source `&"ai"`). Il ne triche donc pas plus qu'elle : il se retourne en poussant le stick et il garde avec B.

## 2. Règles (paramètres de `TrainingConfig`)

| Paramètre | Défaut | Effet |
|---|---|---|
| `infinite_health` | vrai | Le mannequin ne tombe jamais KO : une vie à 0 est remise à 1. |
| `infinite_health_player` | vrai | Même règle pour le joueur. La manche ne se termine donc jamais. |
| `refill_delay_ticks` | 90 | Après 1,5 s sans coup encaissé, les PV remontent au maximum. Le joueur voit ainsi les dégâts de son combo. |
| `reset_delay_ticks` | 120 | Après 2 s sans coup, un mannequin au sol à plus de `reset_distance` (0,5 m) de sa position de départ y revient. 0 désactive ce retour. |
| `reset_player_too` | faux | Le joueur revient aussi à sa position de départ. |

`TrainingRules` est une **règle de mode**, au même titre que la fin de manche de l'arène. Ce n'est pas l'IA : c'est le seul composant de `scripts/ai/` qui écrit la vie et la position.

Les PV infinis reposent sur l'ordre du signal `health_changed`, émis juste avant le test de KO de `FighterCombat`. `tools/test_ai.gd` vérifie qu'aucun KO ne survient. Si #8 change cet ordre, ce test le signalera.

## 3. Activer le mode entraînement

**Dans l'éditeur** : sélectionner le nœud `Bot` de `scenes/arena_3d.tscn`, puis glisser un `data/ai/training_*.tres` dans la propriété **Training**. Vider la propriété ramène l'IA de combat.

**Dans le fichier de scène** (bloc du nœud `Bot` seulement) :

```
[ext_resource type="Resource" path="res://data/ai/training_guard.tres" id="training"]
...
[node name="Bot" parent="." instance=ExtResource("2")]
training = ExtResource("training")
```

**Par code** (futur menu #14, outils, tests) :

```gdscript
bot.training = load("res://data/ai/training_attack.tres")   # mannequin
bot.ai.get_node("TrainingRules").reset_positions()          # retour en place immédiat
bot.training = null                                          # retour à l'IA de combat
```

Pour régler un comportement sans créer de fichier, il suffit de dupliquer un `.tres` et d'en changer `behavior`, `action_interval_ticks` ou les règles.

## 4. Tests

`tools/test_ai.gd`, partie « Mannequin », vérifie :
- le mannequin immobile n'agit pas et ne bouge pas ;
- le mannequin qui saute saute plusieurs fois, sans attaquer ;
- le mannequin en garde garde les X du joueur, sans en encaisser ;
- le mannequin en attaque en boucle frappe plusieurs fois, se retourne vers le joueur et reste en place ;
- les PV infinis s'appliquent au mannequin et au joueur, la manche continue et les PV se remplissent ;
- le retour en place fonctionne ;
- vider `training` ramène l'IA de combat.
