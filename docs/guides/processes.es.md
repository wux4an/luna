---
title: Ejecutar otros programas
order: 190
---

# Ejecutar otros programas

[`@std.process`] ejecuta otros programas y lee lo que imprimen, o los inicia y se comunica con ellos mientras se ejecutan. Pasa el programa y sus argumentos como una lista. Los ejemplos de abajo ejecutan el propio `luna`, que siempre está disponible, así que pueden ejecutarse en las pruebas. Otros programas siguen el mismo patrón.

## Ejecutar un programa y leer su salida

[`process.run`] ejecuta un programa hasta su final y devuelve el resultado. El resultado tiene el código de salida en `code`, la salida en `stdout` y `stderr`, y la marca `ok`, que es `true` para el código `0`:

```lua
local process = require("@std.process")
local env = require("@std.env")

local result = assert(process.run({ env.executable(), "version" }))
result.ok --> true
result.stdout:match("^luna ") --> "luna "
```

Un programa que termina con otro código no es un error para [`process.run`]. Comprueba `ok` o `code`:

```lua
local process = require("@std.process")
local env = require("@std.env")

local result = assert(process.run({ env.executable(), "no-such-command" }))
result.ok --> false
result.code --> 2
```

[`process.output`] es la forma corta para un programa que tiene que terminar bien. Devuelve la salida, o `nil` con un mensaje y un código cuando el programa falla.

## Definir el directorio y un límite de tiempo

Pasa `cwd` para ejecutar el programa en otro directorio. Pasa `timeout` en segundos, y el programa se detiene cuando se acaba el tiempo. El resultado tiene entonces `timed_out` activo:

```lua no-run
local process = require("@std.process")

local result = assert(process.run({ "make", "-j4" }, { cwd = "build", timeout = 600 }))
if result.timed_out then
  print("the build took longer than 10 minutes")
end
```

## Comunicarse con un programa en ejecución

[`process.spawn`] inicia el programa y devuelve el control de inmediato. Con `stdin = "pipe"` y `stdout = "pipe"`, la entrada y la salida del programa son tuberías que el programa puede leer y escribir mientras se ejecuta. Espera al programa con `child:wait`:

```lua no-run
local process = require("@std.process")

local child = assert(process.spawn({ "sort" }, { stdin = "pipe", stdout = "pipe" }))
child:write("pear\napple\n")
child:close_stdin()
for line in child:lines() do print(line) end
child:wait()
```

## Qué puede salir mal

- `not_found`: el programa no está en `PATH`. Indica su ruta completa, o revisa cómo lo escribiste.
- `permission`: el archivo no es ejecutable. Revisa sus permisos con [`fs.stat`].
- Un programa que espera una entrada no termina. Da un valor a `stdin`, ciérralo, o pon un `timeout`.

```lua
local process = require("@std.process")

local result, message, code = process.run({ "no-such-program-xyz" })
result --> nil
code --> "not_found"
```

## Ver también

- [Ejecutar cosas al mismo tiempo](tasks.md): esperar a varios programas a la vez.
- [Leer, escribir y vigilar archivos](files.md): los archivos que un programa lee y escribe.
