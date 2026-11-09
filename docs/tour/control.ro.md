---
title: Controlul fluxului și bucle
order: 40
---

# Controlul fluxului și bucle

Lua are `if`, `while`, `repeat` și `for`. Fiecare bloc se termină cu `end`. Comparația „diferit” se scrie `~=`, nu `!=`.

## Condiții

`if` rulează primul bloc a cărui condiție este adevărată. Folosește `elseif` pentru mai multe cazuri și `else` pentru restul:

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

## While și repeat

`while` verifică condiția înainte de fiecare trecere. `repeat` rulează corpul întâi și verifică condiția după el. Variabilele locale din corpul lui `repeat` pot fi folosite în condiția lui `until`:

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

## For numeric

Un `for` numeric numără de la prima valoare până la ultima. Pasul este opțional și implicit este 1. Variabila buclei există doar în interiorul buclei:

```lua
local out = {}
for i = 10, 1, -3 do out[#out + 1] = i end
table.concat(out, " ") --> "10 7 4 1"
```

## Ieșirea din buclă devreme

`break` iese din bucla cea mai interioară:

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

Lua 5.1 nu are `continue` și nu are instrucțiunea `goto`. Ca să sari peste restul corpului unei bucle, pune corpul într-un `if`:

```lua
local odd_sum = 0
for i = 1, 6 do
  if i % 2 == 1 then
    odd_sum = odd_sum + i
  end
end
odd_sum --> 9
```

## Alegerea unei valori

`and` și `or` aleg valori, nu doar adevărul. Expresia `condition and a or b` dă `b` când `a` este fals sau `nil`. Folosește-o doar când `a` nu poate fi niciodată fals sau `nil`:

```lua
local n = 5
(n > 3 and "big" or "small") --> "big"
```

Urmează: [Erori](errors.md).
