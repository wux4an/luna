---
title: Control de flujo y bucles
order: 40
---

# Control de flujo y bucles

Lua tiene `if`, `while`, `repeat` y `for`. Cada bloque termina con `end`. La comparación "distinto de" se escribe `~=`, no `!=`.

## Condiciones

`if` ejecuta el primer bloque cuya condición es verdadera. Usa `elseif` para más casos y `else` para el resto:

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

## While y repeat

`while` comprueba su condición antes de cada vuelta. `repeat` ejecuta su cuerpo primero y comprueba la condición después. Las variables locales del cuerpo de `repeat` se pueden usar en su condición `until`:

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

## For numérico

Un `for` numérico cuenta desde el primer valor hasta el último. El paso es opcional y vale 1 por defecto. La variable del bucle existe solo dentro del bucle:

```lua
local out = {}
for i = 10, 1, -3 do out[#out + 1] = i end
table.concat(out, " ") --> "10 7 4 1"
```

## Salir de un bucle antes

`break` sale del bucle más interno:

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

Lua 5.1 no tiene `continue` ni la sentencia `goto`. Para saltar el resto del cuerpo de un bucle, envuelve el cuerpo en un `if`:

```lua
local odd_sum = 0
for i = 1, 6 do
  if i % 2 == 1 then
    odd_sum = odd_sum + i
  end
end
odd_sum --> 9
```

## Elegir un valor

`and` y `or` eligen valores además de verdad. El modismo `condición and a or b` da `b` cuando `a` es falso o `nil`. Úsalo solo cuando `a` nunca puede ser falso ni `nil`:

```lua
local n = 5
(n > 3 and "big" or "small") --> "big"
```

Siguiente: [Errores](errors.md).
