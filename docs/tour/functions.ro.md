---
title: Funcții și closure-uri
order: 30
---

# Funcții și closure-uri

O funcție este o valoare. O poți pune într-o variabilă, o poți da unei alte funcții sau o poți întoarce. Un apel de funcție cu prea puține argumente dă `nil` pentru cele lipsă. Argumentele în plus sunt ignorate.

```lua
local function square(x) return x * x end
square(4) --> 16
square(4, "ignored") --> 16
```

## Mai multe rezultate

O funcție poate întoarce mai multe valori. Apelantul le ia cu mai multe variabile, sau le primește pe toate ca argumente ale unui alt apel:

```lua
local function minmax(a, b)
  return math.min(a, b), math.max(a, b)
end
minmax(7, 3) --> 3, 7
```

## Argumente variabile

`...` reprezintă fiecare argument pe care l-a dat apelantul. Numără-le cu `select("#", ...)`. Lua 5.1 nu are `table.pack`, deci pune-le într-un tabel cu `{...}` când ai nevoie de o listă:

```lua
local function count(...)
  return select("#", ...)
end
count(1, nil, 3) --> 3
count() --> 0
```

## Closure-uri

O funcție își păstrează variabilele pe care le folosește, chiar după ce codul care a creat-o s-a terminat. Fiecare apel al creatorului primește propria copie a variabilei:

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

## Funcții ca argumente

Dă o funcție altei funcții ca să alegi ce face:

```lua
local function map(list, fn)
  local out = {}
  for i, v in ipairs(list) do out[i] = fn(v) end
  return out
end

local doubled = map({ 1, 2, 3 }, function(x) return x * 2 end)
table.concat(doubled, " ") --> "2 4 6"
```

## Recursivitate

O funcție locală se poate apela pe sine. Declar-o cu `local function`, ca numele să fie vizibil în propriul corp:

```lua
local function factorial(n)
  if n <= 1 then return 1 end
  return n * factorial(n - 1)
end
factorial(5) --> 120
```

## Metode

O metodă este o funcție dintr-un tabel care primește tabelul ca prim argument, numit `self`. Sintaxa cu două puncte face asta pentru tine:

```lua
local account = { balance = 10 }

function account:deposit(amount)
  self.balance = self.balance + amount
  return self.balance
end

account:deposit(5) --> 15
account.deposit(account, 5) --> 20
```

Urmează: [Controlul fluxului și bucle](control.md).
