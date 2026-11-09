---
title: Funzioni e closure
order: 30
---

# Funzioni e closure

Una funzione è un valore. Puoi salvarla in una variabile, passarla a un'altra funzione o restituirla. Una chiamata con meno argomenti del necessario dà `nil` a quelli mancanti. Gli argomenti in più vengono scartati.

```lua
local function square(x) return x * x end
square(4) --> 16
square(4, "ignored") --> 16
```

## Più risultati

Una funzione può restituire più di un valore. Il chiamante li prende con più variabili, oppure li ottiene tutti come argomenti di un'altra chiamata:

```lua
local function minmax(a, b)
  return math.min(a, b), math.max(a, b)
end
minmax(7, 3) --> 3, 7
```

## Argomenti variabili

`...` rappresenta ogni argomento che il chiamante ha passato. Contali con `select("#", ...)`. Lua 5.1 non ha `table.pack`, quindi mettili in una tabella con `{...}` quando ti serve una lista:

```lua
local function count(...)
  return select("#", ...)
end
count(1, nil, 3) --> 3
count() --> 0
```

## Closure

Una funzione conserva le variabili che usa, anche dopo che il codice che l'ha creata è terminato. Ogni chiamata del creatore ottiene la propria copia della variabile:

```lua
local function make_counter()
  local n = 0
  return function()
    n = n + 1
    return n
  end
end

local next_id = make_counter()
next_id() --> 1
next_id() --> 2
make_counter()() --> 1
```

## Funzioni come argomenti

Passa una funzione a un'altra funzione per sceglierne il comportamento:

```lua
local function map(list, fn)
  local out = {}
  for i, v in ipairs(list) do out[i] = fn(v) end
  return out
end

local doubled = map({ 1, 2, 3 }, function(x) return x * 2 end)
table.concat(doubled, " ") --> "2 4 6"
```

## Ricorsione

Una funzione locale può chiamare se stessa. Dichiarala con `local function`, così il nome è visibile dentro il suo corpo:

```lua
local function factorial(n)
  if n <= 1 then return 1 end
  return n * factorial(n - 1)
end
factorial(5) --> 120
```

## Metodi

Un metodo è una funzione in una tabella che riceve la tabella come primo argomento, chiamato `self`. La sintassi con i due punti lo fa per te:

```lua
local account = { balance = 10 }

function account:deposit(amount)
  self.balance = self.balance + amount
  return self.balance
end

account:deposit(5) --> 15
account.deposit(account, 5) --> 20
```

Avanti: [Controllo di flusso e cicli](control.md).
