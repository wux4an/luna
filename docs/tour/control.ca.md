---
title: Flux de control i bucles
order: 40
---

# Flux de control i bucles

Lua té `if`, `while`, `repeat` i `for`. Cada bloc acaba amb `end`. La comparació «no és igual» s'escriu `~=`, no `!=`.

## Condicions

`if` executa el primer bloc la condició del qual és certa. Useu `elseif` per a més casos i `else` per a la resta:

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

## While i repeat

`while` comprova la seva condició abans de cada passada. `repeat` executa el seu cos primer i comprova la condició després. Les variables locals del cos d'un `repeat` es poden usar a la seva condició `until`:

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

## For numèric

Un `for` numèric compta des del primer valor fins a l'últim. El pas és opcional i per defecte és 1. La variable del bucle només existeix dins del bucle:

```lua
local out = {}
for i = 10, 1, -3 do out[#out + 1] = i end
table.concat(out, " ") --> "10 7 4 1"
```

## Sortir d'un bucle abans d'hora

`break` surt del bucle més interior:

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

Lua 5.1 no té `continue` ni la sentència `goto`. Per saltar la resta del cos d'un bucle, poseu el cos dins d'un `if`:

```lua
local odd_sum = 0
for i = 1, 6 do
  if i % 2 == 1 then
    odd_sum = odd_sum + i
  end
end
odd_sum --> 9
```

## Triar un valor

`and` i `or` trien valors, a més de veritat. La construcció `condició and a or b` dona `b` quan `a` és fals o `nil`. Useu-la només quan `a` no pot ser mai fals ni `nil`:

```lua
local n = 5
(n > 3 and "big" or "small") --> "big"
```

Següent: [Errors](errors.md).
