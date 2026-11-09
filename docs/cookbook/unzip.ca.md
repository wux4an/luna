---
title: Extreu un arxiu zip de manera segura
order: 100
---

# Extreu un arxiu zip de manera segura

```lua
local archive = require("@std.archive")
local fs = require("@std.fs")

assert(fs.write("notes/todo.txt", "buy milk\n", { parents = true }))
assert(archive.create("notes.zip", { "notes" }))

local dir = assert(fs.temp_dir({ prefix = "unzip-" }))
local report, problem = archive.extract("notes.zip", dir)
assert(report, problem)
io.write(assert(fs.read(dir .. "/notes/todo.txt")))
fs.remove(dir, { recursive = true })
```

```text
buy milk
```

[`archive.extract`] es nega a noms que surten del directori de destinació, i a enllaços que apunten fora d'ell, de manera que un arxiu hostil no pot escriure en cap altre lloc. Extreure en un directori temporal propi també limita el que un arxiu dolent podria tocar.
