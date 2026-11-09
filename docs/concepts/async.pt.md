---
title: Concorrência
order: 60
---

# Concorrência

O luna executa tarefas com [`@std.async`]. Uma tarefa é uma função que pode esperar por algo, como um temporizador, um arquivo, um socket ou outro programa, enquanto outras tarefas continuam rodando. As tarefas rodam em uma única thread, a menos que você inicie uma thread de propósito com [`async.thread`]. Você escreve código que se lê de cima para baixo, e uma espera parece uma chamada normal.

O desenho tem três partes. Cada uma responde a um problema que outros sistemas resolvem de outra forma.

## As esperas executam as outras tarefas

Uma função que espera mantém a sua assinatura comum, dentro de uma tarefa e fora dela. `time.sleep` é um exemplo, e [`@std.process`] e [`@std.net`] esperam do mesmo modo. Quando o seu código principal espera, o luna executa as outras tarefas até a espera terminar. Você não escreve um laço de eventos. Algumas linguagens marcam essas funções com uma palavra-chave, como `async`. O Lua não tem essa palavra-chave, então o luna mantém a função como ela é.

## Grupos encerram as suas tarefas

O `group` de [`@std.async`] inicia tarefas e espera até todas terminarem. Ele retorna os resultados na ordem em que você as iniciou, e não na ordem em que terminaram:

```lua
local async = require("@std.async")
local time = require("@std.time")

local results = async.group(function(g)
  g:spawn(function() time.sleep(0.2) return "slow" end)
  g:spawn(function() time.sleep(0.05) return "fast" end)
end)
results[1] --> "slow"
results[2] --> "fast"
```

Quando uma tarefa falha, o grupo cancela as outras e levanta o erro. Uma tarefa irmã que espera cinco segundos não atrasa a falha. A mesma regra impede que uma tarefa sobreviva ao código que a iniciou.

[`async.timeout`] executa uma função com um limite de tempo. Ele retorna `nil`, uma mensagem e o código `timeout` quando o tempo se esgota:

```lua
local async = require("@std.async")
local time = require("@std.time")

local value, message, code = async.timeout(0.05, function() time.sleep(1) return "late" end)
value --> nil
code --> "timeout"
```

## Onde uma espera pode acontecer

Uma espera funciona dentro de uma tarefa, dentro de uma coroutine e dentro de `pcall`. O runtime do luna deixa uma espera atravessar `pcall` e `coroutine.wrap`, então um `pcall` em volta de uma espera não a interrompe:

```lua
local async = require("@std.async")
local time = require("@std.time")

local results = async.group(function(g)
  g:spawn(function()
    local ok, value = pcall(function()
      time.sleep(0.05)
      return "waited"
    end)
    return value
  end)
end)
results[1] --> "waited"
```

Uma espera não pode acontecer dentro do iterador de um laço `for` genérico, nem dentro de um metamétodo. O Lua 5.1 chama esses pontos a partir do C, e uma chamada em C não pode ceder o controle. O luna informa o problema com uma mensagem clara:

```lua
local async = require("@std.async")
local time = require("@std.time")

local function next_item()
  time.sleep(0.01)
  return nil
end

async.group(function(g)
  g:spawn(function()
    for _ in next_item do end
  end)
end) --> error: cannot wait inside a for iterator
```

A solução é chamar o iterador você mesmo, em um laço `while`, para que a espera aconteça em código comum.

Veja também: [Corrotinas](../tour/coroutines.md), para o mecanismo por baixo, e [Esperas através de pcall](../curiosities/yields.md), para como o luna deixa uma espera atravessar `pcall`.
