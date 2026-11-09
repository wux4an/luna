---
title: Structures de contrôle et boucles
order: 40
---

# Structures de contrôle et boucles

Lua a `if`, `while`, `repeat` et `for`. Chaque bloc se termine par `end`. La comparaison « différent de » s'écrit `~=`, et non `!=`.

## Conditions

`if` exécute le premier bloc dont la condition est vraie. Utilisez `elseif` pour davantage de cas, et `else` pour le reste :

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

grade(95) --> "A"
grade(81) --> "B"
grade(42) --> "C"
```

## While et repeat

`while` vérifie sa condition avant chaque passage. `repeat` exécute son corps d'abord, puis vérifie la condition. Les variables locales du corps d'un `repeat` peuvent être utilisées dans sa condition `until` :

```lua
local n, steps = 27, 0
while n ~= 1 do
  if n % 2 == 0 then n = n / 2 else n = 3 * n + 1 end
  steps = steps + 1
end
steps --> 111
```

```lua
local count = 0
repeat
  count = count + 1
  local done = count >= 3
until done
count --> 3
```

## For numérique

Un `for` numérique compte de la première valeur à la dernière. Le pas est facultatif et vaut 1 par défaut. La variable de boucle n'existe qu'à l'intérieur de la boucle :

```lua
local out = {}
for i = 10, 1, -3 do out[#out + 1] = i end
table.concat(out, " ") --> "10 7 4 1"
```

## Sortir d'une boucle plus tôt

`break` quitte la boucle la plus interne :

```lua
local found
for i = 1, 100 do
  if i * i > 50 then
    found = i
    break
  end
end
found --> 8
```

Lua 5.1 n'a ni `continue` ni instruction `goto`. Pour sauter le reste du corps d'une boucle, placez le corps dans un `if` :

```lua
local odd_sum = 0
for i = 1, 6 do
  if i % 2 == 1 then
    odd_sum = odd_sum + i
  end
end
odd_sum --> 9
```

## Choisir une valeur

`and` et `or` choisissent des valeurs, pas seulement une vérité. La formule `condition and a or b` donne `b` quand `a` est faux ou `nil`. Ne l'utilisez que lorsque `a` ne peut jamais être faux ou `nil` :

```lua
local n = 5
(n > 3 and "big" or "small") --> "big"
```

Suite : [Erreurs](errors.md).
