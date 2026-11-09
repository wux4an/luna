---
title: Estrai un archivio zip in sicurezza
order: 100
---

# Estrai un archivio zip in sicurezza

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

[`archive.extract`] rifiuta i nomi che escono dalla directory di destinazione e i link che puntano al di fuori di essa, quindi un archivio ostile non può scrivere altrove. Estrarre in una directory temporanea tutta sua limita anche ciò che un archivio cattivo potrebbe toccare.
