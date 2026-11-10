---
title: Tabelas
order: 30
---

# Tabelas

Ao final desta página você sabe montar tabelas como listas e registros, percorrê-las e usar as funções de `table`. A tabela é a única estrutura de dados do Lua: listas, registros, conjuntos e módulos são todos tabelas.

## Construtores

Itens sem chave formam a parte de lista e recebem as chaves 1, 2, 3. `nome = valor` define um campo de registro. `[expressão] = valor` define qualquer chave. Separe os itens com `,` ou `;`; um separador depois do último item é permitido:

```lua
local server = {
  "alpha",
  "beta",
  host = "example.com",
  ["max-conn"] = 100,
  [8080] = "http-alt",
}
server[2] --> "beta"
server.host --> "example.com"
server["max-conn"] --> 100
```

## Ler, escrever e remover

`t.name` é o mesmo que `t["name"]`. Uma chave ausente dá `nil`, e atribuir `nil` remove a chave:

```lua
local ages = {ada = 36, alan = 41}
ages.grace = 45
ages.alan = nil
ages.grace --> 45
ages.alan --> nil
ages.who --> nil
```

## Chaves

Uma chave pode ser qualquer valor exceto `nil` e `NaN`, que geram um erro. Números são chaves pelo valor, então `1` e `1.0` são a mesma chave, mas `"1"` é outra:

```lua
local t = {}
t[1] = "number"
t["1"] = "string"
t[1.0] --> "number"
rawset(t, nil, 1) --> error: table index is nil
```

## Tabelas são referências

A atribuição e a passagem de argumentos copiam a referência, não a tabela. Duas tabelas são iguais apenas quando são a mesma tabela:

```lua
local a = {1, 2}
local b = a
b[1] = 99
a[1] --> 99
{1, 2} == {1, 2} --> false
```

Para copiar uma tabela, copie os campos num laço. A cópia é rasa: tabelas aninhadas continuam compartilhadas. [`@std.tablex`](../std/data.md) tem `copy`, com uma opção profunda.

```lua
local function copy(t)
  local out = {}
  for k, v in pairs(t) do out[k] = v end
  return out
end

local original = {name = "ada", langs = {"Lua"}}
local clone = copy(original)
clone.name = "grace"
original.name --> "ada"
clone.langs == original.langs --> true
```

## Listas e o operador de tamanho

O Lua conta a partir de 1. `#` dá o tamanho de uma lista:

```lua
local primes = {2, 3, 5, 7}
primes[0] --> nil
primes[#primes + 1] = 11
#primes --> 5
```

`#` é definido apenas para uma lista sem buracos (sem `nil` entre o primeiro e o último item). Com um buraco, pode retornar qualquer borda. Mantenha a contagem num campo seu, guarde `false` onde falta um valor ou use `table.maxn(t)`, que percorre a tabela inteira:

```lua
local sparse = {}
sparse[1] = "a"
sparse[5] = "e"
table.maxn(sparse) --> 5
```

## Laços com ipairs, pairs e next

`ipairs` visita 1, 2, 3 em ordem e para no primeiro `nil`. `pairs` visita cada chave numa ordem não fixa, então ordene as chaves quando a ordem importar. Durante um laço `pairs` você pode alterar ou remover campos, mas adicionar uma chave é indefinido:

```lua
local ages = {ada = 36, alan = 41, grace = 45}
local names = {}
for name in pairs(ages) do names[#names + 1] = name end
table.sort(names)
table.concat(names, ", ") --> "ada, alan, grace"
```

`next(t)` retorna a primeira chave e o primeiro valor, ou `nil` para uma tabela vazia:

```lua
next({}) == nil --> true
next({ada = 36}) --> "ada", 36
```

## Inserir, remover e juntar

`table.insert(t, v)` acrescenta, e `table.insert(t, pos, v)` desloca os itens seguintes para cima. `table.remove(t)` remove o último item, e `table.remove(t, pos)` desloca os itens seguintes para baixo. `table.concat(t, sep)` une strings e números:

```lua
local queue = {"b", "c"}
table.insert(queue, "d")
table.insert(queue, 1, "a")
table.concat(queue, ", ") --> "a, b, c, d"
table.remove(queue) --> "d"
table.remove(queue, 1) --> "a"
```

## Ordenação

`table.sort` ordena no lugar usando `<`, ou uma função que diz quando `a` vem antes de `b`. A ordenação não é estável, e a função precisa ser uma ordem estrita (`<`, não `<=`):

```lua
local users = {{name = "grace", age = 45}, {name = "ada", age = 36}}
table.sort(users, function(a, b) return a.age < b.age end)
users[1].name --> "ada"
```

## Desempacotamento

No Lua 5.1 a função é o global `unpack`, não `table.unpack`. Argumentos opcionais dão a primeira e a última posição:

```lua
unpack({"a", "b", "c"}) --> "a", "b", "c"
unpack({"a", "b", "c"}, 2, 3) --> "b", "c"
```

Próximo: [Funções e closures](functions.md).
