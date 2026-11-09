---
title: Metatabelas e objetos
order: 70
---

# Metatabelas e objetos

O Lua não tem classes. Uma tabela com uma metatabela se comporta de forma diferente de uma tabela comum, e isso basta para construir objetos. Uma metatabela é uma tabela com campos que o Lua lê quando uma operação precisa deles. Esses campos se chamam metamétodos.

`__index` é o mais usado. Quando você lê uma chave que a tabela não tem, o Lua a procura em `__index`. Coloque os métodos em uma tabela, e faça dela o `__index` dos objetos:

```lua
local Point = {}
Point.__index = Point

function Point.new(x, y)
  return setmetatable({ x = x, y = y }, Point)
end

function Point:length2()
  return self.x * self.x + self.y * self.y
end

local p = Point.new(3, 4)
p:length2() --> 25
rawget(p, "length2") --> nil
```

O objeto não tem o campo `length2`. Quando `p` não tem uma chave, o Lua procura em `__index`, que é `Point`, e encontra a função ali. `p:length2()` chama essa função com `p` como `self`.

## Operadores

Metamétodos como `__add`, `__eq`, `__lt`, `__concat` e `__tostring` mudam o que os operadores e `tostring` fazem com as suas tabelas:

```lua
local Point = {}
Point.__index = Point
Point.__add = function(a, b) return Point.new(a.x + b.x, a.y + b.y) end
Point.__eq = function(a, b) return a.x == b.x and a.y == b.y end
Point.__tostring = function(p) return ("(%d, %d)"):format(p.x, p.y) end

function Point.new(x, y)
  return setmetatable({x = x, y = y}, Point)
end

local sum = Point.new(3, 4) + Point.new(1, 1)
tostring(sum) --> "(4, 5)"
sum == Point.new(4, 5) --> true
```

No Lua 5.1, `__eq` só é chamado quando os dois operandos são tabelas, ou os dois são userdata. Para qualquer outro par, `==` é `false`.

## Herança

Para criar uma subclasse, dê à classe a sua própria metatabela, que aponta para a classe-mãe. Assim, um método que a subclasse não tem é encontrado na classe-mãe:

```lua
local Animal = {}
Animal.__index = Animal

function Animal.new(name)
  return setmetatable({ name = name }, Animal)
end

function Animal:speak() return self.name .. " makes a sound" end

function Animal:sleep() return self.name .. " sleeps" end

local Dog = setmetatable({}, { __index = Animal })
Dog.__index = Dog

function Dog.new(name)
  return setmetatable({ name = name }, Dog)
end

function Dog:speak() return self.name .. " barks" end

Dog.new("Rex"):speak() --> "Rex barks"
Dog.new("Rex"):sleep() --> "Rex sleeps"
```

[`@std.class`] cria classes com herança, chamadas `super` e campos tipados, então você não precisa escrever isso à mão.

## Chamadas e valores padrão

`__call` torna uma tabela chamável. `__index` também pode ser uma função, que calcula um valor ausente:

```lua
local counter = setmetatable({n = 0}, {
  __call = function(self, step)
    self.n = self.n + (step or 1)
    return self.n
  end,
})
counter() --> 1
counter(5) --> 6

local defaults = setmetatable({}, {__index = function() return "default" end})
defaults.missing --> "default"
rawget(defaults, "missing") --> nil
```

`rawget` e `rawset` leem e escrevem uma tabela sem os seus metamétodos. Use-os dentro de um metamétodo, para que ele não chame a si mesmo.

Próximo: [Corrotinas](coroutines.md).
