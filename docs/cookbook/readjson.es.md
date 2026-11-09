---
title: Lee un archivo JSON en una tabla
order: 10
---

# Lee un archivo JSON en una tabla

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

`json.decode` devuelve `nil` y un mensaje para un texto que no es JSON, así que la receta comprueba el resultado antes de leer un campo. Un `null` en el archivo se convierte en [`json.null`], no en `nil`, así que su clave se mantiene en la tabla.
