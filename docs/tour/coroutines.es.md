---
title: Corrutinas
order: 80
---

# Corrutinas

Una corrutina es una función que puede detenerse a mitad de camino y continuar después. Se detiene con `coroutine.yield`, y envía valores hacia afuera. `coroutine.resume` la continúa y envía valores hacia adentro. Las corrutinas se ejecutan de una en una: nada se ejecuta en paralelo con ellas.

```lua
local co = coroutine.create(function(a, b)
  local c = coroutine.yield(a + b)
  return "got " .. c
end)

local ok, sum = coroutine.resume(co, 1, 2)
ok --> true
sum --> 3
coroutine.status(co) --> "suspended"

local done, text = coroutine.resume(co, "x")
text --> "got x"
coroutine.status(co) --> "dead"
```

El primer `resume` inicia la función con `1` y `2`. La función cede `3`. El segundo `resume` envía `"x"` de vuelta como resultado de `yield`, y la función termina.

## Generadores

`coroutine.wrap` devuelve una función en lugar de una corrutina. Cada llamada reanuda la corrutina, y cada `yield` se convierte en un resultado. Cuando la función termina, la llamada no devuelve nada. Eso hace que la función envuelta sea un buen iterador para `for`:

```lua
local function range(n)
  return coroutine.wrap(function()
    for i = 1, n do coroutine.yield(i) end
  end)
end

local out = {}
for i in range(4) do out[#out + 1] = i end
table.concat(out, " ") --> "1 2 3 4"
```

## Errores y corrutinas muertas

Un error dentro de una corrutina la detiene, y `resume` devuelve `false` con el error. Una corrutina muerta no puede reanudarse:

```lua
local co = coroutine.create(function() error("failed", 0) end)
local ok, err = coroutine.resume(co)
ok --> false
err --> "failed"
select(2, coroutine.resume(co)) --> "cannot resume dead coroutine"
```

## Esperar sin bloquear

Una corrutina es el mecanismo detrás de las esperas en luna. [`@std.async`] ejecuta tareas que esperan archivos, sockets y temporizadores, y las otras tareas se ejecutan mientras una espera. No escribes el planificador tú mismo. [Concurrencia](../concepts/async.md) explica cómo funcionan las tareas y dónde una espera no puede ocurrir.

Siguiente: [Trampas de Lua 5.1](gotchas.md).
