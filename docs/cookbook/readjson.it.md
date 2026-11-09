---
title: Leggi un file JSON in una tabella
order: 10
---

# Leggi un file JSON in una tabella

```lua
local fs = require("@std.fs")
local json = require("@std.json")

-- A file to read: in a real program, this file already exists.
assert(fs.write("config.json", '{"port": 8080, "debug": false, "hosts": ["a", "b"]}\n'))

local text, err = fs.read("config.json")
if not text then error(err) end

local config, problem = json.decode(text)
if not config then error(problem) end

print(config.port, config.debug, #config.hosts)
```

```text
8080	false	2
```

`json.decode` restituisce `nil` e un messaggio per un testo che non è JSON, quindi la ricetta controlla il risultato prima di leggere un campo. Un `null` nel file diventa [`json.null`], non `nil`, quindi la sua chiave resta nella tabella.
