---
title: Corrotinas
order: 100
---

# Corrotinas

Ao final desta página você sabe pausar e retomar funções, passar valores nos dois sentidos e escrever geradores. Uma corrotina é uma função que pode parar no meio e continuar depois. As corrotinas rodam uma de cada vez: nada roda em paralelo.

## Resume e yield

`coroutine.create(f)` cria uma corrotina sem executá-la. `coroutine.resume(co, ...)` a inicia ou a continua. `coroutine.yield(...)` a para e envia valores para `resume`. Os valores do próximo `resume` voltam do `yield`, e o valor final de retorno é o último resultado de `resume`:

```lua
local co = coroutine.create(function(a, b)
  local c = coroutine.yield(a + b)
  return "got " .. c
end)

coroutine.resume(co, 1, 2) --> true, 3
coroutine.status(co) --> "suspended"
coroutine.resume(co, "x") --> true, "got x"
coroutine.status(co) --> "dead"
```

## Estados

`coroutine.status` retorna `suspended` (criada, ou parada num `yield`), `running`, `normal` (ela retomou outra corrotina e está esperando) ou `dead` (retornou ou gerou um erro). `coroutine.running()` retorna a corrotina atual, ou `nil` no programa principal:

```lua
local outer
outer = coroutine.create(function()
  local inner = coroutine.create(function() return coroutine.status(outer) end)
  local _, status_of_outer = coroutine.resume(inner)
  return status_of_outer, coroutine.status(coroutine.running())
end)
coroutine.resume(outer) --> true, "normal", "running"
coroutine.running() --> nil
```

## Geradores

`coroutine.wrap(f)` retorna uma função em vez de uma corrotina. Cada chamada a retoma, e cada `yield` vira um resultado. Isso faz dela um bom iterador para `for`:

```lua
local function range(n)
  return coroutine.wrap(function()
    for i = 1, n do coroutine.yield(i) end
  end)
end

local out = {}
for i in range(4) do out[#out + 1] = i end
table.concat(out, " ") --> "1 2 3 4"
```

## Erros numa corrotina

Um erro para a corrotina. `resume` retorna `false` e o erro, e a corrotina fica morta. Uma função criada por `wrap` gera o erro de novo no chamador:

```lua
local co = coroutine.create(function() error("failed", 0) end)
coroutine.resume(co) --> false, "failed"
coroutine.resume(co) --> false, "cannot resume dead coroutine"

local gen = coroutine.wrap(function() error("failed", 0) end)
gen() --> error: failed
```

## Yield através de pcall

No Lua 5.1 original, um yield não pode atravessar um `pcall`, um `xpcall` ou um metamétodo: ele gera o erro "attempt to yield across metamethod/C-call boundary". O runtime do luna substitui `pcall`, `xpcall` e `coroutine.resume` para que um yield atravesse `pcall` e `xpcall`:

```lua no-run
local co = coroutine.wrap(function()
  local ok, value = pcall(function()
    local answer = coroutine.yield("waiting")
    return answer * 2
  end)
  return ok, value
end)

print(co()) --> waiting
print(co(21)) --> true 42
```

Uma espera dentro da função iteradora de um `for` genérico, ou dentro de um metamétodo, ainda falha, porque o Lua chama ambos por meio de C. Chame esse iterador à mão.

## Esperar sem bloquear

Corrotinas são o mecanismo por trás da espera no luna. [`@std.async`](../std/concurrency.md) executa tarefas que esperam por arquivos, sockets e temporizadores, enquanto as outras tarefas rodam. [Concorrência](../concepts/async.md) explica como.

Próximo: [Armadilhas do Lua 5.1](gotchas.md).
