---
title: Funções e closures
order: 40
---

# Funções e closures

Ao final desta página você sabe definir funções, retornar e receber vários valores, escrever argumentos variáveis e usar closures e métodos.

## Definindo funções

Uma função é um valor. Três formas definem uma função. `function name() end` é uma abreviação de `name = function() end`:

```lua
local function square(x) return x * x end
local cube = function(x) return x * x * x end
local math2 = {}
function math2.double(x) return x * 2 end

square(4) --> 16
cube(2) --> 8
math2.double(21) --> 42
```

Use `local function f` para recursão: o nome `f` fica visível dentro do corpo. Com `local f = function`, não fica.

```lua
local function factorial(n)
  if n <= 1 then return 1 end
  return n * factorial(n - 1)
end
factorial(5) --> 120
```

## Parâmetros

O Lua não confere o número de argumentos. Um parâmetro que falta é `nil`, e um argumento extra é descartado:

```lua
local function greet(name, greeting)
  return (greeting or "Hello") .. ", " .. name
end
greet("Ada") --> "Hello, Ada"
greet("Ada", "Hi", "ignored") --> "Hi, Ada"
```

## Vários resultados

Uma função pode retornar qualquer número de valores. Uma chamada entrega todos eles apenas quando é a última expressão de uma lista. Em qualquer outro lugar ela entrega um valor, e os parênteses a reduzem a um:

```lua
local function three() return 1, 2, 3 end

local low, mid = three()
mid --> 2
#{three()} --> 3
#{three(), three()} --> 4
#{(three())} --> 1
```

Uma função sem `return` retorna zero valores, o que não é o mesmo que `nil`:

```lua
local function nothing() end
select("#", nothing()) --> 0
select("#", nil) --> 1
```

## Argumentos variáveis

`...` reúne os argumentos extras e se expande para todos eles. `select("#", ...)` os conta, incluindo `nil`. `select(n, ...)` retorna os argumentos a partir da posição n. `{...}` cria uma lista, mas o tamanho dela não é confiável quando um argumento é `nil`, então mantenha a contagem:

```lua
local function pack(...)
  return {n = select("#", ...), ...}
end
local args = pack("ada", nil, 8080)
args.n --> 3
args[3] --> 8080
select(2, "a", "b", "c") --> "b", "c"
```

O Lua 5.1 não tem `table.pack`. Dentro de uma função, só `...` guarda os argumentos extras; o global `arg` guarda a linha de comando do script.

## Closures

Uma função mantém acesso às variáveis locais do código que a criou (os seus upvalues). Cada chamada da função que a cria gera as suas próprias variáveis, e cada iteração de um laço cria uma nova variável de laço:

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

## Chamadas de cauda

Uma chamada na forma `return f(args)` reaproveita o quadro da pilha, então a recursão em posição de cauda nunca estoura a pilha. `return 1 + f(args)` não é uma chamada de cauda:

```lua
local function sum(n, total)
  if n == 0 then return total end
  return sum(n - 1, total + n)
end
sum(1000000, 0) --> 500000500000
```

## Métodos e self

`t:name(args)` é uma abreviação de `t.name(t, args)`. Uma definição `function t:name()` acrescenta o primeiro parâmetro oculto `self`. Usar `.` onde você queria `:` deixa `self` com o valor errado:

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

## Chamadas sem parênteses

Se o único argumento for uma string literal ou um construtor de tabela, os parênteses são opcionais. A forma com tabela é o jeito usual de passar argumentos nomeados:

```lua
local function connect(options)
  return options.host .. ":" .. options.port
end
connect{host = "example.com", port = 8080} --> "example.com:8080"
string.upper"hello" --> "HELLO"
```

Próximo: [Controle de fluxo](control.md).
