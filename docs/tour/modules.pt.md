---
title: Módulos e require
order: 80
---

# Módulos e require

Ao final desta página você sabe dividir um programa em arquivos, saber onde o luna os procura e executar código no seu próprio ambiente.

## Um módulo é um arquivo que retorna um valor

Um módulo é um arquivo Lua que retorna um valor, geralmente uma tabela de funções. As locais ficam privadas; só a tabela retornada é pública. Não crie globais num módulo:

```lua no-run
-- greet.lua
local greet = {}

function greet.hello(name)
  return "Hello, " .. name .. "!"
end

return greet
```

Salve-o ao lado do seu script e carregue-o com `require("greet")`. Um ponto no nome separa diretórios: `require("util.text")` carrega `util/text.lua`.

## Onde o luna procura

Em `luna run`, o luna procura no diretório do script e no seu diretório `lib/`, e em nenhum outro lugar do disco. A busca começa no script, não no seu diretório de trabalho. Em um projeto criado com [`luna init`](../start/project.md), `src/main.lua` carrega `src/greet.lua` do mesmo jeito, e `luna test` acrescenta o mesmo diretório. [Projetos e raízes](../concepts/roots.md) tem os detalhes. Um módulo ausente gera um erro que lista os lugares testados:

```lua
require("not_a_module") --> error: module 'not_a_module' not found
```

## Carregar uma só vez

O primeiro `require` executa o arquivo e guarda o resultado em `package.loaded`. Chamadas seguintes retornam o valor guardado. `package.preload` guarda funções carregadoras que rodam antes de qualquer busca em arquivos. Um módulo que não retorna nada é guardado como `true`:

```lua
local loads = 0
package.preload["settings"] = function()
  loads = loads + 1
  return {port = 8080}
end

require("settings") == require("settings") --> true
loads --> 1
```

Dois módulos que dependem um do outro em ciclo recebem uma tabela incompleta: mova o código compartilhado para um terceiro módulo.

## Módulos padrão

Os módulos que vêm com o luna são `@std.<name>`, e `std.<name>` é um alias do mesmo módulo. Num binário gerado por `luna build`, eles ficam dentro do próprio binário. Cada módulo tem uma página na [biblioteca padrão](../std/index.md):

```lua
local json = require("@std.json")
require("std.json") == json --> true
```

## Código a partir de strings e ambientes

`loadstring(text, name)` compila um texto e retorna uma função, ou `nil` e uma mensagem. `loadfile` faz o mesmo com um arquivo, e `dofile` também o executa. No Lua 5.1 toda função tem um ambiente: a tabela onde ficam os seus nomes globais (por padrão, `_G`). `setfenv(f, env)` o altera e `getfenv(f)` o lê, e é assim que você executa código num sandbox:

```lua
local chunk = assert(loadstring("answer = 42; return answer"))
local env = {}
setfenv(chunk, env)
chunk() --> 42
env.answer --> 42
answer --> nil
```

Um ambiente vazio oculta todas as funções, até `print`: copie para ele os nomes que você permite. A função `module(name, ...)` do Lua 5.1 cria globais, e as versões posteriores a removeram. Retorne uma tabela.

Próximo: [Metatabelas e objetos](objects.md).
