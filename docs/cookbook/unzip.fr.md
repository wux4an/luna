---
title: Extraire une archive zip en toute sécurité
order: 100
---

# Extraire une archive zip en toute sécurité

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

[`archive.extract`] refuse les noms qui sortent du dossier cible et les liens qui pointent en dehors, donc une archive malveillante ne peut pas écrire ailleurs. Extraire dans un dossier temporaire qui lui est propre limite aussi ce qu'une mauvaise archive peut toucher.
