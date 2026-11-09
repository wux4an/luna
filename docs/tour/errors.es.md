---
title: Errores
order: 50
---

# Errores

`error` detiene el programa con un valor. Lo más habitual es que el valor sea un mensaje. `pcall` ejecuta una función y captura un error, así que el programa continúa:

```lua
local ok, err = pcall(error, "disk full", 0)
ok --> false
err --> "disk full"
```

El segundo argumento de `error` indica a qué apunta el mensaje. `0` no añade posición, como arriba. `1`, el valor por defecto, añade el archivo y la línea donde se llamó a `error`. `2` nombra a quien llamó. El valor puede ser cualquier valor de Lua, no solo una cadena:

```lua
local ok, e = pcall(error, {code = 404})
ok --> false
e.code --> 404
```

`xpcall` recibe un manejador en su lugar. El manejador se ejecuta cuando ocurre el error, y su resultado se convierte en el valor del error. En Lua 5.1, `xpcall` no pasa argumentos extra a la función, así que envuelve la llamada en una función:

```lua
local ok, msg = xpcall(function() error("boom", 0) end, function(e) return "handled: " .. e end)
ok --> false
msg --> "handled: boom"
```

## Comprobar un valor con assert

`assert(value, message)` devuelve `value` cuando es verdadero. Si no, lanza `message`. Úsalo cuando un fallo debe detener el programa:

```lua
assert(tonumber("42")) --> 42
assert(tonumber("x"), "not a number") --> error: not a number
```

## Los fallos esperados devuelven un código

Las funciones que pueden fallar por un motivo normal no lanzan un error. Devuelven `nil`, un mensaje y un código estable. luna lo llama la convención de error, y cada módulo de [`@std`](../std/index.md) la sigue. El código indica a tu programa qué hacer, y el mensaje es para las personas:

```lua
local fs = require("@std.fs")

local text, err, code = fs.read("does-not-exist.txt")
text --> nil
code --> "not_found"
err:match("^[^:]+") --> "fs.read"
```

Cuando no quieres tratar el caso, `assert` convierte el fallo en un error:

```lua
local fs = require("@std.fs")
assert(fs.read("does-not-exist.txt")) --> error: fs.read: does-not-exist.txt
```

Un argumento incorrecto, como un número donde debería ir una ruta, es un error en tu código. La función lanza un error por ello. [La biblioteca estándar](../concepts/std.md) explica la convención completa.

Siguiente: [Módulos y require](modules.md).
