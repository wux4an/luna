---
title: Funções e closures
order: 30
---

# Funções e closures

Uma função é um valor. Você pode guardá-la em uma variável, passá-la para outra função ou retorná-la. Uma chamada com argumentos a menos dá `nil` para os que faltam. Argumentos extras são descartados.

```lua
local function square(x) return x * x end
square(4) --> 16
square(4, "ignored") --> 16
```

## Vários resultados

Uma função pode retornar mais de um valor. Quem chama os recebe em várias variáveis, ou recebe todos como argumentos de outra chamada:

```lua
local function minmax(a, b)
  return math.min(a, b), math.max(a, b)
end
minmax(7, 3) --> 3, 7
```

## Argumentos variáveis

`...` representa todos os argumentos que quem chama passou. Conte-os com `select("#", ...)`. O Lua 5.1 não tem `table.pack`, então coloque-os em uma tabela com `{...}` quando precisar de uma lista:

```lua
local function count(...)
  return select("#", ...)
end
count(1, nil, 3) --> 3
count() --> 0
```

## Closures

Uma função guarda as variáveis que usa, mesmo depois que o código que a criou já retornou. Cada chamada da função criadora recebe a sua própria cópia da variável:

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

## Funções como argumentos

Passe uma função para outra função para escolher o que ela faz:

```lua
local function map(list, fn)
  local out = {}
  for i, v in ipairs(list) do out[i] = fn(v) end
  return out
end

local doubled = map({ 1, 2, 3 }, function(x) return x * 2 end)
table.concat(doubled, " ") --> "2 4 6"
```

## Recursão

Uma função local pode chamar a si mesma. Declare-a com `local function`, para que o nome fique visível dentro do seu próprio corpo:

```lua
local function factorial(n)
  if n <= 1 then return 1 end
  return n * factorial(n - 1)
end
factorial(5) --> 120
```

## Métodos

Um método é uma função em uma tabela que recebe a tabela como primeiro argumento, chamado `self`. A sintaxe com dois-pontos faz isso por você:

```lua
local account = { balance = 10 }

function account:deposit(amount)
  self.balance = self.balance + amount
  return self.balance
end

account:deposit(5) --> 15
account.deposit(account, 5) --> 20
```

Próximo: [Controle de fluxo e laços](control.md).
