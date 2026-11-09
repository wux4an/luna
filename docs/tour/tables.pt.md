---
title: Tabelas
order: 20
---

# Tabelas

Uma tabela é a única estrutura de dados do Lua. Ela funciona como uma lista, um registro, um dicionário ou um objeto. Você escreve uma tabela com chaves, e lê um campo com ponto ou com colchetes:

```lua
local ages = {ada = 36, alan = 41}
ages.ada --> 36
ages["alan"] --> 41
ages.grace --> nil
```

Uma chave ausente dá `nil`. Escrever `nil` em uma chave a remove.

## Listas

Uma lista é uma tabela com as chaves 1, 2, 3 e assim por diante. O Lua conta a partir de 1. O operador `#` dá o tamanho de uma lista:

```lua
local primes = {2, 3, 5, 7}
primes[1] --> 2
primes[0] --> nil
#primes --> 4
```

Use `table.insert` para adicionar um valor, e `table.remove` para tirar um. Ambos trabalham no fim da lista quando você não informa uma posição:

```lua
local queue = { "b", "c" }
table.insert(queue, "d")
table.insert(queue, 1, "a")
table.concat(queue, ", ") --> "a, b, c, d"
table.remove(queue) --> "d"
table.remove(queue, 1) --> "a"
table.concat(queue, ", ") --> "b, c"
```

Para ordenar uma lista, passe para `table.sort` uma função que diz quando um valor vem primeiro:

```lua
local scores = { 72, 95, 88 }
table.sort(scores, function(a, b) return a > b end)
table.concat(scores, " ") --> "95 88 72"
```

## Laços sobre uma tabela

`ipairs` visita as chaves 1, 2, 3 em ordem, e para no primeiro `nil`. `pairs` visita todas as chaves, em nenhuma ordem fixa. Ordene as chaves você mesmo quando a ordem importar:

```lua
local primes = {2, 3, 5, 7}
local total = 0
for _, n in ipairs(primes) do total = total + n end
total --> 17

local ages = {ada = 36, alan = 41}
local keys = {}
for key in pairs(ages) do keys[#keys + 1] = key end
table.sort(keys)
table.concat(keys, ", ") --> "ada, alan"
```

## Tabelas são referências

Atribuir uma tabela copia a referência, não o conteúdo. Os dois nomes veem a mesma tabela:

```lua
local a = {1, 2}
local b = a
b[1] = 99
a[1] --> 99
a == b --> true
{1, 2} == {1, 2} --> false
```

Duas tabelas são iguais só quando são a mesma tabela. Para copiar uma tabela, escreva um laço. [`@std.tablex`] tem `copy`, e `copy(t, {deep = true})` também copia as tabelas dentro dela.

## Tabelas aninhadas

Uma tabela pode guardar outras tabelas. Leia um campo aninhado encadeando as chaves:

```lua
local people = {{name = "Ada", langs = {"Lua", "C"}}}
people[1].langs[2] --> "C"
#people[1].langs --> 2
```

## Desempacotando uma lista

No Lua 5.1 a função se chama `unpack`, não `table.unpack`. Ela retorna os valores de uma lista como vários resultados:

```lua
unpack({ "a", "b" }) --> "a", "b"
```

Próximo: [Funções e closures](functions.md).
