---
title: Extrae un archivo zip de forma segura
order: 100
---

# Extrae un archivo zip de forma segura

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

[`archive.extract`] rechaza los nombres que salen del directorio de destino y los enlaces que apuntan fuera de él, así que un archivo hostil no puede escribir en otro lugar. Extraer en un directorio temporal propio también limita lo que un archivo malicioso podría tocar.
