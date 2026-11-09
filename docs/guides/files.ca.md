---
title: Llegeix, escriu i vigila fitxers
order: 120
---

# Llegeix, escriu i vigila fitxers

[`@std.fs`] llegeix i escriu fitxers, enumera directoris i vigila els canvis. [`@std.path`] construeix i separa els camins que fa servir. Cada funció que pot fallar retorna `nil`, un missatge i un codi, així que revisa el resultat abans d'usar-lo.

## Llegeix un fitxer

[`fs.read`] retorna tot el fitxer com a cadena. Revisa el primer resultat, que és `nil` quan falla:

```lua
local fs = require("@std.fs")
assert(fs.write("notes.txt", "buy milk\n"))

local text, err, code = fs.read("notes.txt")
text --> "buy milk\n"
```

Un fitxer que no existeix dona `nil`, un missatge i el codi `not_found`:

```lua
local fs = require("@std.fs")

local text, err, code = fs.read("missing.txt")
text --> nil
code --> "not_found"
```

## Escriu i afegeix

[`fs.write`] crea el fitxer o substitueix el seu contingut. [`fs.append`] afegeix al final. Amb `parents = true`, `fs.write` crea els directoris que falten sobre el fitxer:

```lua
local fs = require("@std.fs")
assert(fs.write("logs/app.log", "started\n", { parents = true }))
assert(fs.append("logs/app.log", "stopped\n"))
fs.read("logs/app.log") --> "started\nstopped\n"
```

Amb `atomic = true`, `fs.write` escriu un fitxer temporal i el reanomena sobre el destí. Un lector veu aleshores el text antic o el text canviat, mai una part de cada.

## Llegeix un fitxer línia per línia

[`fs.lines`] retorna un iterador sobre les línies, sense els seus salts de línia. Una última línia sense salt de línia també s'inclou:

```lua
local fs = require("@std.fs")
assert(fs.write("todo.txt", "write docs\nship it\n"))

local count = 0
for line in fs.lines("todo.txt") do
  count = count + 1
end
count --> 2
```

## Enumera un directori

[`fs.list`] retorna els noms d'un directori, ordenats. [`fs.walk`] retorna cada entrada per sota d'un directori, en profunditat primer, i [`fs.glob`] retorna els camins que coincideixen amb un patró:

```lua
local fs = require("@std.fs")
assert(fs.write("site/index.html", "<h1>Hi</h1>", { parents = true }))
assert(fs.write("site/about.html", "<h1>About</h1>"))

fs.list("site") --> {"about.html", "index.html"}
```

## Revisa un camí

[`fs.exists`] indica si un camí existeix. [`fs.is_file`] i [`fs.is_dir`] indiquen què és. [`fs.stat`] retorna la mida en bytes, l'hora de modificació i el tipus d'un camí:

```lua
local fs = require("@std.fs")
assert(fs.write("data.bin", "12345"))

fs.exists("data.bin") --> true
fs.is_dir("data.bin") --> false
fs.stat("data.bin").size --> 5
```

## Construeix camins

[`path.join`] uneix les seves parts amb `/` i neteja el resultat. [`path.basename`], [`path.dirname`] i [`path.ext`] separen un camí:

```lua
local path = require("@std.path")

path.join("src", "lib/", "../main.lua") --> "src/main.lua"
path.basename("src/main.lua") --> "main.lua"
path.ext("src/main.lua") --> ".lua"
```

## Fes servir un directori temporal

[`fs.temp_dir`] crea un directori que només pot llegir aquest usuari. Elimina'l amb [`fs.remove`] i `recursive = true` quan acabi el treball:

```lua
local fs = require("@std.fs")
local dir = assert(fs.temp_dir({ prefix = "work-" }))
assert(fs.write(dir .. "/scratch.txt", "temporary"))
assert(fs.remove(dir, { recursive = true }))
fs.exists(dir) --> false
```

## Vigila els canvis

[`fs.watch`] informa dels fitxers i directoris que canvien. El seu iterador `events` espera el següent lot de canvis, així que el bucle següent s'executa fins que el programa s'atura:

```lua no-run
local fs = require("@std.fs")
local watcher = assert(fs.watch({ "src", "Luna.toml" }, { recursive = true }))
for event in watcher:events() do
  print(event.kind, event.path)
end
```

Cada esdeveniment té un `kind` de `create`, `modify` o `remove`, i el `path` que ha canviat. Un desat atòmic és un `modify`.

## Què pot sortir malament

- `not_found`: el camí no existeix. Revisa el camí abans de llegir-lo.
- `permission`: el programa no pot llegir o escriure el camí. Revisa els permisos amb [`fs.stat`].
- `exists`: [`fs.mkdir`] ha trobat un camí que ja existeix. Fes servir `parents = true` per saltar els directoris existents.

## Vegeu també

- [Llegeix fitxers de configuració](settings.md): els formats dels fitxers de configuració.
- [Reinicia a cada desat](watch.md): com `luna run --watch` fa servir el mateix vigilant.
