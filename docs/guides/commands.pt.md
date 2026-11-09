---
title: Escreva um aplicativo de linha de comando
order: 140
---

# Escreva um aplicativo de linha de comando

[`@std.cli`] monta um programa de linha de comando a partir de uma linha de uso e de algumas opções. Ele escreve a ajuda, verifica os argumentos e informa um erro de uso com o código de saída `2`. Este guia começa com um comando, acrescenta subcomandos e depois lê as opções com uma função.

## Escreva um programa com um comando

[`cli.run`] executa um programa que faz uma só coisa. A linha de uso nomeia os argumentos, e cada opção é um valor que a função lê de `ctx.flags`:

```lua no-run
local cli = require("@std.cli")

os.exit(cli.run("greet <name>", "Say hello", {
  loud = cli.flag("--loud", "shout"),
}, function(ctx)
  ctx:print(ctx.flags.loud and "HELLO %s!" or "Hello %s", ctx.args.name)
end))
```

Execute o programa com `--help` para ver o seu uso:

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

Passe os argumentos e as opções depois do nome do script:

```sh
luna run greet.lua Ada --loud
```

```text
HELLO Ada!
```

## Acrescente subcomandos

[`cli.app`] cria um programa com vários comandos. Cada chamada `app:command` acrescenta um comando, com a sua linha de uso, a sua descrição e a sua função:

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

A ajuda lista os comandos, e o programa acrescenta mais dois: `completion` e `help`:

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

Um comando roda com os seus argumentos. A opção `-t` pode se repetir, e cada valor vai para a lista `ctx.flags.tag`:

```sh
luna run notes.lua add "buy milk" -t home -t shop
```

```text
added "buy milk" with 2 tag(s)
```

## Leia os argumentos sem um programa

[`cli.parse`] lê uma lista de argumentos e retorna as opções e os argumentos. Ele não imprime a ajuda e não encerra o programa. Use-o quando o programa precisar tratar os erros por conta própria. O resultado é `nil` e um erro quando um argumento está errado:

```lua
local cli = require("@std.cli")

local result, problem = cli.parse({ "-j", "4", "input.txt" }, {
  jobs = cli.int("-j, --jobs", "parallel jobs", { default = 1 }),
}, "<input>")

result.flags.jobs --> 4
result.args.input --> "input.txt"
```

## Verifique os valores de uma opção

Cada tipo de opção verifica o seu valor. [`cli.int`] recebe `min` e `max`, e rejeita um valor fora deles. [`cli.file`] e [`cli.dir`] verificam se o caminho existe. [`cli.choice`] lista os valores permitidos na ajuda e sugere um quando há um erro de digitação.

```lua no-run
local cli = require("@std.cli")

local port = cli.int("-p, --port", "port to listen on", { default = 8080, min = 1, max = 65535 })
local mode = cli.choice("--mode", "how to run", { "fast", "safe" })
```

## O que pode dar errado

Erros de uso imprimem uma mensagem, a dica, e encerram com o código `2`. O programa nunca executa a sua função quando os argumentos estão errados.

```text
greet: missing argument <name>
Run 'greet --help' for usage.
```

Uma opção que o programa não conhece gera o mesmo código de saída:

```text
greet: unknown flag --quite
Run 'greet --help' for usage.
```

Um erro de digitação no nome de um comando recebe uma sugestão, como `did you mean 'list'?`:

```text
notes: unknown command 'lisst' (did you mean 'list'?)
Run 'notes --help' for usage.
```

## Veja também

- [`@std.cli`]: todos os tipos de opção e as opções de cada função.
- [Reinicie a cada salvamento](watch.md): como executar um programa enquanto você o altera.
