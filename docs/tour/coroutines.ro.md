---
title: Corutine
order: 100
---

# Corutine

Până la finalul paginii poți suspenda și relua funcții, poți trimite valori în ambele sensuri și poți scrie generatoare. O corutină este o funcție care se poate opri la mijloc și continua mai târziu. Corutinele rulează pe rând: nimic nu rulează în paralel.

## Resume și yield

`coroutine.create(f)` creează o corutină fără să o ruleze. `coroutine.resume(co, ...)` o pornește sau o continuă. `coroutine.yield(...)` o oprește și trimite valori către `resume`. Valorile următorului `resume` ajung înapoi în `yield`, iar valoarea finală returnată este ultimul rezultat al lui `resume`:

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

## Stări

`coroutine.status` returnează `suspended` (creată, sau oprită la un `yield`), `running`, `normal` (a reluat altă corutină și așteaptă) sau `dead` (a returnat sau a ridicat o eroare). `coroutine.running()` returnează corutina curentă, sau `nil` în programul principal:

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

## Generatoare

`coroutine.wrap(f)` returnează o funcție în loc de o corutină. Fiecare apel o reia, iar fiecare `yield` devine un rezultat. Asta face un iterator bun pentru `for`:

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

## Erori într-o corutină

O eroare oprește corutina. `resume` returnează `false` și eroarea, iar corutina este moartă. O funcție făcută de `wrap` ridică din nou eroarea în apelant:

```lua
local co = coroutine.create(function() error("failed", 0) end)
coroutine.resume(co) --> false, "failed"
coroutine.resume(co) --> false, "cannot resume dead coroutine"

local gen = coroutine.wrap(function() error("failed", 0) end)
gen() --> error: failed
```

## Yield prin pcall

În Lua 5.1 standard, un yield nu poate trece printr-un `pcall`, un `xpcall` sau o metametodă: ridică eroarea „attempt to yield across metamethod/C-call boundary”. Runtime-ul luna înlocuiește `pcall`, `xpcall` și `coroutine.resume`, astfel încât un yield trece prin `pcall` și `xpcall`:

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

O așteptare în funcția iterator a unui `for` generic, sau într-o metametodă, eșuează în continuare, pentru că Lua apelează amândouă prin C. Apelează un astfel de iterator manual.

## Așteptare fără blocare

Corutinele sunt mecanismul din spatele așteptării în luna. [`@std.async`](../std/concurrency.md) rulează sarcini care așteaptă fișiere, socket-uri și temporizatoare, iar celelalte sarcini rulează cât timp una așteaptă. [Concurența](../concepts/async.md) explică cum.

Urmează: [Capcanele Lua 5.1](gotchas.md).
