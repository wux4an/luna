---
title: Scrivi un'app da riga di comando
order: 140
---

# Scrivi un'app da riga di comando

[`@std.cli`] costruisce un programma da riga di comando partendo da una riga di utilizzo e da alcune opzioni. Scrive l'aiuto, controlla gli argomenti e segnala un errore di utilizzo con codice di uscita `2`. Questa guida parte da un solo comando, aggiunge sottocomandi e poi legge le opzioni con una funzione.

## Scrivi un programma con un solo comando

[`cli.run`] esegue un programma che fa una cosa sola. La sua riga di utilizzo indica gli argomenti, e ogni opzione è un valore che la funzione legge da `ctx.flags`:

```lua no-run
local cli = require("@std.cli")

os.exit(cli.run("greet <name>", "Say hello", {
  loud = cli.flag("--loud", "shout"),
}, function(ctx)
  ctx:print(ctx.flags.loud and "HELLO %s!" or "Hello %s", ctx.args.name)
end))
```

Esegui il programma con `--help` per vedere il suo utilizzo:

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

Passa gli argomenti e le opzioni dopo il nome dello script:

```sh
luna run greet.lua Ada --loud
```

```text
HELLO Ada!
```

## Aggiungi sottocomandi

[`cli.app`] crea un programma con più comandi. Ogni chiamata `app:command` aggiunge un comando, con la sua riga di utilizzo, la sua descrizione e la sua funzione:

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

L'aiuto elenca i comandi, e il programma ne aggiunge altri due: `completion` e `help`:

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

Un comando viene eseguito con i suoi argomenti. L'opzione `-t` si può ripetere, e ogni valore finisce nella lista `ctx.flags.tag`:

```sh
luna run notes.lua add "buy milk" -t home -t shop
```

```text
added "buy milk" with 2 tag(s)
```

## Leggi gli argomenti senza un programma

[`cli.parse`] legge una lista di argomenti e restituisce le opzioni e gli argomenti. Non stampa l'aiuto e non termina il programma. Usalo quando il programma deve gestire gli errori da sé. Il risultato è `nil` e un errore quando un argomento è sbagliato:

```lua
local cli = require("@std.cli")

local result, problem = cli.parse({ "-j", "4", "input.txt" }, {
  jobs = cli.int("-j, --jobs", "parallel jobs", { default = 1 }),
}, "<input>")

result.flags.jobs --> 4
result.args.input --> "input.txt"
```

## Controlla i valori di un'opzione

Ogni tipo di opzione controlla il suo valore. [`cli.int`] accetta `min` e `max`, e rifiuta un valore fuori da questi limiti. [`cli.file`] e [`cli.dir`] controllano che il percorso esista. [`cli.choice`] elenca i valori ammessi nell'aiuto e suggerisce un valore in caso di refuso.

```lua no-run
local cli = require("@std.cli")

local port = cli.int("-p, --port", "port to listen on", { default = 8080, min = 1, max = 65535 })
local mode = cli.choice("--mode", "how to run", { "fast", "safe" })
```

## Cosa può andare storto

Gli errori di utilizzo stampano un messaggio, il suggerimento, e terminano con `2`. Il programma non esegue mai la sua funzione quando gli argomenti sono sbagliati.

```text
greet: missing argument <name>
Run 'greet --help' for usage.
```

Un'opzione che il programma non conosce dà lo stesso codice di uscita:

```text
greet: unknown flag --quite
Run 'greet --help' for usage.
```

Un refuso in un nome di comando riceve un suggerimento, come `did you mean 'list'?`:

```text
notes: unknown command 'lisst' (did you mean 'list'?)
Run 'notes --help' for usage.
```

## Vedi anche

- [`@std.cli`]: ogni tipo di opzione e le opzioni di ogni funzione.
- [Riavvia a ogni salvataggio](watch.md): come eseguire un programma mentre lo modifichi.
