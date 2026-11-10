---
title: Structures de contrôle
order: 50
---

# Structures de contrôle

À la fin de cette page, vous savez faire des branchements et des boucles sous toutes les formes que Lua 5.1 propose, écrire des itérateurs et sortir d'une boucle avant la fin. Chaque bloc se termine par `end`, sauf `repeat`, qui se termine par `until`.

## Conditions et while

`if` exécute le premier bloc dont la condition est vraie. `while` vérifie sa condition avant chaque passage :

```lua
local function grade(score)
  if score >= 90 then
    return "A"
  elseif score >= 80 then
    return "B"
  else
    return "C"
  end
end
grade(81) --> "B"

local n, steps = 27, 0
while n ~= 1 do
  if n % 2 == 0 then n = n / 2 else n = 3 * n + 1 end
  steps = steps + 1
end
steps --> 111
```

## Repeat until

`repeat` exécute d'abord son corps et s'arrête quand la condition de `until` est vraie. La condition peut utiliser les locales du corps :

```lua
local count = 0
repeat
  count = count + 1
  local done = count >= 3
until done
count --> 3
```

## for numérique

`for i = first, last, step` évalue ses trois expressions une seule fois. Le pas vaut 1 par défaut et peut être une fraction. La variable de boucle est une copie locale : la modifier ne change pas le nombre de tours, et elle n'existe plus après la boucle. La boucle ne s'exécute pas si `first` dépasse déjà `last` :

```lua
local out = {}
for x = 0, 1, 0.25 do out[#out + 1] = x end
table.concat(out, " ") --> "0 0.25 0.5 0.75 1"

local seen = {}
for i = 1, 3 do
  seen[#seen + 1] = i
  i = i * 10
end
table.concat(seen, " ") --> "1 2 3"
```

## for générique

`for k, v in explist do` évalue `explist` en trois valeurs : une fonction d'itération, un état et une première valeur de contrôle. Chaque passage appelle `iterator(state, control)`. Le premier résultat est la valeur de contrôle suivante, et la boucle s'arrête quand elle vaut `nil`. `pairs(t)` renvoie `next, t, nil`.

Un itérateur qui n'a pas besoin de mémoire propre garde tout dans l'état et la valeur de contrôle :

```lua
local function evens(limit, last)
  local n = last + 2
  if n <= limit then return n end
end

local out = {}
for n in evens, 10, 0 do out[#out + 1] = n end
table.concat(out, " ") --> "2 4 6 8 10"
```

Une fermeture peut garder la position à la place :

```lua
local function words(text)
  local position = 1
  return function()
    local first, last = text:find("%a+", position)
    if not first then return nil end
    position = last + 1
    return text:sub(first, last)
  end
end

local out = {}
for word in words("one two three") do out[#out + 1] = word end
table.concat(out, ",") --> "one,two,three"
```

## Break et return

`break` sort de la boucle la plus interne. En Lua 5.1, `break` et `return` doivent être la dernière instruction de leur bloc. Pour en placer une au milieu, entourez-la de `do ... end` :

```lua
assert(loadstring("while true do break print(1) end")) --> error: 'end' expected near 'print'

local function version()
  do return "5.1" end
  print("never reached")
end
version() --> "5.1"
```

## Passer une itération

Lua 5.1 n'a ni `continue` ni `goto`. Placez la suite du corps dans un `if`, ou entourez le corps d'un `repeat ... until true`, où `break` joue le rôle de `continue` :

```lua
local kept = {}
for _, name in ipairs({"ada", "", "alan", "grace"}) do
  repeat
    if name == "" then break end
    kept[#kept + 1] = name
  until true
end
table.concat(kept, ",") --> "ada,alan,grace"
```

Suite : [Chaînes et motifs](strings.md).
