---
title: Módulos y require
order: 80
---

# Módulos y require

Al terminar esta página podrás dividir un programa en archivos, saber dónde busca luna esos archivos y ejecutar código en su propio entorno.

## Un módulo es un archivo que devuelve un valor

Un módulo es un archivo de Lua que devuelve un valor, normalmente una tabla de funciones. Las locales siguen privadas; solo la tabla devuelta es pública. No crees globales en un módulo.

```lua no-run
-- greet.lua
local greet = {}

function greet.hello(name)
  return "Hello, " .. name .. "!"
end

return greet
```

Guárdalo junto a tu script y cárgalo con `require("greet")`. Un punto en el nombre es un directorio: `require("util.text")` carga `util/text.lua`.

## Dónde busca luna

En `luna run`, luna busca en el directorio del script y en su directorio `lib/`, y en ningún otro lugar del disco. La búsqueda empieza en el script, no en tu directorio de trabajo. En un proyecto creado con [`luna init`](../start/project.md), `src/main.lua` carga `src/greet.lua` de la misma forma, y `luna test` añade el mismo directorio. [Proyectos y raíces](../concepts/roots.md) tiene los detalles. Un módulo que falta lanza un error que enumera los lugares buscados:

```lua
require("not_a_module") --> error: module 'not_a_module' not found
```

## Cargar una sola vez

La primera `require` ejecuta el archivo y guarda su resultado en `package.loaded`. Las llamadas siguientes devuelven el valor guardado. `package.preload` contiene funciones cargadoras que se ejecutan antes de cualquier búsqueda de archivos. Un módulo que no devuelve nada se guarda como `true`:

```lua
local loads = 0
package.preload["settings"] = function()
  loads = loads + 1
  return {port = 8080}
end

require("settings") == require("settings") --> true
loads --> 1
```

Dos módulos que se requieren mutuamente en un bucle reciben una tabla sin terminar: mueve el código compartido a un tercer módulo.

## Módulos estándar

Los módulos que trae luna son `@std.<name>`, y `std.<name>` es un alias del mismo módulo. En un binario creado con `luna build`, están dentro del binario. Cada módulo tiene una página en la [biblioteca estándar](../std/index.md):

```lua
local json = require("@std.json")
require("std.json") == json --> true
```

## Código desde cadenas y entornos

`loadstring(text, name)` compila un texto y devuelve una función, o `nil` y un mensaje. `loadfile` hace lo mismo con un archivo, y `dofile` también lo ejecuta. En Lua 5.1 toda función tiene un entorno: la tabla donde viven sus nombres globales (por defecto, `_G`). `setfenv(f, env)` lo cambia y `getfenv(f)` lo lee, así es como ejecutas código en un sandbox:

```lua
local chunk = assert(loadstring("answer = 42; return answer"))
local env = {}
setfenv(chunk, env)
chunk() --> 42
env.answer --> 42
answer --> nil
```

Un entorno vacío oculta todas las funciones, incluida `print`: copia en él los nombres que permitas. La función `module(name, ...)` de Lua 5.1 crea globales, y las versiones posteriores la quitaron. Devuelve una tabla en su lugar.

Siguiente: [Metatablas y objetos](objects.md).
