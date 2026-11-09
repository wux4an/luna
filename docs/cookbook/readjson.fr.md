---
title: Lire un fichier JSON dans une table
order: 10
---

# Lire un fichier JSON dans une table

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

`json.decode` renvoie `nil` et un message pour un texte qui n'est pas du JSON, donc la recette vérifie le résultat avant de lire un champ. Un `null` dans le fichier devient [`json.null`], et non `nil`, donc sa clé reste dans la table.
