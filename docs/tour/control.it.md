---
title: Controllo di flusso e cicli
order: 40
---

# Controllo di flusso e cicli

Lua ha `if`, `while`, `repeat` e `for`. Ogni blocco termina con `end`. La condizione "diverso" si scrive `~=`, non `!=`.

## Condizioni

`if` esegue il primo blocco la cui condizione è vera. Usa `elseif` per altri casi e `else` per il resto:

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

## While e repeat

`while` controlla la sua condizione prima di ogni giro. `repeat` esegue prima il suo corpo e controlla la condizione dopo. Le variabili locali del corpo di un `repeat` si possono usare nella sua condizione `until`:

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

## For numerico

Un `for` numerico conta dal primo valore all'ultimo. Il passo è facoltativo e vale 1 per impostazione predefinita. La variabile del ciclo esiste solo dentro il ciclo:

```lua
local out = {}
for i = 10, 1, -3 do out[#out + 1] = i end
table.concat(out, " ") --> "10 7 4 1"
```

## Uscire da un ciclo in anticipo

`break` esce dal ciclo più interno:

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

Lua 5.1 non ha `continue` né l'istruzione `goto`. Per saltare il resto del corpo di un ciclo, racchiudi il corpo in un `if`:

```lua
local odd_sum = 0
for i = 1, 6 do
  if i % 2 == 1 then
    odd_sum = odd_sum + i
  end
end
odd_sum --> 9
```

## Scegliere un valore

`and` e `or` scelgono valori oltre che verità. La costruzione `condizione and a or b` dà `b` quando `a` è falso o `nil`. Usala solo quando `a` non può mai essere falso o `nil`:

```lua
local n = 5
(n > 3 and "big" or "small") --> "big"
```

Avanti: [Errori](errors.md).
