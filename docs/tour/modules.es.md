---
title: Módulos y require
order: 60
---

# Módulos y require

Un módulo es un archivo de Lua que devuelve un valor, normalmente una tabla de funciones. `require` carga un módulo por su nombre, lo ejecuta una sola vez y guarda el resultado. Este archivo es un módulo:

```lua no-run
-- greet.lua
local greet = {}

--- Greets someone by name.
function greet.hello(name)
  return "Hello, " .. name .. "!"
end

return greet
```

Guárdalo junto a tu script. El script lo carga con `require("greet")`, que significa el archivo `greet.lua`. Un punto en el nombre es una carpeta: `require("util.text")` carga `util/text.lua`. Luna busca en la carpeta del script y en su carpeta `lib/`.

En un proyecto creado con [`luna init`](../start/project.md), `src/main.lua` carga `src/greet.lua` de la misma forma, porque ambos archivos están en `src/`.

## Carga única

El segundo `require` de un nombre no vuelve a ejecutar el archivo. Devuelve la tabla que creó la primera llamada:

```lua
local json = require("@std.json")
local again = require("@std.json")
json == again --> true
```

## Módulos estándar

Los módulos que vienen con luna se llaman `@std.<nombre>`. El nombre `std.<nombre>` es un alias del mismo módulo, así que ambas formas devuelven una sola tabla:

```lua
local json = require("@std.json")
local alias = require("std.json")
alias == json --> true
type(json.encode) --> "function"
```

Estas páginas escriben los módulos estándar como [`@std.json`] o [`@std.fs`]. Cada módulo tiene su propia página en la [biblioteca estándar](../std/index.md).

Siguiente: [Metatablas y objetos](objects.md).
