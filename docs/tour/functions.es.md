---
title: Funciones
order: 40
---

# Funciones

Al terminar esta página podrás definir funciones, devolver y recibir varios valores, escribir argumentos variables, y usar clausuras y métodos.

## Definir funciones

Una función es un valor. Hay tres formas de definir una. `function name() end` es una forma abreviada de `name = function() end`:

```lua
local function square(x) return x * x end
local cube = function(x) return x * x * x end
local math2 = {}
function math2.double(x) return x * 2 end

square(4) --> 16
cube(2) --> 8
math2.double(21) --> 42
```

Usa `local function f` para la recursión: el nombre `f` es visible dentro del cuerpo. Con `local f = function` no lo es.

```lua
local function factorial(n)
  if n <= 1 then return 1 end
  return n * factorial(n - 1)
end
factorial(5) --> 120
```

## Parámetros

Lua no comprueba el número de argumentos. Un parámetro que falta es `nil`, y un argumento de más se descarta:

```lua
local function greet(name, greeting)
  return (greeting or "Hello") .. ", " .. name
end
greet("Ada") --> "Hello, Ada"
greet("Ada", "Hi", "ignored") --> "Hi, Ada"
```

## Varios resultados

Una función puede devolver cualquier número de valores. Una llamada da todos ellos solo cuando es la última expresión de una lista. En cualquier otro lugar da un solo valor, y los paréntesis lo reducen a uno:

```lua
local function three() return 1, 2, 3 end

local low, mid = three()
mid --> 2
#{three()} --> 3
#{three(), three()} --> 4
#{(three())} --> 1
```

Una función sin `return` da cero valores, lo que no es lo mismo que `nil`:

```lua
local function nothing() end
select("#", nothing()) --> 0
select("#", nil) --> 1
```

## Argumentos variables

`...` recoge los argumentos extra, y se expande a todos ellos. `select("#", ...)` los cuenta, incluidos los `nil`. `select(n, ...)` devuelve los argumentos desde la posición n. `{...}` crea una lista, pero su longitud no es fiable cuando un argumento es `nil`, así que guarda el conteo:

```lua
local function pack(...)
  return {n = select("#", ...), ...}
end
local args = pack("ada", nil, 8080)
args.n --> 3
args[3] --> 8080
select(2, "a", "b", "c") --> "b", "c"
```

Lua 5.1 no tiene `table.pack`. Dentro de una función, solo `...` contiene los argumentos extra; la global `arg` contiene la línea de comandos del script.

## Clausuras

Una función conserva acceso a las variables locales del código que la creó (sus upvalues). Cada llamada a la función que la crea genera sus propias variables, y cada iteración de un bucle crea una variable de bucle nueva:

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

local fns = {}
for i = 1, 3 do fns[i] = function() return i end end
fns[1]() --> 1
```

## Llamadas en cola

Una llamada con la forma `return f(args)` reutiliza el marco de pila, así que la recursión en posición de cola nunca desborda la pila. `return 1 + f(args)` no es una llamada en cola:

```lua
local function sum(n, total)
  if n == 0 then return total end
  return sum(n - 1, total + n)
end
sum(1000000, 0) --> 500000500000
```

## Métodos y self

`t:name(args)` es una forma abreviada de `t.name(t, args)`. Una definición `function t:name()` añade el primer parámetro oculto `self`. Si usas `.` cuando querías `:`, `self` queda con un valor incorrecto:

```lua
local account = {balance = 10}

function account:deposit(amount)
  self.balance = self.balance + amount
  return self.balance
end

account:deposit(5) --> 15
account.deposit(account, 5) --> 20
account.deposit(5) --> error: attempt to index local 'self'
```

## Llamadas sin paréntesis

Si el único argumento es una cadena literal o un constructor de tabla, los paréntesis son opcionales. La forma con tabla es la habitual para dar argumentos con nombre:

```lua
local function connect(options)
  return options.host .. ":" .. options.port
end
connect{host = "example.com", port = 8080} --> "example.com:8080"
string.upper"hello" --> "HELLO"
```

Siguiente: [Control de flujo](control.md).
