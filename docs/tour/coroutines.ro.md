---
title: Corutine
order: 80
---

# Corutine

O corutină este o funcție care poate să se oprească la mijloc și să continue mai târziu. Se oprește cu `coroutine.yield` și trimite valori afară. `coroutine.resume` o continuă și trimite valori înăuntru. Corutinele rulează pe rând: nimic nu rulează în paralel cu ele.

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

Primul `resume` pornește funcția cu `1` și `2`. Funcția cedează `3`. Al doilea `resume` trimite `"x"` înapoi ca rezultat al lui `yield`, iar funcția întoarce o valoare.

## Generatoare

`coroutine.wrap` întoarce o funcție în loc de o corutină. Fiecare apel continuă corutina, iar fiecare `yield` devine un rezultat. Când funcția se termină, apelul nu întoarce nimic. Asta face din funcția învelită un iterator bun pentru `for`:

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

## Erori și corutine moarte

O eroare într-o corutină o oprește, iar `resume` întoarce `false` cu eroarea. O corutină moartă nu mai poate fi continuată:

```lua
local co = coroutine.create(function() error("failed", 0) end)
local ok, err = coroutine.resume(co)
ok --> false
err --> "failed"
select(2, coroutine.resume(co)) --> "cannot resume dead coroutine"
```

## Așteptare fără blocare

O corutină este mecanismul din spatele așteptării în luna. [`@std.async`] rulează taskuri care așteaptă fișiere, socket-uri și temporizatoare, iar celelalte taskuri rulează cât unul așteaptă. Nu scrii singur planificatorul. [Concurența](../concepts/async.md) explică cum funcționează taskurile și unde o așteptare nu poate avea loc.

Urmează: [Capcanele Lua 5.1](gotchas.md).
