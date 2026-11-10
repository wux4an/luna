---
title: Errores
order: 70
---

# Errores

Al terminar esta página podrás lanzar y capturar errores, adjuntarles datos y seguir la convención de luna para los fallos esperados. Un error es una llamada a `error`, y `pcall` es el `try`.

## Lanzar y capturar

`error(value)` desenrolla la pila. El valor puede ser cualquier valor de Lua. `pcall(f, ...)` devuelve `true` y los resultados de `f`, o `false` y el valor del error. Un error que nadie captura detiene el script: luna imprime el mensaje y un traceback, y termina con un código distinto de cero.

```lua
pcall(error, "disk full", 0) --> false, "disk full"
pcall(function(a, b) return a + b end, 1, 2) --> true, 3
pcall(error, {code = 404}) --> false, {code = 404}
```

## Dónde apunta el mensaje

Para una cadena, `error` añade la posición de un lugar de la pila de llamadas, elegido por el segundo argumento. El nivel `1` (por defecto) es la línea que llamó a `error`. El nivel `2` es la línea que llamó a tu función, que es lo correcto para comprobar argumentos. El nivel `0` no añade nada:

```lua
local function check_port(port)
  if type(port) ~= "number" then error("port must be a number", 2) end
end

local ok, err = pcall(function() check_port("80") end)
err:match(":%d+: (.*)$") --> "port must be a number"
```

## `assert`

`assert(value, message)` devuelve todos sus argumentos cuando `value` es verdadero. Si no, lanza `message`, o `"assertion failed!"`:

```lua
assert(tonumber("42")) --> 42
assert(tonumber("x"), "not a number") --> error: not a number
assert(false) --> error: assertion failed!
```

## Manejadores y volver a lanzar

`xpcall(f, handler)` llama a `handler` en el lugar del error, antes de desenrollar la pila. Pasa `debug.traceback` para obtener la pila. En Lua 5.1, `xpcall` no pasa argumentos a `f`, así que envuelve la llamada. Para manejar un error solo en algunos casos, captúralo y vuélvelo a lanzar con nivel `0`:

```lua
local ok, trace = xpcall(function() error("config.toml is missing", 0) end, debug.traceback)
trace:find("stack traceback:", 1, true) ~= nil --> true

local function parse(text)
  local ok, err = pcall(function()
    if text == "" then error("empty input", 0) end
    return text
  end)
  if not ok then error("parse failed: " .. err, 0) end
  return err
end
parse("") --> error: parse failed: empty input
```

## Los fallos esperados devuelven un código

Una función que falla por una razón normal, como un archivo que no existe, no lanza un error. Devuelve `nil`, un mensaje y un código estable. luna llama a esto la convención de errores, y cada módulo de [`@std`](../std/index.md) la sigue. El código es para tu programa, y el mensaje es para las personas:

```lua
local fs = require("@std.fs")

local text, err, code = fs.read("does-not-exist.txt")
text --> nil
code --> "not_found"
err:match("^[^:]+") --> "fs.read"
```

Para detenerte ante un fallo, envuelve la llamada en `assert`; recibe el mensaje como segundo argumento:

```lua
local fs = require("@std.fs")
assert(fs.read("does-not-exist.txt")) --> error: fs.read: does-not-exist.txt
```

Un argumento incorrecto, como un número donde debería ir una ruta, es un fallo de tu código, así que la función lanza un error. [La biblioteca estándar](../concepts/std.md) explica la convención completa.

Siguiente: [Módulos y require](modules.md).
