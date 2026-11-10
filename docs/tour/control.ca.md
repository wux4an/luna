---
title: Flux de control i bucles
order: 50
---

# Flux de control i bucles

Al final d'aquesta pàgina sabràs ramificar i fer bucles en totes les formes que té Lua 5.1, escriure iteradors i sortir d'un bucle abans d'hora. Cada bloc acaba amb `end`, excepte `repeat`, que acaba amb `until`.

## Condicions i while

`if` executa el primer bloc la condició del qual és certa. `while` comprova la seva condició abans de cada volta:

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

`repeat` executa primer el seu cos i acaba quan la condició de `until` és certa. La condició pot usar les locals del cos:

```lua
local count = 0
repeat
  count = count + 1
  local done = count >= 3
until done
count --> 3
```

## For numèric

`for i = first, last, step` avalua les tres expressions una sola vegada. El pas és 1 per defecte i pot ser una fracció. La variable del bucle és una còpia local: canviar-la no canvia el recompte, i no existeix després del bucle. El bucle no s'executa si `first` ja supera `last`:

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

## For genèric

`for k, v in explist do` avalua `explist` i obté tres valors: una funció iteradora, un estat i un primer valor de control. A cada volta es crida `iterator(state, control)`. El primer resultat és el següent valor de control, i el bucle acaba quan és `nil`. `pairs(t)` retorna `next, t, nil`.

Un iterador que no necessita memòria pròpia ho guarda tot a l'estat i al valor de control:

```lua
local function evens(limit, last)
  local n = last + 2
  if n <= limit then return n end
end

local out = {}
for n in evens, 10, 0 do out[#out + 1] = n end
table.concat(out, " ") --> "2 4 6 8 10"
```

Una clausura pot guardar la posició:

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

## Break i return

`break` surt del bucle més interior. A Lua 5.1, `break` i `return` han de ser l'última sentència del seu bloc. Per usar-ne un enmig, envolta'l amb `do ... end`:

```lua
assert(loadstring("while true do break print(1) end")) --> error: 'end' expected near 'print'

local function version()
  do return "5.1" end
  print("never reached")
end
version() --> "5.1"
```

## Saltar una iteració

Lua 5.1 no té `continue` ni `goto`. Envolta la resta del cos amb un `if`, o posa el cos dins de `repeat ... until true`, on `break` fa de `continue`:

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

Següent: [Cadenes i patrons](strings.md).
