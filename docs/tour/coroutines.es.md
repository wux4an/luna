---
title: Corrutinas
order: 100
---

# Corrutinas

Al terminar esta página podrás pausar y reanudar funciones, pasar valores en ambos sentidos y escribir generadores. Una corrutina es una función que puede detenerse a medio camino y continuar después. Las corrutinas se ejecutan de una en una: nada se ejecuta en paralelo.

## `resume` y `yield`

`coroutine.create(f)` crea una corrutina sin ejecutarla. `coroutine.resume(co, ...)` la inicia o la continúa. `coroutine.yield(...)` la detiene y envía valores a `resume`. Los valores de la siguiente `resume` vuelven como resultado de `yield`, y el valor final de retorno es el último resultado de `resume`:

```lua
local co = coroutine.create(function(a, b)
  local c = coroutine.yield(a + b)
  return "got " .. c
end)

coroutine.resume(co, 1, 2) --> true, 3
coroutine.status(co) --> "suspended"
coroutine.resume(co, "x") --> true, "got x"
coroutine.status(co) --> "dead"
```

## Estados

`coroutine.status` devuelve `suspended` (creada, o detenida en un `yield`), `running`, `normal` (reanudó otra corrutina y espera) o `dead` (terminó o lanzó un error). `coroutine.running()` devuelve la corrutina actual, o `nil` en el programa principal:

```lua
local outer
outer = coroutine.create(function()
  local inner = coroutine.create(function() return coroutine.status(outer) end)
  local _, status_of_outer = coroutine.resume(inner)
  return status_of_outer, coroutine.status(coroutine.running())
end)
coroutine.resume(outer) --> true, "normal", "running"
coroutine.running() --> nil
```

## Generadores

`coroutine.wrap(f)` devuelve una función en lugar de una corrutina. Cada llamada la reanuda, y cada `yield` se convierte en un resultado. Eso la hace un buen iterador para `for`:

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

## Errores en una corrutina

Un error detiene la corrutina. `resume` devuelve `false` y el error, y la corrutina queda muerta. Una función creada con `wrap` vuelve a lanzar el error en quien la llama:

```lua
local co = coroutine.create(function() error("failed", 0) end)
coroutine.resume(co) --> false, "failed"
coroutine.resume(co) --> false, "cannot resume dead coroutine"

local gen = coroutine.wrap(function() error("failed", 0) end)
gen() --> error: failed
```

## `yield` a través de `pcall`

En Lua 5.1 estándar, un `yield` no puede cruzar un `pcall`, un `xpcall` ni un metamétodo: lanza «attempt to yield across metamethod/C-call boundary». El runtime de luna reemplaza `pcall`, `xpcall` y `coroutine.resume` para que un `yield` atraviese `pcall` y `xpcall`:

```lua no-run
local co = coroutine.wrap(function()
  local ok, value = pcall(function()
    local answer = coroutine.yield("waiting")
    return answer * 2
  end)
  return ok, value
end)

print(co()) --> waiting
print(co(21)) --> true 42
```

Una espera dentro de la función iteradora de un `for` genérico, o dentro de un metamétodo, sigue fallando, porque Lua llama a ambos a través de C. Llama a ese iterador a mano.

## Esperar sin bloquear

Las corrutinas son el mecanismo detrás de las esperas en luna. [`@std.async`](../std/concurrency.md) ejecuta tareas que esperan archivos, sockets y temporizadores, y las demás tareas se ejecutan mientras una espera. [Concurrencia](../concepts/async.md) explica cómo.

Siguiente: [Trampas de Lua 5.1](gotchas.md).
