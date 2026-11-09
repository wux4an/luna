---
title: Escribir una aplicación de línea de comandos
order: 140
---

# Escribir una aplicación de línea de comandos

[`@std.cli`] construye un programa de línea de comandos a partir de una línea de uso y unas cuantas opciones. Escribe la ayuda, revisa los argumentos y avisa de un error de uso con el código de salida `2`. Esta guía empieza con un comando, añade subcomandos y luego lee las opciones con una función.

## Escribir un programa con un comando

[`cli.run`] ejecuta un programa que hace una sola cosa. Su línea de uso nombra los argumentos, y cada opción es un valor que la función lee de `ctx.flags`:

```lua no-run
local cli = require("@std.cli")

os.exit(cli.run("greet <name>", "Say hello", {
  loud = cli.flag("--loud", "shout"),
}, function(ctx)
  ctx:print(ctx.flags.loud and "HELLO %s!" or "Hello %s", ctx.args.name)
end))
```

Ejecuta el programa con `--help` para ver su uso:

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

Pasa los argumentos y las opciones después del nombre del script:

```sh
luna run greet.lua Ada --loud
```

```text
HELLO Ada!
```

## Añadir subcomandos

[`cli.app`] crea un programa con varios comandos. Cada llamada `app:command` añade un comando, con su línea de uso, su descripción y su función:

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

La ayuda lista los comandos, y el programa añade dos más: `completion` y `help`:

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

Un comando se ejecuta con sus argumentos. La opción `-t` se puede repetir, y cada valor entra en la lista `ctx.flags.tag`:

```sh
luna run notes.lua add "buy milk" -t home -t shop
```

```text
added "buy milk" with 2 tag(s)
```

## Leer los argumentos sin un programa

[`cli.parse`] lee una lista de argumentos y devuelve las opciones y los argumentos. No imprime la ayuda ni termina el proceso. Úsalo cuando un programa necesita su propio manejo de errores. El resultado es `nil` y un error cuando un argumento es incorrecto:

```lua
local cli = require("@std.cli")

local result, problem = cli.parse({ "-j", "4", "input.txt" }, {
  jobs = cli.int("-j, --jobs", "parallel jobs", { default = 1 }),
}, "<input>")

result.flags.jobs --> 4
result.args.input --> "input.txt"
```

## Revisar los valores de una opción

Cada tipo de opción revisa su valor. [`cli.int`] acepta `min` y `max`, y rechaza un valor fuera de ellos. [`cli.file`] y [`cli.dir`] revisan que la ruta exista. [`cli.choice`] lista los valores permitidos en la ayuda, y sugiere uno si hay una errata.

```lua no-run
local cli = require("@std.cli")

local port = cli.int("-p, --port", "port to listen on", { default = 8080, min = 1, max = 65535 })
local mode = cli.choice("--mode", "how to run", { "fast", "safe" })
```

## Qué puede salir mal

Los errores de uso imprimen un mensaje y la sugerencia, y salen con `2`. El programa nunca ejecuta su función cuando los argumentos son incorrectos.

```text
greet: missing argument <name>
Run 'greet --help' for usage.
```

Una opción que el programa no conoce da el mismo código de salida:

```text
greet: unknown flag --quite
Run 'greet --help' for usage.
```

Una errata en el nombre de un comando recibe una sugerencia:

```text
notes: unknown command 'lisst' (did you mean 'list'?)
Run 'notes --help' for usage.
```

## Ver también

- [`@std.cli`]: cada tipo de opción y las opciones de cada función.
- [Reiniciar en cada guardado](watch.md): cómo ejecutar un programa mientras lo cambias.
