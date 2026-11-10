---
title: Corrutines
order: 100
---

# Corrutines

Al final d'aquesta pàgina sabràs aturar i reprendre funcions, passar valors en tots dos sentits i escriure generadors. Una corrutina és una funció que pot aturar-se a mig camí i continuar més tard. Les corrutines s'executen d'una en una: res no s'executa en paral·lel.

## Reprendre i yield

`coroutine.create(f)` crea una corrutina sense executar-la. `coroutine.resume(co, ...)` la inicia o la continua. `coroutine.yield(...)` l'atura i envia valors a `resume`. Els valors del següent `resume` arriben a `yield`, i el valor final de retorn és l'últim resultat de `resume`:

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

## Estats

`coroutine.status` retorna `suspended` (creada, o aturada en un `yield`), `running`, `normal` (ha reprès una altra corrutina i n'espera el resultat) o `dead` (ha retornat o ha llançat un error). `coroutine.running()` retorna la corrutina actual, o `nil` al programa principal:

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

## Generadors

`coroutine.wrap(f)` retorna una funció en lloc d'una corrutina. Cada crida la reprèn, i cada `yield` esdevé un resultat. Això en fa un bon iterador per a `for`:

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

## Errors dins d'una corrutina

Un error atura la corrutina. `resume` retorna `false` i l'error, i la corrutina queda morta. Una funció creada amb `wrap` torna a llançar l'error a qui la crida:

```lua
local co = coroutine.create(function() error("failed", 0) end)
coroutine.resume(co) --> false, "failed"
coroutine.resume(co) --> false, "cannot resume dead coroutine"

local gen = coroutine.wrap(function() error("failed", 0) end)
gen() --> error: failed
```

## Yield a través de pcall

A Lua estàndard, un yield no pot travessar un `pcall`, un `xpcall` ni un metamètode: llança l'error "attempt to yield across metamethod/C-call boundary". El runtime de luna substitueix `pcall`, `xpcall` i `coroutine.resume` perquè un yield pugui travessar `pcall` i `xpcall`:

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

Una espera dins de la funció iteradora d'un `for` genèric, o dins d'un metamètode, continua fallant, perquè Lua els crida a través de C. Crida aquest iterador a mà.

## Esperar sense bloquejar

Les corrutines són el mecanisme que hi ha darrere de l'espera a luna. [`@std.async`](../std/concurrency.md) executa tasques que esperen fitxers, sockets i temporitzadors, i les altres tasques s'executen mentre una d'elles espera. [Concurrència](../concepts/async.md) explica com.

Següent: [Trampes de Lua 5.1](gotchas.md).
