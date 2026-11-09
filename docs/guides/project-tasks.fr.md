---
title: Lancer les tâches d'un projet
order: 80
---

# Lancer les tâches d'un projet

Un projet répète certains travaux : générer un fichier, tout vérifier avant un commit, construire la version finale. Donnez un nom à chaque travail dans `Luna.toml` et lancez-le avec `luna task <nom>`. Luna lance les tâches une par une, sans shell, de la même façon sur tous les systèmes. Ce guide montre comment déclarer des tâches, les relier, leur passer des arguments et lire un échec.

## Déclarer une tâche

Une tâche est une table sous `[tasks]`, et sa clé est son nom. Une tâche lance un fichier Lua avec `script`, ou luna lui-même avec `luna` :

```toml
[tasks.gen]
desc = "Write build/version.txt"
script = "scripts/gen.lua"

[tasks.test]
desc = "Run the tests"
luna = ["test"]
```

`luna = ["test"]` lance `luna test`. `script = "scripts/gen.lua"` lance `luna run scripts/gen.lua`, depuis la racine du projet, donc le script voit les mêmes modules que votre propre `luna run`. Une tâche a au plus une des clés `script` et `luna`.

Lancez `luna task` sans nom pour lister les tâches, triées par nom. La liste montre la `desc` de chacune :

```sh
luna task
```

```text
gen   Write build/version.txt
test  Run the tests
```

Lancez une tâche avec son nom :

```sh
luna task gen
```

```text
▸ gen
```

Luna affiche l'en-tête `▸ gen` sur stderr avant chaque tâche. La tâche utilise l'entrée et la sortie du terminal. Un nom utilise des lettres minuscules et des chiffres, avec `_`, `:` et `-` après le premier caractère, et au plus 64 caractères : `db:seed` et `gen-docs` sont des noms valides. Un `desc` tient sur une ligne de texte, sans caractères de contrôle.

## Lancer d'autres tâches avant

`depends` liste les tâches qui s'exécutent avant celle-ci, dans l'ordre écrit. Une tâche avec seulement `depends` est un groupe : elle-même ne lance rien.

```toml
[tasks.check]
desc = "Generate, then test"
depends = ["gen", "test"]
```

Chaque tâche s'exécute une seule fois, même si plusieurs en dépendent. Utilisez `--dry-run` pour voir l'ordre sans rien lancer :

```sh
luna task check --dry-run
```

```text
gen
test
check
```

Un groupe affiche son en-tête quand vient son tour, après ses `depends`. Dans l'exemple, `check` affiche son en-tête en dernier.

## Lancer plusieurs tâches

Donnez plusieurs noms pour les lancer dans l'ordre indiqué. Une tâche déjà faite dans le même appel ne se relance pas, donc `luna task gen check` lance `gen` une seule fois :

```sh
luna task gen check
```

## Passer des arguments à une tâche

Mettez les arguments après `--`. Ils vont à la seule tâche nommée, jamais à ses `depends` :

```sh
luna task gen -- --fast
```

Une tâche `script` les lit dans `arg` et `...`. Une tâche `luna` les reçoit après ses propres arguments, donc `luna task test -- --filter fs` lance `luna test --filter fs`. Les arguments après `--` demandent exactement un nom de tâche (un nom répété compte une fois), et cette tâche doit lancer un `script` ou `luna`, pas seulement en grouper d'autres. Sinon luna affiche une erreur d'usage et termine avec `2`.

## Définir l'environnement

`env` ajoute des variables à l'environnement de la tâche. Luna définit `LUNA_TASK` avec le nom de la tâche pour chaque tâche, afin qu'un script sache comment il a démarré :

```toml
[tasks.release]
desc = "Binaries for two targets"
depends = ["check"]
luna = ["build", "-t", "linux/amd64", "-t", "linux/arm64"]
env = { DEMO_RELEASE = "1" }
```

Un script lit la variable avec [`env.get`] :

```lua no-run
local env = require("@std.env")

print(env.get("LUNA_TASK")) --> "gen"
```

La tâche voit aussi les variables du processus qui a lancé `luna task`. Une tâche ne peut pas lancer un programme du système. Si un travail en a besoin, démarrez-le depuis un `script` avec [`@std.process`]. Luna définit aussi `LUNA_TASK_STACK` avec les tâches en cours, chacune avec la racine de son projet, et `env` ne peut la changer ni changer `LUNA_TASK`. Une tâche qui relance `luna task` ne peut pas atteindre une tâche du même projet déjà en cours : luna la refuse avec `E1002` et montre le chemin. Cela protège de la récursion accidentelle, par luna et par `Luna.toml` ; un script qui efface la variable (avec `env` ou `clear_env` pour le programme qu'il lance) est livré à lui-même.

## Lire un échec

La première tâche qui échoue arrête l'exécution. Luna affiche l'erreur `E1007` et termine avec le code de sortie de cette tâche, donc un script ou un job de CI voit le même nombre :

```sh
luna task check
echo "exit code: $?"
```

```text
▸ gen
error[E1007]: task gen failed: exited with code 3
   = note: `luna --explain E1007`
exit code: 3
```

Une tâche tuée par un signal termine l'exécution avec `128` plus le numéro du signal. Ces erreurs ont aussi un code :

| Code | Problème |
|---|---|
| `E1001` | Un nom n'est pas une tâche. Le message suggère le nom le plus proche. |
| `E1002` | Des tâches dépendent les unes des autres en cercle. Le message montre le cercle complet. C'est aussi l'erreur d'une tâche qui relance `luna task` et atteindrait une tâche déjà en cours. |
| `E1003` | `depends` nomme une tâche qui n'existe pas. |
| `E1004` | Le fichier de `script` n'existe pas au moment où la tâche va s'exécuter. |
| `E1005` | Une tâche a à la fois `script` et `luna`. |
| `E1006` | Une tâche n'a rien à lancer et pas de `depends`. |
| `E1007` | Une tâche a échoué. |
| `E1008` | Un nom ne respecte pas le motif. |

Luna vérifie toute la table `[tasks]` quand il charge `Luna.toml`, pour chaque commande. Une faute de frappe dans `depends` ou un cercle est une erreur avant qu'aucune tâche ne s'exécute. Une tâche précédente peut créer un fichier de `script`, donc un fichier manquant n'est une erreur que lorsque sa tâche va s'exécuter.

## Arrêter avec Ctrl-C

Appuyez sur Ctrl-C pour arrêter une tâche. Luna envoie le signal à la tâche et à tout ce qu'elle a démarré, et les tâches suivantes ne s'exécutent pas. `luna task` se termine par le même signal, donc un shell affiche le code de sortie `130` pour Ctrl-C. Une tâche peut lire le clavier ou changer le mode du terminal : luna lui donne le terminal pendant son exécution.

## Partir d'un nouveau projet

`luna init` écrit une tâche `check` avec les parties `fmt`, `lint` et `test`. Lancez `luna task check` avant un commit pour vérifier le format, les lints et les tests avec une seule commande.

## Voir aussi

- [Luna.toml](../reference/toml.md): les clés de `[tasks]`, avec leurs types et leurs règles.
- [La commande luna](../reference/cli.md): les options de `luna task`.
- [Configurer un projet](config.md): les autres réglages de `Luna.toml`.
