---
title: Funcții
order: 40
---

# Funcții

Până la finalul paginii poți defini funcții, returna și primi mai multe valori, scrie argumente variabile și folosi closure-uri și metode.

## Definirea funcțiilor

O funcție este o valoare. Trei forme definesc una. `function name() end` este o scurtătură pentru `name = function() end`:

```lua
local function square(x) return x * x end
local cube = function(x) return x * x * x end
local math2 = {}
function math2.double(x) return x * 2 end

square(4) --> 16
cube(2) --> 8
math2.double(21) --> 42
```

Folosește `local function f` pentru recursivitate: numele `f` este vizibil în corpul funcției. Cu `local f = function`, nu este:

```lua
local function factorial(n)
  if n <= 1 then return 1 end
  return n * factorial(n - 1)
end
factorial(5) --> 120
```

## Parametri

Lua nu verifică numărul argumentelor. Un parametru lipsă este `nil`, iar un argument în plus este ignorat:

```lua
local function greet(name, greeting)
  return (greeting or "Hello") .. ", " .. name
end
greet("Ada") --> "Hello, Ada"
greet("Ada", "Hi", "ignored") --> "Hi, Ada"
```

## Mai multe rezultate

O funcție poate returna oricâte valori. Un apel dă toate valorile doar când este ultima expresie dintr-o listă. În rest dă o singură valoare, iar parantezele o reduc la una:

```lua
local function three() return 1, 2, 3 end

local low, mid = three()
mid --> 2
#{three()} --> 3
#{three(), three()} --> 4
#{(three())} --> 1
```

O funcție fără `return` dă zero valori, ceea ce nu este același lucru cu `nil`:

```lua
local function nothing() end
select("#", nothing()) --> 0
select("#", nil) --> 1
```

## Argumente variabile

`...` adună argumentele în plus și se extinde la toate. `select("#", ...)` le numără, inclusiv `nil`. `select(n, ...)` returnează argumentele de la poziția n încolo. `{...}` face o listă, dar lungimea ei nu este sigură când un argument este `nil`, deci păstrează numărul:

```lua
local function pack(...)
  return {n = select("#", ...), ...}
end
local args = pack("ada", nil, 8080)
args.n --> 3
args[3] --> 8080
select(2, "a", "b", "c") --> "b", "c"
```

Lua 5.1 nu are `table.pack`. În interiorul unei funcții, doar `...` ține argumentele în plus; în schimb, variabila globală `arg` ține linia de comandă a scriptului.

## Closure-uri

O funcție păstrează accesul la variabilele locale ale codului care a creat-o (upvalue-urile ei). Fiecare apel al creatorului își creează propriile variabile, iar fiecare iterație a unei bucle creează o variabilă de buclă nouă:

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

## Apeluri de coadă

Un apel de forma `return f(args)` refolosește cadrul stivei, deci recursia în poziție de coadă nu depășește niciodată stiva. `return 1 + f(args)` nu este apel de coadă:

```lua
local function sum(n, total)
  if n == 0 then return total end
  return sum(n - 1, total + n)
end
sum(1000000, 0) --> 500000500000
```

## Metode și self

`t:name(args)` este o scurtătură pentru `t.name(t, args)`. O definiție `function t:name()` adaugă primul parametru ascuns `self`. Dacă folosești `.` unde ai vrea `:`, `self` are valoarea greșită:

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

## Apeluri fără paranteze

Dacă singurul argument este un literal de șir sau un constructor de tabel, parantezele sunt opționale. Forma cu tabel este modul obișnuit de a da argumente cu nume:

```lua
local function connect(options)
  return options.host .. ":" .. options.port
end
connect{host = "example.com", port = 8080} --> "example.com:8080"
string.upper"hello" --> "HELLO"
```

Urmează: [Controlul fluxului](control.md).
