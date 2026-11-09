---
title: Coroutines
order: 80
---

# Coroutines

Une coroutine est une fonction qui peut s'arrêter au milieu et reprendre plus tard. Elle s'arrête avec `coroutine.yield`, et elle transmet des valeurs vers l'extérieur. `coroutine.resume` la reprend et lui transmet des valeurs. Les coroutines tournent une à la fois : rien ne tourne en parallèle avec elles.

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

Le premier `resume` démarre la fonction avec `1` et `2`. La fonction rend la main en renvoyant `3`. Le second `resume` renvoie `"x"` comme résultat de `yield`, et la fonction se termine.

## Générateurs

`coroutine.wrap` renvoie une fonction au lieu d'une coroutine. Chaque appel reprend la coroutine, et chaque `yield` devient un résultat. Quand la fonction se termine, l'appel ne renvoie rien. La fonction enveloppée est donc un bon itérateur pour `for` :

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

## Erreurs et coroutines mortes

Une erreur dans une coroutine l'arrête, et `resume` renvoie `false` avec l'erreur. Une coroutine morte ne peut pas être reprise :

```lua
local co = coroutine.create(function() error("failed", 0) end)
local ok, err = coroutine.resume(co)
ok --> false
err --> "failed"
select(2, coroutine.resume(co)) --> "cannot resume dead coroutine"
```

## Attendre sans bloquer

Une coroutine est le mécanisme derrière l'attente dans luna. [`@std.async`] fait tourner des tâches qui attendent des fichiers, des sockets et des minuteries, et les autres tâches tournent pendant qu'une attend. Vous n'écrivez pas l'ordonnanceur vous-même. [La concurrence](../concepts/async.md) explique le fonctionnement des tâches, et les cas où une attente ne peut pas avoir lieu.

Suite : [Pièges de Lua 5.1](gotchas.md).
