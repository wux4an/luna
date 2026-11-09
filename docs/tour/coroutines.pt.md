---
title: Corrotinas
order: 80
---

# Corrotinas

Uma corrotina é uma função que pode parar no meio e continuar depois. Ela para com `coroutine.yield`, e passa valores para fora. `coroutine.resume` a continua e passa valores para dentro. As corrotinas rodam uma de cada vez: nada roda em paralelo com elas.

```lua
local co = coroutine.create(function(a, b)
  local c = coroutine.yield(a + b)
  return "got " .. c
end)

local ok, sum = coroutine.resume(co, 1, 2)
ok --> true
sum --> 3
coroutine.status(co) --> "suspended"

local done, text = coroutine.resume(co, "x")
text --> "got x"
coroutine.status(co) --> "dead"
```

O primeiro `resume` inicia a função com `1` e `2`. A função cede `3`. O segundo `resume` envia `"x"` de volta como resultado do `yield`, e a função retorna.

## Geradores

`coroutine.wrap` retorna uma função em vez de uma corrotina. Cada chamada retoma a corrotina, e cada `yield` vira um resultado. Quando a função termina, a chamada não retorna nada. Isso torna a função embrulhada um bom iterador para `for`:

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

## Erros e corrotinas mortas

Um erro dentro de uma corrotina a interrompe, e `resume` retorna `false` com o erro. Uma corrotina morta não pode ser retomada:

```lua
local co = coroutine.create(function() error("failed", 0) end)
local ok, err = coroutine.resume(co)
ok --> false
err --> "failed"
select(2, coroutine.resume(co)) --> "cannot resume dead coroutine"
```

## Esperar sem bloquear

Uma corrotina é o mecanismo por trás da espera no luna. [`@std.async`] roda tarefas que esperam por arquivos, sockets e temporizadores, e as outras tarefas rodam enquanto uma espera. Você não escreve o escalonador por conta própria. [Concorrência](../concepts/async.md) explica como as tarefas funcionam, e onde uma espera não pode acontecer.

Próximo: [Armadilhas do Lua 5.1](gotchas.md).
