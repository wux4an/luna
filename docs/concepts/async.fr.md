---
title: Concurrence
order: 60
---

# Concurrence

Luna exécute des tâches avec [`@std.async`]. Une tâche est une fonction qui peut attendre quelque chose, comme une minuterie, un fichier, un socket ou un autre programme, pendant que les autres tâches continuent de tourner. Les tâches tournent sur un seul thread, sauf si vous démarrez volontairement un thread avec [`async.thread`]. Vous écrivez un code qui se lit de haut en bas, et une attente ressemble à un appel ordinaire.

La conception compte trois parties. Chacune répond à un problème que d'autres systèmes résolvent autrement.

## Les attentes font tourner les autres tâches

Une fonction qui attend garde sa signature habituelle, dans une tâche comme en dehors. `time.sleep` en est un exemple, et [`@std.process`] et [`@std.net`] attendent de la même façon. Quand votre code principal attend, luna fait tourner les autres tâches jusqu'à la fin de l'attente. Vous n'écrivez pas de boucle d'événements. Certains langages marquent ces fonctions avec un mot-clé comme `async`. Lua n'a pas ce mot-clé, donc luna garde la fonction telle quelle.

## Les groupes terminent leurs tâches

`group` de [`@std.async`] démarre des tâches et attend qu'elles se terminent toutes. Il renvoie leurs résultats dans l'ordre où vous les avez démarrées, et non dans l'ordre où elles se sont terminées :

```lua
local async = require("@std.async")
local time = require("@std.time")

local results = async.group(function(g)
  g:spawn(function() time.sleep(0.2) return "slow" end)
  g:spawn(function() time.sleep(0.05) return "fast" end)
end)
results[1] --> "slow"
results[2] --> "fast"
```

Quand une tâche échoue, le groupe annule les autres et lève l'erreur. Une tâche voisine qui attend cinq secondes ne retarde pas l'échec. La même règle empêche une tâche de survivre au code qui l'a démarrée.

[`async.timeout`] exécute une fonction avec une limite de temps. Il renvoie `nil`, un message et le code `timeout` quand le temps est écoulé :

```lua
local async = require("@std.async")
local time = require("@std.time")

local value, message, code = async.timeout(0.05, function() time.sleep(1) return "late" end)
value --> nil
code --> "timeout"
```

## Où une attente peut avoir lieu

Une attente fonctionne dans une tâche, dans une coroutine et dans `pcall`. Le runtime de luna laisse une attente traverser `pcall` et `coroutine.wrap`, donc un `pcall` autour d'une attente ne l'arrête pas :

```lua
local async = require("@std.async")
local time = require("@std.time")

local results = async.group(function(g)
  g:spawn(function()
    local ok, value = pcall(function()
      time.sleep(0.05)
      return "waited"
    end)
    return value
  end)
end)
results[1] --> "waited"
```

Une attente ne peut pas avoir lieu dans l'itérateur d'une boucle `for` générique, ni dans une métaméthode. Lua 5.1 appelle ces éléments depuis le C, et un appel C ne peut pas céder la main. Luna signale le problème avec un message clair :

```lua
local async = require("@std.async")
local time = require("@std.time")

local function next_item()
  time.sleep(0.01)
  return nil
end

async.group(function(g)
  g:spawn(function()
    for _ in next_item do end
  end)
end) --> error: cannot wait inside a for iterator
```

La solution consiste à appeler vous-même l'itérateur dans une boucle `while`, pour que l'attente ait lieu dans du code ordinaire.

Voir aussi : [Coroutines](../tour/coroutines.md) pour le mécanisme sous-jacent, et [Attentes à travers pcall](../curiosities/yields.md) pour la façon dont luna laisse une attente traverser `pcall`.
