---
title: Extrair um arquivo zip com segurança
order: 100
---

# Extrair um arquivo zip com segurança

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

[`archive.extract`] recusa nomes que saem do diretório de destino e links que apontam para fora dele, então um arquivo hostil não consegue gravar em outro lugar. Extrair em um diretório temporário próprio também limita o que um arquivo ruim poderia tocar.
