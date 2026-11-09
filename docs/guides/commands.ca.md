---
title: Escriu una app de línia d'ordres
order: 140
---

# Escriu una app de línia d'ordres

[`@std.cli`] construeix un programa de línia d'ordres a partir d'una línia d'ús i d'uns quants indicadors. Escriu l'ajuda, comprova els arguments i informa d'un error d'ús amb el codi de sortida `2`. Aquesta guia comença amb una sola ordre, afegeix subordres i després llegeix els indicadors amb una funció.

## Escriu un programa amb una ordre

[`cli.run`] executa un programa que fa una sola cosa. La seva línia d'ús anomena els arguments, i cada indicador és un valor que la funció llegeix de `ctx.flags`:

```lua no-run
local cli = require("@std.cli")

os.exit(cli.run("greet <name>", "Say hello", {
  loud = cli.flag("--loud", "shout"),
}, function(ctx)
  ctx:print(ctx.flags.loud and "HELLO %s!" or "Hello %s", ctx.args.name)
end))
```

Executa el programa amb `--help` per veure'n l'ús:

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

Passa els arguments i els indicadors després del nom del script:

```sh
luna run greet.lua Ada --loud
```

```text
HELLO Ada!
```

## Afegeix subordres

[`cli.app`] crea un programa amb diverses ordres. Cada crida `app:command` afegeix una ordre, amb la seva línia d'ús, la seva descripció i la seva funció:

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

L'ajuda enumera les ordres, i el programa n'afegeix dues més: `completion` i `help`:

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

Una ordre s'executa amb els seus arguments. L'indicador `-t` es pot repetir, i cada valor va a la llista `ctx.flags.tag`:

```sh
luna run notes.lua add "buy milk" -t home -t shop
```

```text
added "buy milk" with 2 tag(s)
```

## Llegeix els arguments sense un programa

[`cli.parse`] llegeix una llista d'arguments i retorna els indicadors i els arguments. No imprimeix l'ajuda i no surt. Fes-lo servir quan un programa necessita tractar els errors pel seu compte. El resultat és `nil` i un error quan un argument és incorrecte:

```lua
local cli = require("@std.cli")

local result, problem = cli.parse({ "-j", "4", "input.txt" }, {
  jobs = cli.int("-j, --jobs", "parallel jobs", { default = 1 }),
}, "<input>")

result.flags.jobs --> 4
result.args.input --> "input.txt"
```

## Comprova els valors d'un indicador

Cada tipus d'indicador comprova el seu valor. [`cli.int`] rep `min` i `max`, i rebutja un valor fora d'aquests límits. [`cli.file`] i [`cli.dir`] comproven que el camí existeix. [`cli.choice`] enumera els valors permesos a l'ajuda, i en suggereix un si hi ha una errada de escriptura:

```lua no-run
local cli = require("@std.cli")

local port = cli.int("-p, --port", "port to listen on", { default = 8080, min = 1, max = 65535 })
local mode = cli.choice("--mode", "how to run", { "fast", "safe" })
```

## Què pot sortir malament

Els errors d'ús imprimeixen un missatge, la pista i surten amb `2`. El programa mai no executa la seva funció quan els arguments són incorrectes:

```text
greet: missing argument <name>
Run 'greet --help' for usage.
```

Un indicador que el programa no coneix dona el mateix codi de sortida:

```text
greet: unknown flag --quite
Run 'greet --help' for usage.
```

Una errada de escriptura en el nom d'una ordre rep un suggeriment, com `did you mean 'list'?`:

```text
notes: unknown command 'lisst' (did you mean 'list'?)
Run 'notes --help' for usage.
```

## Vegeu també

- [`@std.cli`]: cada tipus d'indicador i les opcions de cada funció.
- [Reinicia a cada desat](watch.md): com executar un programa mentre el canvies.
