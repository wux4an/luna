---
title: Controllo di flusso e cicli
order: 50
---

# Controllo di flusso e cicli

Alla fine di questa pagina sai creare rami e cicli in tutte le forme che Lua 5.1 offre, scrivere iteratori e uscire da un ciclo in anticipo. Ogni blocco termina con `end`, tranne `repeat`, che termina con `until`.

## Condizioni e while

`if` esegue il primo blocco la cui condizione è vera. `while` controlla la sua condizione prima di ogni giro:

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

`repeat` esegue prima il suo corpo e termina quando la condizione di `until` è vera. La condizione può usare le locali del corpo:

```lua
local count = 0
repeat
  count = count + 1
  local done = count >= 3
until done
count --> 3
```

## For numerico

`for i = first, last, step` valuta le sue tre espressioni una sola volta. Il passo vale 1 di default e può essere una frazione. La variabile del ciclo è una copia locale: cambiarla non cambia il conteggio, e non esiste più dopo il ciclo. Il ciclo non viene eseguito se `first` è già oltre `last`:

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

## For generico

`for k, v in explist do` valuta `explist` in tre valori: una funzione iteratore, uno stato e un primo valore di controllo. A ogni giro chiama `iterator(state, control)`. Il primo risultato è il valore di controllo successivo, e il ciclo finisce quando è `nil`. `pairs(t)` restituisce `next, t, nil`.

Un iteratore che non ha bisogno di memoria propria tiene tutto nello stato e nel valore di controllo:

```lua
local function evens(limit, last)
  local n = last + 2
  if n <= limit then return n end
end

local out = {}
for n in evens, 10, 0 do out[#out + 1] = n end
table.concat(out, " ") --> "2 4 6 8 10"
```

Una closure può invece conservare la posizione:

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

## Break e return

`break` esce dal ciclo più interno. In Lua 5.1, `break` e `return` devono essere l'ultima istruzione del loro blocco. Per usarne uno a metà, racchiudilo in `do ... end`:

```lua
assert(loadstring("while true do break print(1) end")) --> error: 'end' expected near 'print'

local function version()
  do return "5.1" end
  print("never reached")
end
version() --> "5.1"
```

## Saltare un'iterazione

Lua 5.1 non ha `continue` né `goto`. Racchiudi il resto del corpo in un `if`, oppure inserisci il corpo in `repeat ... until true`, dove `break` funziona come `continue`:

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

Avanti: [Stringhe e pattern](strings.md).
