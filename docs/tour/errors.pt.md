---
title: Erros
order: 50
---

# Erros

`error` interrompe o programa com um valor. Na maioria das vezes, o valor é uma mensagem. `pcall` roda uma função e captura um erro, então o programa continua:

```lua
local ok, err = pcall(error, "disk full", 0)
ok --> false
err --> "disk full"
```

O segundo argumento de `error` indica para onde a mensagem aponta. `0` não acrescenta posição, como acima. `1`, o padrão, acrescenta o arquivo e a linha onde `error` foi chamado. `2` indica quem chamou. O valor pode ser qualquer valor Lua, não apenas uma string:

```lua
local ok, e = pcall(error, {code = 404})
ok --> false
e.code --> 404
```

`xpcall` recebe um manipulador. O manipulador roda quando o erro acontece, e o seu resultado vira o valor do erro. No Lua 5.1, `xpcall` não passa argumentos extras para a função, então envolva a chamada em uma função:

```lua
local ok, msg = xpcall(function() error("boom", 0) end, function(e) return "handled: " .. e end)
ok --> false
msg --> "handled: boom"
```

## Verificando um valor com assert

`assert(value, message)` retorna `value` quando ele é verdadeiro. Caso contrário, lança `message`. Use-o quando uma falha deve interromper o programa:

```lua
assert(tonumber("42")) --> 42
assert(tonumber("x"), "not a number") --> error: not a number
```

## Falhas esperadas retornam um código

Funções que podem falhar por um motivo normal não lançam erro. Elas retornam `nil`, uma mensagem e um código estável. O luna chama isso de convenção de erro, e todo módulo de [`@std`](../std/index.md) a segue. O código diz ao seu programa o que fazer, e a mensagem é para as pessoas:

```lua
local fs = require("@std.fs")

local text, err, code = fs.read("does-not-exist.txt")
text --> nil
code --> "not_found"
err:match("^[^:]+") --> "fs.read"
```

Quando você não quer tratar o caso, `assert` transforma a falha em erro:

```lua
local fs = require("@std.fs")
assert(fs.read("does-not-exist.txt")) --> error: fs.read: does-not-exist.txt
```

Um argumento errado, como um número onde deveria estar um caminho, é um bug no seu código. A função lança um erro por isso. [A biblioteca padrão](../concepts/std.md) explica a convenção por completo.

Próximo: [Módulos e require](modules.md).
