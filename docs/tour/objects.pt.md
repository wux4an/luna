---
title: Metatabelas e objetos
order: 90
---

# Metatabelas e objetos

Ao final desta página você sabe mudar o comportamento das tabelas com metatabelas e escrever classes com herança. O Lua não tem classes: uma tabela com uma metatabela basta para construir objetos.

## Metatabelas

Uma metatabela é uma tabela cujos campos, os metamétodos, o Lua lê quando uma operação precisa deles. `setmetatable(t, mt)` a define e retorna `t`. `getmetatable(t)` a lê. Muitas tabelas podem compartilhar uma mesma metatabela:

```lua
local t = {}
local mt = {}
setmetatable(t, mt) == t --> true
getmetatable(t) == mt --> true
```

## Index e newindex

Quando você lê uma chave que a tabela não tem, o Lua usa o `__index` da metatabela: uma tabela para ler, ou uma função chamada com a tabela e a chave. `__newindex` roda quando você atribui a uma chave que a tabela não tem. `rawget` e `rawset` pulam os metamétodos; use-os dentro de um deles para que ele não se dispare sozinho:

```lua
local defaults = {host = "localhost", port = 8080}
local config = setmetatable({port = 9000}, {__index = defaults})
config.port --> 9000
config.host --> "localhost"
rawget(config, "host") --> nil

local settings = setmetatable({mode = "fast"}, {
  __newindex = function(t, key, value) error("unknown setting: " .. key, 2) end,
})
settings.mode = "slow"
local ok, err = pcall(function() settings.speed = 1 end)
err:match("unknown setting: speed") --> "unknown setting: speed"
```

## Operadores

`__add`, `__sub`, `__mul`, `__div`, `__mod`, `__pow`, `__unm` e `__concat` definem operadores. `__lt` e `__le` definem `<` e `<=`, e exigem que os dois operandos sejam tabelas. `__tostring` altera `tostring` e `print`. `__call` torna uma tabela chamável e recebe a tabela como primeiro argumento:

```lua
local Point = {}
Point.__index = Point
Point.__add = function(a, b) return Point.new(a.x + b.x, a.y + b.y) end
Point.__lt = function(a, b) return a.x < b.x end
Point.__tostring = function(p) return ("(%d, %d)"):format(p.x, p.y) end
Point.__call = function(p, k) return p.x * k end

function Point.new(x, y)
  return setmetatable({x = x, y = y}, Point)
end

tostring(Point.new(3, 4) + Point.new(1, 1)) --> "(4, 5)"
Point.new(1, 0) < Point.new(2, 0) --> true
Point.new(3, 4)(2) --> 6
```

## Igualdade

`__eq` roda para `==` somente quando os dois operandos são tabelas e as duas metatabelas têm a mesma função `__eq`. O resultado é convertido para booleano. Caso contrário, `==` compara por referência:

```lua
local function same_id(a, b) return a.id == b.id end
local first = setmetatable({id = 7}, {__eq = same_id})
local second = setmetatable({id = 7}, {__eq = same_id})
local third = setmetatable({id = 7}, {__eq = function(a, b) return a.id == b.id end})

first == second --> true
first == third --> false
```

## Proteção e tabelas fracas

Um campo `__metatable` é o que `getmetatable` retorna, e `setmetatable` então gera um erro. Um campo `__mode` torna a tabela fraca: `"k"` para chaves, `"v"` para valores, `"kv"` para ambos. Uma referência fraca não mantém uma tabela viva; strings, números e booleanos nunca são removidos:

```lua
local locked = setmetatable({}, {__metatable = "locked"})
getmetatable(locked) --> "locked"
setmetatable(locked, {}) --> error: cannot change a protected metatable

local cache = setmetatable({}, {__mode = "v"})
cache.report = {rows = 1000}
collectgarbage()
cache.report --> nil
```

## O que o Lua 5.1 não suporta

- `__len` em uma tabela é ignorado: `#t` conta a própria tabela. Ele só funciona em userdata.
- `__gc` só funciona em userdata.
- `__pairs` não existe: `pairs` sempre usa `next`.
- `__eq`, `__lt` e `__le` nunca rodam para operandos de tipos diferentes.

## Classes e herança

Uma classe é uma tabela que guarda os métodos e é o seu próprio `__index`. O construtor dá a uma tabela nova a classe como metatabela, e `p:method()` passa `p` como `self`. Para uma subclasse, torne o pai o `__index` da subclasse: um método que a subclasse não tem é encontrado no pai, e um método da subclasse pode chamar o do pai diretamente:

```lua
local Animal = {}
Animal.__index = Animal

function Animal.new(name)
  return setmetatable({name = name}, Animal)
end

function Animal:speak() return self.name .. " makes a sound" end
function Animal:sleep() return self.name .. " sleeps" end

local Dog = setmetatable({}, {__index = Animal})
Dog.__index = Dog

function Dog.new(name)
  return setmetatable(Animal.new(name), Dog)
end

function Dog:speak() return Animal.speak(self) .. ": woof" end

local rex = Dog.new("Rex")
rex:speak() --> "Rex makes a sound: woof"
rex:sleep() --> "Rex sleeps"
rawget(rex, "sleep") --> nil
```

[`@std.class`](../std/data.md) cria classes com herança, chamadas de `super` e campos tipados, então você não precisa escrever isso à mão.

Próximo: [Corrotinas](coroutines.md).
