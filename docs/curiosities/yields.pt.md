---
title: Esperas através de pcall
order: 40
---

# Esperas através de pcall

O Lua 5.1 não consegue pausar uma corrotina dentro de `pcall`. O motivo é que `pcall` é uma função em C, e uma chamada em C não pode ser suspensa. O luna muda isso. O runtime dele substitui `pcall`, `xpcall`, `coroutine.resume` e `coroutine.wrap`, para que uma pausa passe por elas. Você pode chamar `pcall` em volta de código que espera, e a espera funciona.

O efeito aparece em corrotinas comuns. Um yield dentro de `pcall` passa para quem chamou, e o valor enviado de volta se torna o resultado do yield:

```lua
local co = coroutine.create(function()
  local ok, value = pcall(coroutine.yield, "passed through pcall")
  return ok, value
end)
select(2, coroutine.resume(co)) --> "passed through pcall"
coroutine.resume(co, "resumed") --> true, true, "resumed"
```

## Por que a substituição existe

[`@std.async`] espera fazendo yield. O seu yield carrega uma marca que o escalonador reconhece. Muitas bibliotecas envolvem uma chamada em `pcall` para capturar erros: um manipulador web, um laço de repetição, uma etapa de limpeza. Se um `pcall` interrompesse o yield, cada espera dentro dessas funções falharia. Um programa precisaria então saber, em cada chamada, se algum `pcall` ficava entre ela e o escalonador.

Deixar o yield atravessar `pcall` elimina essa pergunta. Uma função que espera pode ser chamada de qualquer lugar, como descreve [Concorrência](../concepts/async.md).

## O que é substituído

As substituições se comportam como as originais em tudo, exceto nos yields. Os erros são capturados como antes, e os resultados são os mesmos.

O limite que resta é o próprio do Lua: um iterador chamado por um laço `for`, e um metamétodo, são chamados a partir do C. Uma espera ali não consegue atravessar, e o luna informa esse erro em vez de travar.

Veja também: [Corrotinas](../tour/coroutines.md), com o básico dos yields, e [Concorrência](../concepts/async.md), com as tarefas construídas sobre eles.
