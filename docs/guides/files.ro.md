---
title: Citește, scrie și urmărește fișiere
order: 120
---

# Citește, scrie și urmărește fișiere

[`@std.fs`] citește și scrie fișiere, listează directoare și urmărește modificările. [`@std.path`] construiește și desparte căile pe care le folosește. Fiecare funcție care poate eșua returnează `nil`, un mesaj și un cod, deci verifică rezultatul înainte să îl folosești.

## Citește un fișier

[`fs.read`] returnează întregul fișier ca șir. Verifică primul rezultat, care este `nil` când apare o eroare:

```lua
local fs = require("@std.fs")
assert(fs.write("notes.txt", "buy milk\n"))

local text, err, code = fs.read("notes.txt")
text --> "buy milk\n"
```

Un fișier lipsă dă `nil`, un mesaj și codul `not_found`:

```lua
local fs = require("@std.fs")

local text, err, code = fs.read("missing.txt")
text --> nil
code --> "not_found"
```

## Scrie și adaugă

[`fs.write`] creează fișierul sau îi înlocuiește conținutul. [`fs.append`] adaugă la sfârșit. Cu `parents = true`, `fs.write` creează directoarele lipsă de deasupra fișierului:

```lua
local fs = require("@std.fs")
assert(fs.write("logs/app.log", "started\n", { parents = true }))
assert(fs.append("logs/app.log", "stopped\n"))
fs.read("logs/app.log") --> "started\nstopped\n"
```

Cu `atomic = true`, `fs.write` scrie un fișier temporar și îl redenumește peste cel țintă. Un cititor vede atunci textul vechi sau textul nou, niciodată o parte din fiecare.

## Citește un fișier linie cu linie

[`fs.lines`] returnează un iterator peste linii, fără caracterele de sfârșit de linie. O ultimă linie fără sfârșit de linie este inclusă:

```lua
local fs = require("@std.fs")
assert(fs.write("todo.txt", "write docs\nship it\n"))

local count = 0
for line in fs.lines("todo.txt") do
  count = count + 1
end
count --> 2
```

## Listează un director

[`fs.list`] returnează numele dintr-un director, sortate. [`fs.walk`] returnează fiecare intrare de sub un director, în adâncime, iar [`fs.glob`] returnează căile care se potrivesc cu un model:

```lua
local fs = require("@std.fs")
assert(fs.write("site/index.html", "<h1>Hi</h1>", { parents = true }))
assert(fs.write("site/about.html", "<h1>About</h1>"))

fs.list("site") --> {"about.html", "index.html"}
```

## Verifică o cale

[`fs.exists`] spune dacă o cale există. [`fs.is_file`] și [`fs.is_dir`] spun ce este. [`fs.stat`] returnează dimensiunea în octeți, ora modificării și tipul unei căi:

```lua
local fs = require("@std.fs")
assert(fs.write("data.bin", "12345"))

fs.exists("data.bin") --> true
fs.is_dir("data.bin") --> false
fs.stat("data.bin").size --> 5
```

## Construiește căi

[`path.join`] unește părțile cu `/` și curăță rezultatul. [`path.basename`], [`path.dirname`] și [`path.ext`] despart o cale:

```lua
local path = require("@std.path")

path.join("src", "lib/", "../main.lua") --> "src/main.lua"
path.basename("src/main.lua") --> "main.lua"
path.ext("src/main.lua") --> ".lua"
```

## Folosește un director temporar

[`fs.temp_dir`] creează un director pe care îl poate citi doar acest utilizator. Șterge-l cu [`fs.remove`] și `recursive = true` când se termină lucrul:

```lua
local fs = require("@std.fs")
local dir = assert(fs.temp_dir({ prefix = "work-" }))
assert(fs.write(dir .. "/scratch.txt", "temporary"))
assert(fs.remove(dir, { recursive = true }))
fs.exists(dir) --> false
```

## Urmărește modificările

[`fs.watch`] raportează fișierele și directoarele care se schimbă. Iteratorul său `events` așteaptă următorul lot de modificări, deci bucla de mai jos rulează până se oprește programul:

```lua no-run
local fs = require("@std.fs")
local watcher = assert(fs.watch({ "src", "Luna.toml" }, { recursive = true }))
for event in watcher:events() do
  print(event.kind, event.path)
end
```

Fiecare eveniment are un `kind` de `create`, `modify` sau `remove`, și `path`-ul care s-a schimbat. O salvare atomică este un `modify`.

## Ce poate merge prost

- `not_found`: calea nu există. Verifică-o înainte să o citești.
- `permission`: programul nu are voie să citească sau să scrie calea. Verifică permisiunile cu [`fs.stat`].
- `exists`: [`fs.mkdir`] a găsit o cale care există deja. Folosește `parents = true` ca să sari peste directoarele existente.

## Vezi și

- [Citește fișierele de configurare](settings.md): formatele fișierelor de configurare.
- [Repornește la fiecare salvare](watch.md): cum folosește `luna run --watch` același urmăritor.
