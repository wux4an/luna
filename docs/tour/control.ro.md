---
title: Controlul fluxului
order: 50
---

# Controlul fluxului

Până la finalul paginii poți ramifica și repeta în toate formele pe care le are Lua 5.1, poți scrie iteratori și poți ieși dintr-o buclă mai devreme. Fiecare bloc se termină cu `end`, în afară de `repeat`, care se termină cu `until`.

## Condiții și while

`if` rulează primul bloc a cărui condiție este adevărată. `while` verifică condiția înainte de fiecare trecere:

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

## Repetă până când

`repeat` rulează întâi corpul și se oprește când condiția `until` este adevărată. Condiția poate folosi variabilele locale ale corpului:

```lua
local count = 0
repeat
  count = count + 1
  local done = count >= 3
until done
count --> 3
```

## For numeric

`for i = first, last, step` evaluează cele trei expresii o singură dată. Pasul implicit este 1 și poate fi o fracție. Variabila de buclă este o copie locală: modificarea ei nu schimbă numărul de pași, iar ea nu există după buclă. Bucla nu rulează dacă `first` a trecut deja de `last`:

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

## For generic

`for k, v in explist do` evaluează `explist` la trei valori: o funcție iterator, o stare și o primă valoare de control. Fiecare trecere apelează `iterator(state, control)`. Primul rezultat este următoarea valoare de control, iar bucla se termină când acesta este `nil`. `pairs(t)` returnează `next, t, nil`.

Un iterator care nu are nevoie de memorie proprie păstrează totul în stare și în valoarea de control:

```lua
local function evens(limit, last)
  local n = last + 2
  if n <= limit then return n end
end

local out = {}
for n in evens, 10, 0 do out[#out + 1] = n end
table.concat(out, " ") --> "2 4 6 8 10"
```

Un closure poate ține poziția în schimb:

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

## Break și return

`break` iese din cea mai interioară buclă. În Lua 5.1, `break` și `return` trebuie să fie ultima instrucțiune din blocul lor. Ca să folosești una în mijloc, pune-o într-un `do ... end`:

```lua
assert(loadstring("while true do break print(1) end")) --> error: 'end' expected near 'print'

local function version()
  do return "5.1" end
  print("never reached")
end
version() --> "5.1"
```

## Sărirea unei iterații

Lua 5.1 nu are `continue` și nu are `goto`. Pune restul corpului într-un `if`, sau cuibărește corpul în `repeat ... until true`, unde `break` funcționează ca `continue`:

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

Urmează: [Șiruri și tipare](strings.md).
