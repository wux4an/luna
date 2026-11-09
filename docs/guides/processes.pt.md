---
title: Executar outros programas
order: 190
---

# Executar outros programas

[`@std.process`] executa outros programas e lê o que eles imprimem, ou os inicia e conversa com eles enquanto rodam. Passe o programa e seus argumentos em uma lista. Os exemplos abaixo executam o próprio `luna`, que está sempre disponível, então podem rodar nos testes. Outros programas seguem o mesmo padrão.

## Executar um programa e ler a saída

[`process.run`] executa um programa até o fim e retorna o resultado. O resultado tem o status de saída em `code`, a saída em `stdout` e `stderr`, e a flag `ok`, que é `true` para o status `0`:

```lua
local process = require("@std.process")
local env = require("@std.env")

local result = assert(process.run({ env.executable(), "version" }))
result.ok --> true
result.stdout:match("^luna ") --> "luna "
```

Um programa que termina com outro status não é um erro para [`process.run`]. Verifique `ok` ou `code`:

```lua
local process = require("@std.process")
local env = require("@std.env")

local result = assert(process.run({ env.executable(), "no-such-command" }))
result.ok --> false
result.code --> 2
```

[`process.output`] é a forma curta para um programa que precisa dar certo. Ele retorna a saída, ou `nil` com uma mensagem e um código quando o programa falha.

## Definir o diretório e um limite de tempo

Passe `cwd` para executar o programa em outro diretório. Passe `timeout` em segundos, e o programa é interrompido quando o tempo acabar. O resultado então tem `timed_out` definido:

```lua no-run
local process = require("@std.process")

local result = assert(process.run({ "make", "-j4" }, { cwd = "build", timeout = 600 }))
if result.timed_out then
  print("the build took longer than 10 minutes")
end
```

## Conversar com um programa em execução

[`process.spawn`] inicia o programa e retorna de imediato. Com `stdin = "pipe"` e `stdout = "pipe"`, a entrada e a saída do programa são pipes que ele pode ler e escrever enquanto roda. Espere pelo programa com `child:wait`:

```lua no-run
local process = require("@std.process")

local child = assert(process.spawn({ "sort" }, { stdin = "pipe", stdout = "pipe" }))
child:write("pear\napple\n")
child:close_stdin()
for line in child:lines() do print(line) end
child:wait()
```

## O que pode dar errado

- `not_found`: o programa não está no `PATH`. Informe o caminho completo, ou confira a grafia.
- `permission`: o arquivo não é executável. Confira o modo dele com [`fs.stat`].
- Um programa que espera entrada nunca termina. Dê um valor a `stdin`, ou feche-o, ou informe um `timeout`.

```lua
local process = require("@std.process")

local result, message, code = process.run({ "no-such-program-xyz" })
result --> nil
code --> "not_found"
```

## Veja também

- [Executar coisas ao mesmo tempo](tasks.md): esperar por vários programas ao mesmo tempo.
- [Ler, escrever e vigiar arquivos](files.md): os arquivos que um programa lê e escreve.
