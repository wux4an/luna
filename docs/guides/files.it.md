---
title: Leggi, scrivi e osserva i file
order: 120
---

# Leggi, scrivi e osserva i file

[`@std.fs`] legge e scrive file, elenca directory e osserva i cambiamenti. [`@std.path`] costruisce e separa i percorsi che usa. Ogni funzione che può fallire restituisce `nil`, un messaggio e un codice, quindi controlla il risultato prima di usarlo.

## Leggi un file

[`fs.read`] restituisce l'intero file come stringa. Controlla il primo risultato, che è `nil` in caso di errore:

```lua
local fs = require("@std.fs")
assert(fs.write("notes.txt", "buy milk\n"))

local text, err, code = fs.read("notes.txt")
text --> "buy milk\n"
```

Un file mancante dà `nil`, un messaggio e il codice `not_found`:

```lua
local fs = require("@std.fs")

local text, err, code = fs.read("missing.txt")
text --> nil
code --> "not_found"
```

## Scrivi e aggiungi

[`fs.write`] crea il file o sostituisce il suo contenuto. [`fs.append`] aggiunge alla fine. Con `parents = true`, `fs.write` crea le directory mancanti sopra il file:

```lua
local fs = require("@std.fs")
assert(fs.write("logs/app.log", "started\n", { parents = true }))
assert(fs.append("logs/app.log", "stopped\n"))
fs.read("logs/app.log") --> "started\nstopped\n"
```

Con `atomic = true`, `fs.write` scrive un file temporaneo e lo rinomina sopra il bersaglio. Un lettore vede allora il testo vecchio o quello nuovo, mai una parte di ciascuno.

## Leggi un file riga per riga

[`fs.lines`] restituisce un iteratore sulle righe, senza i loro a capo. Un'ultima riga senza a capo è inclusa:

```lua
local fs = require("@std.fs")
assert(fs.write("todo.txt", "write docs\nship it\n"))

local count = 0
for line in fs.lines("todo.txt") do
  count = count + 1
end
count --> 2
```

## Elenca una directory

[`fs.list`] restituisce i nomi in una directory, ordinati. [`fs.walk`] restituisce ogni voce sotto una directory, in profondità, e [`fs.glob`] restituisce i percorsi che corrispondono a un pattern:

```lua
local fs = require("@std.fs")
assert(fs.write("site/index.html", "<h1>Hi</h1>", { parents = true }))
assert(fs.write("site/about.html", "<h1>About</h1>"))

fs.list("site") --> {"about.html", "index.html"}
```

## Controlla un percorso

[`fs.exists`] dice se un percorso esiste. [`fs.is_file`] e [`fs.is_dir`] dicono che cos'è. [`fs.stat`] restituisce la dimensione in byte, l'orario di modifica e il tipo di un percorso:

```lua
local fs = require("@std.fs")
assert(fs.write("data.bin", "12345"))

fs.exists("data.bin") --> true
fs.is_dir("data.bin") --> false
fs.stat("data.bin").size --> 5
```

## Costruisci percorsi

[`path.join`] unisce le sue parti con `/` e pulisce il risultato. [`path.basename`], [`path.dirname`] e [`path.ext`] separano un percorso:

```lua
local path = require("@std.path")

path.join("src", "lib/", "../main.lua") --> "src/main.lua"
path.basename("src/main.lua") --> "main.lua"
path.ext("src/main.lua") --> ".lua"
```

## Usa una directory temporanea

[`fs.temp_dir`] crea una directory che solo questo utente può leggere. Rimuovila con [`fs.remove`] e `recursive = true` quando il lavoro finisce:

```lua
local fs = require("@std.fs")
local dir = assert(fs.temp_dir({ prefix = "work-" }))
assert(fs.write(dir .. "/scratch.txt", "temporary"))
assert(fs.remove(dir, { recursive = true }))
fs.exists(dir) --> false
```

## Osserva i cambiamenti

[`fs.watch`] segnala i file e le directory che cambiano. Il suo iteratore `events` attende il prossimo gruppo di cambiamenti, quindi il ciclo qui sotto gira finché il programma non si ferma:

```lua no-run
local fs = require("@std.fs")
local watcher = assert(fs.watch({ "src", "Luna.toml" }, { recursive = true }))
for event in watcher:events() do
  print(event.kind, event.path)
end
```

Ogni evento ha un `kind` che vale `create`, `modify` o `remove`, e il `path` che è cambiato. Un salvataggio atomico è un `modify`.

## Cosa può andare storto

- `not_found`: il percorso non esiste. Controlla il percorso prima di leggerlo.
- `permission`: il programma non può leggere o scrivere il percorso. Controlla i permessi con [`fs.stat`].
- `exists`: [`fs.mkdir`] ha trovato un percorso che esiste già. Usa `parents = true` per saltare le directory esistenti.

## Vedi anche

- [Leggi i file di configurazione](settings.md): i formati dei file di configurazione.
- [Riavvia a ogni salvataggio](watch.md): come `luna run --watch` usa lo stesso osservatore.
