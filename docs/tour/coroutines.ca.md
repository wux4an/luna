---
title: Corrutines
order: 80
---

# Corrutines

Una corrutina és una funció que pot aturar-se a mig camí i continuar més tard. S'atura amb `coroutine.yield`, i treu valors cap a fora. `coroutine.resume` la continua i fa entrar valors. Les corrutines s'executen d'una en una: res no s'executa en paral·lel amb elles.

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

El primer `resume` inicia la funció amb `1` i `2`. La funció cedeix `3`. El segon `resume` envia `"x"` de tornada com a resultat de `yield`, i la funció retorna.

## Generadors

`coroutine.wrap` retorna una funció en lloc d'una corrutina. Cada crida reprèn la corrutina, i cada `yield` es converteix en un resultat. Quan la funció acaba, la crida no retorna res. Això fa que la funció envoltada sigui un bon iterador per a `for`:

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

## Errors i corrutines mortes

Un error dins d'una corrutina l'atura, i `resume` retorna `false` amb l'error. Una corrutina morta no es pot reprendre:

```lua
local co = coroutine.create(function() error("failed", 0) end)
local ok, err = coroutine.resume(co)
ok --> false
err --> "failed"
select(2, coroutine.resume(co)) --> "cannot resume dead coroutine"
```

## Esperar sense bloquejar

Una corrutina és el mecanisme que hi ha darrere d'esperar a luna. [`@std.async`] executa tasques que esperen fitxers, sockets i temporitzadors, i les altres tasques s'executen mentre una espera. Vosaltres no escriviu el planificador. [Concurrència](../concepts/async.md) explica com funcionen les tasques, i on no pot passar una espera.

Següent: [Trampes de Lua 5.1](gotchas.md).
