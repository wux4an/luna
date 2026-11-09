---
title: Extrage sigur o arhivă zip
order: 100
---

# Extrage sigur o arhivă zip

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

[`archive.extract`] refuză numele care ies din directorul țintă și legăturile care indică în afara lui, deci o arhivă ostilă nu poate scrie în altă parte. Extragerea într-un director temporar propriu limitează și ce poate atinge o arhivă rea.
