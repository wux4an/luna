---
title: Coroutine
order: 80
---

# Coroutine

Una coroutine è una funzione che può fermarsi a metà e continuare più tardi. Si ferma con `coroutine.yield` e passa valori all'esterno. `coroutine.resume` la fa continuare e passa valori dentro. Le coroutine girano una alla volta: nulla gira in parallelo con loro.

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

La prima `resume` avvia la funzione con `1` e `2`. La funzione cede `3`. La seconda `resume` rimanda `"x"` come risultato di `yield`, e la funzione ritorna.

## Generatori

`coroutine.wrap` restituisce una funzione invece di una coroutine. Ogni chiamata fa continuare la coroutine, e ogni `yield` diventa un risultato. Quando la funzione termina, la chiamata non restituisce nulla. Questo rende la funzione avvolta un buon iteratore per `for`:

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

## Errori e coroutine morte

Un errore dentro una coroutine la ferma, e `resume` restituisce `false` con l'errore. Una coroutine morta non può essere ripresa:

```lua
local co = coroutine.create(function() error("failed", 0) end)
local ok, err = coroutine.resume(co)
ok --> false
err --> "failed"
select(2, coroutine.resume(co)) --> "cannot resume dead coroutine"
```

## Attendere senza bloccare

Una coroutine è il meccanismo dietro l'attesa in luna. [`@std.async`] esegue task che attendono file, socket e timer, e gli altri task girano mentre uno attende. Lo scheduler non va scritto a mano. [Concorrenza](../concepts/async.md) spiega come funzionano i task, e dove un'attesa non può avvenire.

Avanti: [Trappole di Lua 5.1](gotchas.md).
