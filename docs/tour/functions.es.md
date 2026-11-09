---
title: Funciones y clausuras
order: 30
---

# Funciones y clausuras

Una función es un valor. Puedes guardarla en una variable, pasarla a otra función o devolverla. Una llamada con menos argumentos da `nil` para los que faltan. Los argumentos sobrantes se descartan.

```lua
local function square(x) return x * x end
square(4) --> 16
square(4, "ignored") --> 16
```

## Varios resultados

Una función puede devolver más de un valor. Quien llama los recibe con varias variables, o los obtiene todos como argumentos de otra llamada:

```lua
local function minmax(a, b)
  return math.min(a, b), math.max(a, b)
end
minmax(7, 3) --> 3, 7
```

## Argumentos variables

`...` representa todos los argumentos que pasó quien llama. Cuéntalos con `select("#", ...)`. Lua 5.1 no tiene `table.pack`, así que ponlos en una tabla con `{...}` cuando necesites una lista:

```lua
local function count(...)
  return select("#", ...)
end
count(1, nil, 3) --> 3
count() --> 0
```

## Clausuras

Una función conserva las variables que usa, incluso después de que el código que la creó haya terminado. Cada llamada del creador obtiene su propia copia de la variable:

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

## Funciones como argumentos

Pasa una función a otra función para elegir lo que hace:

```lua
local function map(list, fn)
  local out = {}
  for i, v in ipairs(list) do out[i] = fn(v) end
  return out
end

local doubled = map({ 1, 2, 3 }, function(x) return x * 2 end)
table.concat(doubled, " ") --> "2 4 6"
```

## Recursión

Una función local puede llamarse a sí misma. Declárala con `local function`, para que el nombre sea visible dentro de su propio cuerpo:

```lua
local function factorial(n)
  if n <= 1 then return 1 end
  return n * factorial(n - 1)
end
factorial(5) --> 120
```

## Métodos

Un método es una función dentro de una tabla que recibe la tabla como primer argumento, llamado `self`. La sintaxis con dos puntos hace eso por ti:

```lua
local account = { balance = 10 }

function account:deposit(amount)
  self.balance = self.balance + amount
  return self.balance
end

account:deposit(5) --> 15
account.deposit(account, 5) --> 20
```

Siguiente: [Control de flujo y bucles](control.md).
