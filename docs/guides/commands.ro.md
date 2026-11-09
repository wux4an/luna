---
title: Scrie o aplicație de linie de comandă
order: 140
---

# Scrie o aplicație de linie de comandă

[`@std.cli`] construiește un program de linie de comandă dintr-o linie de utilizare și câteva opțiuni. Scrie ajutorul, verifică argumentele și raportează o eroare de utilizare cu codul de ieșire `2`. Acest ghid pornește cu o singură comandă, adaugă subcomenzi și apoi citește opțiunile cu o funcție.

## Scrie un program cu o comandă

[`cli.run`] rulează un program care face un singur lucru. Linia lui de utilizare numește argumentele, iar fiecare opțiune este o valoare pe care funcția o citește din `ctx.flags`:

```lua no-run
local cli = require("@std.cli")

os.exit(cli.run("greet <name>", "Say hello", {
  loud = cli.flag("--loud", "shout"),
}, function(ctx)
  ctx:print(ctx.flags.loud and "HELLO %s!" or "Hello %s", ctx.args.name)
end))
```

Rulează programul cu `--help` ca să vezi utilizarea:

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

Pune argumentele și opțiunile după numele scriptului:

```sh
luna run greet.lua Ada --loud
```

```text
HELLO Ada!
```

## Adaugă subcomenzi

[`cli.app`] face un program cu mai multe comenzi. Fiecare apel `app:command` adaugă o comandă, cu linia ei de utilizare, descrierea și funcția:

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

Ajutorul listează comenzile, iar programul adaugă alte două: `completion` și `help`:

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

O comandă rulează cu argumentele ei. Opțiunea `-t` poate fi repetată, iar fiecare valoare intră în lista `ctx.flags.tag`:

```sh
luna run notes.lua add "buy milk" -t home -t shop
```

```text
added "buy milk" with 2 tag(s)
```

## Citește argumentele fără un program

[`cli.parse`] citește o listă de argumente și returnează opțiunile și argumentele. Nu afișează ajutorul și nu iese din program. Folosește-o când programul are propria gestionare a erorilor. Rezultatul este `nil` și o eroare când un argument este greșit:

```lua
local cli = require("@std.cli")

local result, problem = cli.parse({ "-j", "4", "input.txt" }, {
  jobs = cli.int("-j, --jobs", "parallel jobs", { default = 1 }),
}, "<input>")

result.flags.jobs --> 4
result.args.input --> "input.txt"
```

## Verifică valorile unei opțiuni

Fiecare tip de opțiune își verifică valoarea. [`cli.int`] primește `min` și `max` și respinge o valoare în afara lor. [`cli.file`] și [`cli.dir`] verifică dacă calea există. [`cli.choice`] listează în ajutor valorile permise și sugerează una când există o greșeală de scriere.

```lua no-run
local cli = require("@std.cli")

local port = cli.int("-p, --port", "port to listen on", { default = 8080, min = 1, max = 65535 })
local mode = cli.choice("--mode", "how to run", { "fast", "safe" })
```

## Ce poate merge prost

Erorile de utilizare afișează un mesaj și indiciul, apoi ies cu `2`. Programul nu își rulează niciodată funcția când argumentele sunt greșite.

```text
greet: missing argument <name>
Run 'greet --help' for usage.
```

O opțiune pe care programul nu o cunoaște dă același cod de ieșire:

```text
greet: unknown flag --quite
Run 'greet --help' for usage.
```

O greșeală de scriere într-un nume de comandă primește o sugestie, cum ar fi `did you mean 'list'?`:

```text
notes: unknown command 'lisst' (did you mean 'list'?)
Run 'notes --help' for usage.
```

## Vezi și

- [`@std.cli`]: fiecare tip de opțiune și opțiunile fiecărei funcții.
- [Repornește la fiecare salvare](watch.md): cum rulezi un program în timp ce îl modifici.
