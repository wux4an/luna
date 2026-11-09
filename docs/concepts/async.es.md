---
title: Concurrencia
order: 60
---

# Concurrencia

Luna ejecuta tareas con [`@std.async`]. Una tarea es una función que puede esperar algo, como un temporizador, un archivo, un socket u otro programa, mientras otras tareas siguen ejecutándose. Las tareas corren en un solo hilo, a menos que inicies un hilo a propósito con [`async.thread`]. Escribes código que se lee de arriba abajo, y una espera se ve como una llamada normal.

El diseño tiene tres partes. Cada una responde a un problema que otros sistemas resuelven de otra manera.

## Las esperas ejecutan las demás tareas

Una función que espera conserva su firma habitual, dentro de una tarea y fuera de una. `time.sleep` es un ejemplo, y [`@std.process`] y [`@std.net`] esperan de la misma manera. Cuando tu código principal espera, luna ejecuta las demás tareas hasta que la espera termina. No escribes un bucle de eventos. Algunos lenguajes marcan estas funciones con una palabra clave, como `async`. Lua no tiene esa palabra clave, así que luna mantiene la función tal como es.

## Los grupos terminan sus tareas

El `group` de [`@std.async`] inicia tareas y espera hasta que todas terminan. Devuelve sus resultados en el orden en que las iniciaste, no en el orden en que terminaron:

```lua
local async = require("@std.async")
local time = require("@std.time")

local results = async.group(function(g)
  g:spawn(function() time.sleep(0.2) return "slow" end)
  g:spawn(function() time.sleep(0.05) return "fast" end)
end)
results[1] --> "slow"
results[2] --> "fast"
```

Cuando una tarea falla, el grupo cancela las demás y lanza el error. Una tarea hermana que espera cinco segundos no retrasa el fallo. La misma regla impide que una tarea sobreviva al código que la inició.

[`async.timeout`] ejecuta una función con un límite de tiempo. Devuelve `nil`, un mensaje y el código `timeout` cuando se agota el tiempo:

```lua
local async = require("@std.async")
local time = require("@std.time")

local value, message, code = async.timeout(0.05, function() time.sleep(1) return "late" end)
value --> nil
code --> "timeout"
```

## Dónde puede ocurrir una espera

Una espera funciona dentro de una tarea, dentro de una corrutina y dentro de `pcall`. El runtime de luna deja que una espera atraviese `pcall` y `coroutine.wrap`, así que un `pcall` alrededor de una espera no la detiene:

```lua
local async = require("@std.async")
local time = require("@std.time")

local results = async.group(function(g)
  g:spawn(function()
    local ok, value = pcall(function()
      time.sleep(0.05)
      return "waited"
    end)
    return value
  end)
end)
results[1] --> "waited"
```

Una espera no puede ocurrir dentro del iterador de un bucle `for` genérico, ni dentro de un metamétodo. Lua 5.1 llama a esos elementos desde C, y una llamada desde C no puede ceder el control. Luna informa del problema con un mensaje claro:

```lua
local async = require("@std.async")
local time = require("@std.time")

local function next_item()
  time.sleep(0.01)
  return nil
end

async.group(function(g)
  g:spawn(function()
    for _ in next_item do end
  end)
end) --> error: cannot wait inside a for iterator
```

La solución es llamar tú mismo al iterador, en un bucle `while`, para que la espera ocurra en código normal.

Consulta también: [Corrutinas](../tour/coroutines.md) para el mecanismo que hay debajo, y [Esperas a través de pcall](../curiosities/yields.md) para saber cómo luna deja que una espera atraviese `pcall`.
