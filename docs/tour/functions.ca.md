---
title: Funcions i clausures
order: 40
---

# Funcions i clausures

Al final d'aquesta pàgina sabràs definir funcions, retornar i rebre diversos valors, escriure arguments variables, i usar clausures i mètodes.

## Definir funcions

Una funció és un valor. Hi ha tres formes de definir-ne una. `function name() end` és una drecera per a `name = function() end`:

```lua
local function square(x) return x * x end
local cube = function(x) return x * x * x end
local math2 = {}
function math2.double(x) return x * 2 end

square(4) --> 16
cube(2) --> 8
math2.double(21) --> 42
```

Usa `local function f` per a la recursió: el nom `f` és visible dins del cos. Amb `local f = function`, no ho és.

```lua
local function factorial(n)
  if n <= 1 then return 1 end
  return n * factorial(n - 1)
end
factorial(5) --> 120
```

## Paràmetres

Lua no comprova el nombre d'arguments. Un paràmetre que falta és `nil`, i un argument sobrant s'ignora:

```lua
local function greet(name, greeting)
  return (greeting or "Hello") .. ", " .. name
end
greet("Ada") --> "Hello, Ada"
greet("Ada", "Hi", "ignored") --> "Hi, Ada"
```

## Diversos resultats

Una funció pot retornar qualsevol nombre de valors. Una crida els dona tots només quan és l'última expressió d'una llista. En qualsevol altre lloc dona un sol valor, i els parèntesis el redueixen a un:

```lua
local function three() return 1, 2, 3 end

local low, mid = three()
mid --> 2
#{three()} --> 3
#{three(), three()} --> 4
#{(three())} --> 1
```

Una funció sense `return` no dona cap valor, que no és el mateix que `nil`:

```lua
local function nothing() end
select("#", nothing()) --> 0
select("#", nil) --> 1
```

## Arguments variables

`...` recull els arguments sobrants, i s'expandeix a tots. `select("#", ...)` els compta, `nil` inclòs. `select(n, ...)` retorna els arguments a partir de la posició n. `{...}` fa una llista, però la seva longitud no és fiable quan un argument és `nil`, així que guarda el recompte:

```lua
local function pack(...)
  return {n = select("#", ...), ...}
end
local args = pack("ada", nil, 8080)
args.n --> 3
args[3] --> 8080
select(2, "a", "b", "c") --> "b", "c"
```

A Lua 5.1 no hi ha `table.pack`. Dins d'una funció, només `...` conté els arguments sobrants; la global `arg` conté la línia d'ordres de l'script.

## Clausures

Una funció conserva l'accés a les variables locals del codi que la va crear (els seus upvalues). Cada crida del constructor crea les seves pròpies variables, i cada iteració d'un bucle crea una variable de bucle nova:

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

## Crides de cua

Una crida de la forma `return f(args)` reutilitza el marc de la pila, així que la recursió en posició de cua no desborda la pila. `return 1 + f(args)` no és una crida de cua:

```lua
local function sum(n, total)
  if n == 0 then return total end
  return sum(n - 1, total + n)
end
sum(1000000, 0) --> 500000500000
```

## Mètodes i self

`t:name(args)` és una drecera per a `t.name(t, args)`. Una definició `function t:name()` afegeix el primer paràmetre ocult `self`. Si uses `.` quan volies `:`, `self` té un valor incorrecte:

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

## Crides sense parèntesis

Si l'únic argument és un literal de cadena o un constructor de taula, els parèntesis són opcionals. La forma amb taula és la manera habitual de passar arguments amb nom:

```lua
local function connect(options)
  return options.host .. ":" .. options.port
end
connect{host = "example.com", port = 8080} --> "example.com:8080"
string.upper"hello" --> "HELLO"
```

Següent: [Flux de control i bucles](control.md).
