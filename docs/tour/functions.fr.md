---
title: Fonctions et fermetures
order: 30
---

# Fonctions et fermetures

Une fonction est une valeur. Vous pouvez la ranger dans une variable, la passer à une autre fonction ou la renvoyer. Un appel avec trop peu d'arguments donne `nil` pour ceux qui manquent. Les arguments en trop sont ignorés.

```lua
local function square(x) return x * x end
square(4) --> 16
square(4, "ignored") --> 16
```

## Plusieurs résultats

Une fonction peut renvoyer plus d'une valeur. L'appelant les récupère avec plusieurs variables, ou les reçoit toutes comme arguments d'un autre appel :

```lua
local function minmax(a, b)
  return math.min(a, b), math.max(a, b)
end
minmax(7, 3) --> 3, 7
```

## Arguments variables

`...` représente chaque argument que l'appelant a passé. Comptez-les avec `select("#", ...)`. Lua 5.1 n'a pas de `table.pack` : mettez-les dans une table avec `{...}` quand vous avez besoin d'une liste :

```lua
local function count(...)
  return select("#", ...)
end
count(1, nil, 3) --> 3
count() --> 0
```

## Fermetures

Une fonction garde les variables qu'elle utilise, même après que le code qui l'a créée a rendu la main. Chaque appel de la fonction créatrice reçoit sa propre copie de la variable :

```lua
local function make_counter()
  local n = 0
  return function()
    n = n + 1
    return n
  end
end

local next_id = make_counter()
next_id() --> 1
next_id() --> 2
make_counter()() --> 1
```

## Fonctions en argument

Passez une fonction à une autre fonction pour choisir ce qu'elle fait :

```lua
local function map(list, fn)
  local out = {}
  for i, v in ipairs(list) do out[i] = fn(v) end
  return out
end

local doubled = map({ 1, 2, 3 }, function(x) return x * 2 end)
table.concat(doubled, " ") --> "2 4 6"
```

## Récursivité

Une fonction locale peut s'appeler elle-même. Déclarez-la avec `local function`, pour que le nom soit visible dans son propre corps :

```lua
local function factorial(n)
  if n <= 1 then return 1 end
  return n * factorial(n - 1)
end
factorial(5) --> 120
```

## Méthodes

Une méthode est une fonction d'une table qui reçoit la table comme premier argument, nommé `self`. La syntaxe avec deux-points le fait pour vous :

```lua
local account = { balance = 10 }

function account:deposit(amount)
  self.balance = self.balance + amount
  return self.balance
end

account:deposit(5) --> 15
account.deposit(account, 5) --> 20
```

Suite : [Structures de contrôle et boucles](control.md).
