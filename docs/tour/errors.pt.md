---
title: Erros
order: 70
---

# Erros

Ao final desta página você sabe gerar e capturar erros, anexar dados a eles e seguir a convenção do luna para falhas esperadas. Um erro é uma chamada a `error`, e `pcall` faz o papel de um `try`.

## Gerando e capturando

`error(value)` desfaz a pilha. O valor pode ser qualquer valor do Lua. `pcall(f, ...)` retorna `true` e os resultados de `f`, ou `false` e o valor do erro. Um erro que ninguém captura para o script: o luna mostra a mensagem e um traceback, e termina com um código de saída diferente de zero:

```lua
pcall(error, "disk full", 0) --> false, "disk full"
pcall(function(a, b) return a + b end, 1, 2) --> true, 3
pcall(error, {code = 404}) --> false, {code = 404}
```

## Onde a mensagem aponta

Para uma string, `error` acrescenta a posição de um lugar na pilha de chamadas, escolhido pelo segundo argumento. O nível `1` (o padrão) é a linha que chamou `error`. O nível `2` é a linha que chamou a sua função, o que é o certo para verificações de argumentos. O nível `0` não acrescenta nada:

```lua
local function check_port(port)
  if type(port) ~= "number" then error("port must be a number", 2) end
end

local ok, err = pcall(function() check_port("80") end)
err:match(":%d+: (.*)$") --> "port must be a number"
```

## Assert

`assert(value, message)` retorna todos os seus argumentos quando `value` é verdadeiro. Caso contrário, gera `message`, ou `"assertion failed!"`:

```lua
assert(tonumber("42")) --> 42
assert(tonumber("x"), "not a number") --> error: not a number
assert(false) --> error: assertion failed!
```

## Manipuladores e relançamento

`xpcall(f, handler)` chama `handler` no lugar do erro, antes de a pilha ser desfeita. Passe `debug.traceback` para obter a pilha. No Lua 5.1, `xpcall` não passa argumentos para `f`, então envolva a chamada. Para tratar um erro apenas em alguns casos, capture-o e gere-o de novo com nível `0`:

```lua
local ok, trace = xpcall(function() error("config.toml is missing", 0) end, debug.traceback)
trace:find("stack traceback:", 1, true) ~= nil --> true

local function parse(text)
  local ok, err = pcall(function()
    if text == "" then error("empty input", 0) end
    return text
  end)
  if not ok then error("parse failed: " .. err, 0) end
  return err
end
parse("") --> error: parse failed: empty input
```

## Falhas esperadas retornam um código

Uma função que falha por um motivo normal, como um arquivo que não existe, não gera um erro. Ela retorna `nil`, uma mensagem e um código estável. O luna chama isso de convenção de erro, e todo módulo [`@std`](../std/index.md) segue essa convenção. O código é para o seu programa, e a mensagem é para as pessoas:

```lua
local fs = require("@std.fs")

local text, err, code = fs.read("does-not-exist.txt")
text --> nil
code --> "not_found"
err:match("^[^:]+") --> "fs.read"
```

Para parar numa falha, envolva a chamada em `assert`; ele recebe a mensagem como segundo argumento:

```lua
local fs = require("@std.fs")
assert(fs.read("does-not-exist.txt")) --> error: fs.read: does-not-exist.txt
```

Um argumento errado, como um número onde deveria estar um caminho, é um erro no seu código, então a função gera um erro. [A biblioteca padrão](../concepts/std.md) explica a convenção por completo.

Próximo: [Módulos e require](modules.md).
