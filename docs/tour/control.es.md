---
title: Control de flujo
order: 50
---

# Control de flujo

Al terminar esta página podrás usar bifurcaciones y bucles en todas las formas que tiene Lua 5.1, escribir iteradores y salir de un bucle antes de tiempo. Todo bloque termina con `end`, excepto `repeat`, que termina con `until`.

## Condiciones y while

`if` ejecuta el primer bloque cuya condición es verdadera. `while` comprueba su condición antes de cada pasada:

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

## `repeat` y `until`

`repeat` ejecuta primero su cuerpo y termina cuando la condición de `until` es verdadera. La condición puede usar las locales del cuerpo:

```lua
local count = 0
repeat
  count = count + 1
  local done = count >= 3
until done
count --> 3
```

## `for` numérico

`for i = first, last, step` evalúa sus tres expresiones una sola vez. El paso vale 1 por defecto y puede ser una fracción. La variable del bucle es una copia local: cambiarla no cambia el conteo, y no existe después del bucle. El bucle no se ejecuta si `first` ya supera a `last`:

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

## `for` genérico

`for k, v in explist do` evalúa `explist` y obtiene tres valores: una función iteradora, un estado y un primer valor de control. En cada pasada llama a `iterator(state, control)`. El primer resultado es el siguiente valor de control, y el bucle termina cuando es `nil`. `pairs(t)` devuelve `next, t, nil`.

Un iterador que no necesita memoria propia guarda todo en el estado y en el valor de control:

```lua
local function evens(limit, last)
  local n = last + 2
  if n <= limit then return n end
end

local out = {}
for n in evens, 10, 0 do out[#out + 1] = n end
table.concat(out, " ") --> "2 4 6 8 10"
```

Una clausura puede guardar la posición en su lugar:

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

## `break` y `return`

`break` sale del bucle más interno. En Lua 5.1, `break` y `return` deben ser la última sentencia de su bloque. Para usar uno en medio, envuélvelo en `do ... end`:

```lua
assert(loadstring("while true do break print(1) end")) --> error: 'end' expected near 'print'

local function version()
  do return "5.1" end
  print("never reached")
end
version() --> "5.1"
```

## Saltar una iteración

Lua 5.1 no tiene `continue` ni `goto`. Envuelve el resto del cuerpo en un `if`, o anida el cuerpo en `repeat ... until true`, donde `break` funciona como `continue`:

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

Siguiente: [Cadenas y patrones](strings.md).
