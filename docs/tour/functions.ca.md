---
title: Funcions i clausures
order: 30
---

# Funcions i clausures

Una funció és un valor. Podeu guardar-la en una variable, passar-la a una altra funció o retornar-la. Una crida de funció amb massa pocs arguments dona `nil` per als que falten. Els arguments sobrers s'ignoren.

```lua
local function square(x) return x * x end
square(4) --> 16
square(4, "ignored") --> 16
```

## Diversos resultats

Una funció pot retornar més d'un valor. La persona que la crida els rep amb diverses variables, o els obté tots com a arguments d'una altra crida:

```lua
local function minmax(a, b)
  return math.min(a, b), math.max(a, b)
end
minmax(7, 3) --> 3, 7
```

## Arguments variables

`...` representa tots els arguments que ha passat qui crida. Compteu-los amb `select("#", ...)`. Lua 5.1 no té `table.pack`, així que els poseu en una taula amb `{...}` quan necessiteu una llista:

```lua
local function count(...)
  return select("#", ...)
end
count(1, nil, 3) --> 3
count() --> 0
```

## Clausures

Una funció guarda les variables que usa, fins i tot després que el codi que la va crear hagi retornat. Cada crida del creador rep la seva pròpia còpia de la variable:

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

## Funcions com a arguments

Passeu una funció a una altra funció per triar què fa:

```lua
local function map(list, fn)
  local out = {}
  for i, v in ipairs(list) do out[i] = fn(v) end
  return out
end

local doubled = map({ 1, 2, 3 }, function(x) return x * 2 end)
table.concat(doubled, " ") --> "2 4 6"
```

## Recursivitat

Una funció local pot cridar-se a si mateixa. Declareu-la amb `local function`, perquè el nom sigui visible dins del seu propi cos:

```lua
local function factorial(n)
  if n <= 1 then return 1 end
  return n * factorial(n - 1)
end
factorial(5) --> 120
```

## Mètodes

Un mètode és una funció d'una taula que rep la taula com a primer argument, anomenat `self`. La sintaxi amb dos punts ho fa per vosaltres:

```lua
local account = { balance = 10 }

function account:deposit(amount)
  self.balance = self.balance + amount
  return self.balance
end

account:deposit(5) --> 15
account.deposit(account, 5) --> 20
```

Següent: [Flux de control i bucles](control.md).
