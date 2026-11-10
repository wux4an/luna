---
title: Coroutine
order: 100
---

# Coroutine

Alla fine di questa pagina sai sospendere e riprendere funzioni, passare valori in entrambe le direzioni, e scrivere generatori. Una coroutine è una funzione che può fermarsi a metà e continuare più tardi. Le coroutine girano una alla volta: niente gira in parallelo.

## Resume e yield

`coroutine.create(f)` crea una coroutine senza eseguirla. `coroutine.resume(co, ...)` la avvia o la riprende. `coroutine.yield(...)` la sospende e invia valori a `resume`. I valori del `resume` successivo tornano da `yield`, e il valore di ritorno finale è l'ultimo risultato di `resume`:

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

## Stati

`coroutine.status` restituisce `suspended` (creata, oppure ferma a uno `yield`), `running`, `normal` (ha ripreso un'altra coroutine e attende) oppure `dead` (è ritornata o ha sollevato un errore). `coroutine.running()` restituisce la coroutine corrente, o `nil` nel programma principale:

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

## Generatori

`coroutine.wrap(f)` restituisce una funzione invece di una coroutine. Ogni chiamata la riprende, e ogni `yield` diventa un risultato. È un buon iteratore per `for`:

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

## Errori in una coroutine

Un errore ferma la coroutine. `resume` restituisce `false` e l'errore, e la coroutine è morta. Una funzione creata da `wrap` solleva di nuovo l'errore nel chiamante:

```lua
local co = coroutine.create(function() error("failed", 0) end)
coroutine.resume(co) --> false, "failed"
coroutine.resume(co) --> false, "cannot resume dead coroutine"

local gen = coroutine.wrap(function() error("failed", 0) end)
gen() --> error: failed
```

## Yield attraverso pcall

Nel Lua 5.1 standard, uno `yield` non può attraversare un `pcall`, un `xpcall` o un metametodo: solleva "attempt to yield across metamethod/C-call boundary". Il runtime di luna sostituisce `pcall`, `xpcall` e `coroutine.resume` in modo che uno `yield` attraversi `pcall` e `xpcall`:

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

Un'attesa dentro la funzione iteratore di un `for` generico, o dentro un metametodo, fallisce ancora, perché Lua chiama entrambi tramite C. Chiama a mano un iteratore del genere.

## Attendere senza bloccare

Le coroutine sono il meccanismo alla base dell'attesa in luna. [`@std.async`](../std/concurrency.md) esegue task che attendono file, socket e timer, e mentre uno attende gli altri task girano. [Concorrenza](../concepts/async.md) spiega come.

Avanti: [Trappole di Lua 5.1](gotchas.md).
