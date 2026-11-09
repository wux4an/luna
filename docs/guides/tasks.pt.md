---
title: Executar coisas ao mesmo tempo
order: 180
---

# Executar coisas ao mesmo tempo

[`@std.async`] executa funções como tarefas. Uma tarefa roda enquanto o código que a iniciou espera, então um programa pode esperar por várias chamadas de rede ou temporizadores ao mesmo tempo. A espera é explícita: uma chamada como [`async.sleep`] ou `task:wait` deixa as outras tarefas rodarem. Este guia inicia uma tarefa, executa várias funções juntas, define um limite de tempo e passa valores entre tarefas.

## Iniciar uma tarefa e esperar por ela

[`async.spawn`] inicia uma função como tarefa e retorna de imediato. `task:wait` espera a tarefa terminar e retorna o que a função devolveu:

```lua
local async = require("@std.async")

local task = async.spawn(function()
  async.sleep(0.01)
  return 42
end)

task:wait() --> 42
```

## Executar várias funções juntas

[`async.all`] executa suas funções ao mesmo tempo, e retorna os resultados na ordem das funções. Se uma delas gerar um erro, as outras são canceladas e o erro é lançado:

```lua
local async = require("@std.async")

local a, b = async.all(
  function() async.sleep(0.02) return "first" end,
  function() return "second" end
)
a --> "first"
b --> "second"
```

[`async.settle`] também espera por todas, mas nunca lança erro. Ele dá um resultado para cada função, para que o programa decida o que fazer com as falhas.

## Definir um limite de tempo

[`async.timeout`] executa uma função com um limite em segundos. Quando o limite passa primeiro, ele retorna `nil`, uma mensagem e o código `timeout`. Tudo o que a função iniciou é cancelado:

```lua
local async = require("@std.async")

local result, message, code = async.timeout(0.05, function()
  async.sleep(5)
  return "done"
end)

result --> nil
code --> "timeout"
```

## Passar valores entre tarefas

[`async.channel`] é uma fila entre tarefas. Um produtor envia valores, e um consumidor os recebe na ordem. `channel:close` avisa o consumidor de que não virão mais valores. `channel:receive` então retorna `nil` com o código `closed`:

```lua
local async = require("@std.async")

local ch = async.channel()
async.spawn(function()
  for i = 1, 3 do ch:send(i) end
  ch:close()
end)

local total = 0
while true do
  local value = ch:receive()
  if value == nil then break end
  total = total + value
end
total --> 6
```

## Esperar por um grupo de tarefas

[`async.group`] executa uma função que inicia tarefas com `g:spawn`. O grupo retorna quando todas as suas tarefas terminaram. Use-o quando as tarefas fazem parte de um mesmo trabalho e precisam terminar todas antes de o trabalho acabar:

```lua
local async = require("@std.async")

local done = {}
async.group(function(g)
  g:spawn(function() async.sleep(0.01) done[#done + 1] = "a" end)
  g:spawn(function() done[#done + 1] = "b" end)
end)
#done --> 2
```

## O que pode dar errado

- `cannot wait inside a for iterator` (`E0220`): uma tarefa espera dentro do iterador de um `for` genérico. O Lua 5.1 não consegue pausar ali. Chame o iterador manualmente, em um laço `while`.
- Uma tarefa que gera um erro e que ninguém espera imprime o erro na stderr. Espere pelas tarefas que importam.
- Uma tarefa que nunca termina mantém o programa rodando. Dê a ela um [`async.timeout`] ou uma forma de parar.

## Veja também

- [Usar um banco de dados](database.md): compartilhar um banco entre tarefas.
- [Executar outros programas](processes.md): esperar por programas que rodam ao mesmo tempo.
