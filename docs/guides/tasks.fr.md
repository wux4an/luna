---
title: Exécuter des tâches en même temps
order: 180
---

# Exécuter des tâches en même temps

[`@std.async`] exécute des fonctions comme des tâches. Une tâche s'exécute pendant que le code qui l'a lancée attend, donc un programme peut attendre plusieurs appels réseau ou minuteurs en même temps. L'attente est explicite : un appel comme [`async.sleep`] ou `task:wait` laisse les autres tâches tourner. Ce guide lance une tâche, exécute plusieurs fonctions ensemble, fixe une limite de temps et transmet des valeurs entre tâches.

## Lancer une tâche et attendre sa fin

[`async.spawn`] lance une fonction comme tâche et rend la main aussitôt. `task:wait` attend la fin de la tâche et renvoie ce que la fonction a renvoyé :

```lua
local async = require("@std.async")

local task = async.spawn(function()
  async.sleep(0.01)
  return 42
end)

task:wait() --> 42
```

## Exécuter plusieurs fonctions ensemble

[`async.all`] exécute ses fonctions en même temps, et renvoie leurs résultats dans l'ordre des fonctions. Si l'une d'elles lève une erreur, les autres sont annulées et l'erreur est levée :

```lua
local async = require("@std.async")

local a, b = async.all(
  function() async.sleep(0.02) return "first" end,
  function() return "second" end
)
a --> "first"
b --> "second"
```

[`async.settle`] attend aussi toutes les fonctions, mais il ne lève jamais d'erreur. Il donne un résultat pour chaque fonction, pour que le programme décide quoi faire des échecs.

## Fixer une limite de temps

[`async.timeout`] exécute une fonction avec une limite en secondes. Quand la limite est atteinte la première, il renvoie `nil`, un message et le code `timeout`. Tout ce que la fonction a lancé est annulé :

```lua
local async = require("@std.async")

local result, message, code = async.timeout(0.05, function()
  async.sleep(5)
  return "done"
end)

result --> nil
code --> "timeout"
```

## Transmettre des valeurs entre tâches

[`async.channel`] est une file d'attente entre tâches. Un producteur envoie des valeurs, et un consommateur les reçoit dans l'ordre. `channel:close` indique au consommateur qu'aucune autre valeur n'arrivera. `channel:receive` renvoie alors `nil` avec le code `closed` :

```lua
local async = require("@std.async")

local ch = async.channel()
async.spawn(function()
  for i = 1, 3 do ch:send(i) end
  ch:close()
end)

local total = 0
while true do
  local value = ch:receive()
  if value == nil then break end
  total = total + value
end
total --> 6
```

## Attendre un groupe de tâches

[`async.group`] exécute une fonction qui lance des tâches avec `g:spawn`. Le groupe rend la main quand toutes ses tâches sont terminées. Utilisez-le quand les tâches font partie d'un même travail et doivent toutes finir avant la fin de ce travail :

```lua
local async = require("@std.async")

local done = {}
async.group(function(g)
  g:spawn(function() async.sleep(0.01) done[#done + 1] = "a" end)
  g:spawn(function() done[#done + 1] = "b" end)
end)
#done --> 2
```

## Ce qui peut mal tourner

- `cannot wait inside a for iterator` (`E0220`) : une tâche attend à l'intérieur de l'itérateur d'un `for` générique. Lua 5.1 ne peut pas suspendre à cet endroit. Appelez l'itérateur à la main, dans une boucle `while`.
- Une tâche qui lève une erreur, et que personne n'attend, affiche son erreur sur stderr. Attendez les tâches qui comptent.
- Une tâche qui ne se termine jamais fait tourner le programme indéfiniment. Donnez-lui un [`async.timeout`] ou un moyen de s'arrêter.

## Voir aussi

- [Utiliser une base de données](database.md) : partager une base de données entre tâches.
- [Lancer d'autres programmes](processes.md) : attendre des programmes qui tournent en même temps.
