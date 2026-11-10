---
title: Coroutines
order: 100
---

# Coroutines

À la fin de cette page, vous savez suspendre et reprendre des fonctions, faire passer des valeurs dans les deux sens, et écrire des générateurs. Une coroutine est une fonction qui peut s'arrêter au milieu et reprendre plus tard. Les coroutines s'exécutent une à la fois : rien ne tourne en parallèle.

## Resume et yield

`coroutine.create(f)` crée une coroutine sans l'exécuter. `coroutine.resume(co, ...)` la démarre ou la poursuit. `coroutine.yield(...)` la suspend et envoie des valeurs à `resume`. Les valeurs du `resume` suivant reviennent dans `yield`, et la valeur de retour finale est le dernier résultat de `resume` :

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

## États

`coroutine.status` renvoie `suspended` (créée, ou arrêtée à un `yield`), `running`, `normal` (elle a repris une autre coroutine et attend) ou `dead` (elle a terminé ou levé une erreur). `coroutine.running()` renvoie la coroutine courante, ou `nil` dans le programme principal :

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

## Générateurs

`coroutine.wrap(f)` renvoie une fonction au lieu d'une coroutine. Chaque appel la reprend, et chaque `yield` devient un résultat. Cela fait un bon itérateur pour `for` :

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

## Erreurs dans une coroutine

Une erreur arrête la coroutine. `resume` renvoie `false` et l'erreur, et la coroutine est morte. Une fonction créée par `wrap` lève de nouveau l'erreur chez l'appelant :

```lua
local co = coroutine.create(function() error("failed", 0) end)
coroutine.resume(co) --> false, "failed"
coroutine.resume(co) --> false, "cannot resume dead coroutine"

local gen = coroutine.wrap(function() error("failed", 0) end)
gen() --> error: failed
```

## Yield à travers pcall

Dans Lua 5.1 standard, un yield ne peut pas traverser un `pcall`, un `xpcall` ni une métaméthode : il lève « attempt to yield across metamethod/C-call boundary ». Le runtime de luna remplace `pcall`, `xpcall` et `coroutine.resume` pour qu'un yield traverse `pcall` et `xpcall` :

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

Une attente dans la fonction d'itération d'un `for` générique, ou dans une métaméthode, échoue toujours, car Lua appelle les deux via C. Appelez un tel itérateur à la main.

## Attendre sans bloquer

Les coroutines sont le mécanisme qui sous-tend l'attente dans luna. [`@std.async`](../std/concurrency.md) exécute des tâches qui attendent des fichiers, des sockets et des minuteurs, et les autres tâches tournent pendant qu'une tâche attend. [Concurrence](../concepts/async.md) explique comment.

Suite : [Pièges de Lua 5.1](gotchas.md).
