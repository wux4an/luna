---
title: Fonctions
order: 40
---

# Fonctions

À la fin de cette page, vous savez définir des fonctions, renvoyer et recevoir plusieurs valeurs, écrire des arguments variables, et utiliser les fermetures et les méthodes.

## Définir des fonctions

Une fonction est une valeur. Trois formes en définissent une. `function name() end` est un raccourci pour `name = function() end` :

```lua
local function square(x) return x * x end
local cube = function(x) return x * x * x end
local math2 = {}
function math2.double(x) return x * 2 end

square(4) --> 16
cube(2) --> 8
math2.double(21) --> 42
```

Utilisez `local function f` pour la récursion : le nom `f` est visible dans le corps. Avec `local f = function`, il ne l'est pas.

```lua
local function factorial(n)
  if n <= 1 then return 1 end
  return n * factorial(n - 1)
end
factorial(5) --> 120
```

## Paramètres

Lua ne vérifie pas le nombre d'arguments. Un paramètre manquant vaut `nil`, et un argument en trop est ignoré :

```lua
local function greet(name, greeting)
  return (greeting or "Hello") .. ", " .. name
end
greet("Ada") --> "Hello, Ada"
greet("Ada", "Hi", "ignored") --> "Hi, Ada"
```

## Plusieurs résultats

Une fonction peut renvoyer un nombre quelconque de valeurs. Un appel ne les donne toutes que lorsqu'il est la dernière expression d'une liste d'expressions. Partout ailleurs, il donne une seule valeur, et les parenthèses la réduisent à une :

```lua
local function three() return 1, 2, 3 end

local low, mid = three()
mid --> 2
#{three()} --> 3
#{three(), three()} --> 4
#{(three())} --> 1
```

Une fonction sans `return` ne renvoie aucune valeur, ce qui n'est pas la même chose que `nil` :

```lua
local function nothing() end
select("#", nothing()) --> 0
select("#", nil) --> 1
```

## Arguments variables

`...` rassemble les arguments supplémentaires et se développe en tous les arguments. `select("#", ...)` les compte, `nil` compris. `select(n, ...)` renvoie les arguments à partir de la position n. `{...}` fait une liste, mais sa longueur n'est pas fiable quand un argument vaut `nil` : gardez donc le compte :

```lua
local function pack(...)
  return {n = select("#", ...), ...}
end
local args = pack("ada", nil, 8080)
args.n --> 3
args[3] --> 8080
select(2, "a", "b", "c") --> "b", "c"
```

Lua 5.1 n'a pas `table.pack`. Dans une fonction, seul `...` contient les arguments supplémentaires ; la globale `arg` contient la ligne de commande du script.

## Fermetures

Une fonction garde l'accès aux variables locales du code qui l'a créée (ses upvalues). Chaque appel de la fonction qui la crée crée ses propres variables, et chaque itération d'une boucle crée une nouvelle variable de boucle :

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

local fns = {}
for i = 1, 3 do fns[i] = function() return i end end
fns[1]() --> 1
```

## Appels terminaux

Un appel de la forme `return f(args)` réutilise le cadre de pile : une récursion en position terminale ne déborde donc jamais. `return 1 + f(args)` n'est pas un appel terminal :

```lua
local function sum(n, total)
  if n == 0 then return total end
  return sum(n - 1, total + n)
end
sum(1000000, 0) --> 500000500000
```

## Méthodes et self

`t:name(args)` est un raccourci pour `t.name(t, args)`. Une définition `function t:name()` ajoute le premier paramètre caché `self`. Si vous écrivez `.` à la place de `:`, `self` reçoit la mauvaise valeur :

```lua
local account = {balance = 10}

function account:deposit(amount)
  self.balance = self.balance + amount
  return self.balance
end

account:deposit(5) --> 15
account.deposit(account, 5) --> 20
account.deposit(5) --> error: attempt to index local 'self'
```

## Appels sans parenthèses

Si le seul argument est une chaîne littérale ou un constructeur de table, les parenthèses sont facultatives. La forme avec table est la façon habituelle de donner des arguments nommés :

```lua
local function connect(options)
  return options.host .. ":" .. options.port
end
connect{host = "example.com", port = 8080} --> "example.com:8080"
string.upper"hello" --> "HELLO"
```

Suite : [Structures de contrôle](control.md).
