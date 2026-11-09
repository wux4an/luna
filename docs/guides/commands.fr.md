---
title: Écrire une application en ligne de commande
order: 140
---

# Écrire une application en ligne de commande

[`@std.cli`] construit un programme en ligne de commande à partir d'une ligne d'usage et de quelques options. Il écrit l'aide, vérifie les arguments et signale une erreur d'usage avec le code de sortie `2`. Ce guide commence par une seule commande, ajoute des sous-commandes, puis lit les options avec une fonction.

## Écrire un programme avec une seule commande

[`cli.run`] lance un programme qui ne fait qu'une chose. Sa ligne d'usage nomme les arguments, et chaque option est une valeur que la fonction lit dans `ctx.flags` :

```lua no-run
local cli = require("@std.cli")

os.exit(cli.run("greet <name>", "Say hello", {
  loud = cli.flag("--loud", "shout"),
}, function(ctx)
  ctx:print(ctx.flags.loud and "HELLO %s!" or "Hello %s", ctx.args.name)
end))
```

Lancez le programme avec `--help` pour voir son usage :

```sh
luna run greet.lua --help
```

```text
Say hello

Usage: greet [options] <name>

Options:
  --loud      shout
  -h, --help  show this help
```

Passez les arguments et les options après le nom du script :

```sh
luna run greet.lua Ada --loud
```

```text
HELLO Ada!
```

## Ajouter des sous-commandes

[`cli.app`] crée un programme avec plusieurs commandes. Chaque appel `app:command` ajoute une commande, avec sa ligne d'usage, sa description et sa fonction :

```lua no-run
local cli = require("@std.cli")

local app = cli.app("notes", "Keep notes in plain files.", { version = "1.2.0" })

app:command("add <text>", "Add a note", {
  tag = cli.strings("-t, --tag", "a tag"),
}, function(ctx)
  ctx:print("added %q with %d tag(s)", ctx.args.text, #ctx.flags.tag)
end)

app:command("list", "List the notes", {}, function(ctx)
  ctx:print("no notes yet")
end)

os.exit(app:run())
```

L'aide liste les commandes, et le programme en ajoute deux : `completion` et `help` :

```sh
luna run notes.lua --help
```

```text
Keep notes in plain files.

Usage: notes <command> [options]

Commands:
  add          Add a note
  list         List the notes
  completion   Print a shell completion script (bash, zsh, fish)
  help         Show the help of a command

Options:
  -h, --help     show this help
  -V, --version  show the version
```

Une commande s'exécute avec ses arguments. L'option `-t` peut être répétée, et chaque valeur va dans la liste `ctx.flags.tag` :

```sh
luna run notes.lua add "buy milk" -t home -t shop
```

```text
added "buy milk" with 2 tag(s)
```

## Lire les arguments sans programme

[`cli.parse`] lit une liste d'arguments et renvoie les options et les arguments. Elle n'affiche pas l'aide et ne quitte pas le programme. Utilisez-la quand un programme gère lui-même ses erreurs. Le résultat est `nil` et une erreur quand un argument est faux :

```lua
local cli = require("@std.cli")

local result, problem = cli.parse({ "-j", "4", "input.txt" }, {
  jobs = cli.int("-j, --jobs", "parallel jobs", { default = 1 }),
}, "<input>")

result.flags.jobs --> 4
result.args.input --> "input.txt"
```

## Vérifier les valeurs d'une option

Chaque type d'option vérifie sa valeur. [`cli.int`] prend `min` et `max`, et refuse une valeur hors de ces bornes. [`cli.file`] et [`cli.dir`] vérifient que le chemin existe. [`cli.choice`] liste les valeurs permises dans l'aide, et propose une valeur en cas de faute de frappe.

```lua no-run
local cli = require("@std.cli")

local port = cli.int("-p, --port", "port to listen on", { default = 8080, min = 1, max = 65535 })
local mode = cli.choice("--mode", "how to run", { "fast", "safe" })
```

## Ce qui peut mal tourner

Les erreurs d'usage affichent un message et l'astuce, puis sortent avec `2`. Le programme n'exécute jamais sa fonction quand les arguments sont faux.

```text
greet: missing argument <name>
Run 'greet --help' for usage.
```

Une option que le programme ne connaît pas donne le même code de sortie :

```text
greet: unknown flag --quite
Run 'greet --help' for usage.
```

Une faute de frappe dans un nom de commande donne une suggestion, comme `did you mean 'list'?` :

```text
notes: unknown command 'lisst' (did you mean 'list'?)
Run 'notes --help' for usage.
```

## Voir aussi

- [`@std.cli`] : chaque type d'option et les options de chaque fonction.
- [Redémarrer à chaque enregistrement](watch.md) : comment lancer un programme pendant que vous le modifiez.
