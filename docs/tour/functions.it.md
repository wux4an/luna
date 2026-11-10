---
title: Funzioni e closure
order: 40
---

# Funzioni e closure

Alla fine di questa pagina sai definire funzioni, restituire e ricevere più valori, scrivere argomenti variabili, e usare closure e metodi.

## Definire funzioni

Una funzione è un valore. Esistono tre forme per definirne una. `function name() end` è una scorciatoia per `name = function() end`:

```lua
local function square(x) return x * x end
local cube = function(x) return x * x * x end
local math2 = {}
function math2.double(x) return x * 2 end

square(4) --> 16
cube(2) --> 8
math2.double(21) --> 42
```

Usa `local function f` per la ricorsione: il nome `f` è visibile dentro il corpo. Con `local f = function`, non lo è.

```lua
local function factorial(n)
  if n <= 1 then return 1 end
  return n * factorial(n - 1)
end
factorial(5) --> 120
```

## Parametri

Lua non controlla il numero di argomenti. Un parametro mancante è `nil`, e un argomento in più viene scartato:

```lua
local function greet(name, greeting)
  return (greeting or "Hello") .. ", " .. name
end
greet("Ada") --> "Hello, Ada"
greet("Ada", "Hi", "ignored") --> "Hi, Ada"
```

## Più risultati

Una funzione può restituire un numero qualsiasi di valori. Una chiamata dà tutti i valori solo quando è l'ultima espressione di una lista. In ogni altro punto dà un solo valore, e le parentesi lo riducono a uno:

```lua
local function three() return 1, 2, 3 end

local low, mid = three()
mid --> 2
#{three()} --> 3
#{three(), three()} --> 4
#{(three())} --> 1
```

Una funzione senza `return` non dà nessun valore, che non è la stessa cosa di `nil`:

```lua
local function nothing() end
select("#", nothing()) --> 0
select("#", nil) --> 1
```

## Argomenti variabili

`...` raccoglie gli argomenti in più, ed è sostituito da tutti loro. `select("#", ...)` li conta, `nil` compreso. `select(n, ...)` restituisce gli argomenti dalla posizione n in poi. `{...}` crea un array, ma la sua lunghezza non è affidabile quando un argomento è `nil`, quindi conserva il conteggio:

```lua
local function pack(...)
  return {n = select("#", ...), ...}
end
local args = pack("ada", nil, 8080)
args.n --> 3
args[3] --> 8080
select(2, "a", "b", "c") --> "b", "c"
```

Lua 5.1 non ha `table.pack`. Dentro una funzione, solo `...` contiene gli argomenti in più; la globale `arg` contiene la riga di comando dello script.

## Closure

Una funzione conserva l'accesso alle variabili locali del codice che l'ha creata (i suoi upvalue). Ogni chiamata della funzione che le crea produce variabili proprie, e ogni iterazione di un ciclo crea una nuova variabile di ciclo:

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

## Chiamate in coda

Una chiamata nella forma `return f(args)` riusa il frame dello stack, quindi la ricorsione in coda non causa mai un overflow. `return 1 + f(args)` non è una chiamata in coda:

```lua
local function sum(n, total)
  if n == 0 then return total end
  return sum(n - 1, total + n)
end
sum(1000000, 0) --> 500000500000
```

## Metodi e self

`t:name(args)` è una scorciatoia per `t.name(t, args)`. Una definizione `function t:name()` aggiunge il primo parametro nascosto `self`. Usare `.` dove intendevi `:` lascia `self` con il valore sbagliato:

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

## Chiamate senza parentesi

Se l'unico argomento è un letterale stringa o un costruttore di tabella, le parentesi sono facoltative. La forma con la tabella è il modo abituale per passare argomenti con nome:

```lua
local function connect(options)
  return options.host .. ":" .. options.port
end
connect{host = "example.com", port = 8080} --> "example.com:8080"
string.upper"hello" --> "HELLO"
```

Avanti: [Controllo di flusso e cicli](control.md).
