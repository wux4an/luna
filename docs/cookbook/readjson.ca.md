---
title: Llegeix un fitxer JSON en una taula
order: 10
---

# Llegeix un fitxer JSON en una taula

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

`json.decode` retorna `nil` i un missatge per a un text que no és JSON, de manera que la recepta comprova el resultat abans de llegir un camp. Un `null` del fitxer es converteix en [`json.null`], no en `nil`, de manera que la seva clau es manté a la taula.
