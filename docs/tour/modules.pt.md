---
title: Módulos e require
order: 60
---

# Módulos e require

Um módulo é um arquivo Lua que retorna um valor, geralmente uma tabela de funções. `require` carrega um módulo pelo nome, roda-o uma única vez e guarda o resultado. Este arquivo é um módulo:

```lua no-run
-- greet.lua
local greet = {}

--- Greets someone by name.
function greet.hello(name)
  return "Hello, " .. name .. "!"
end

return greet
```

Salve-o ao lado do seu script. O script o carrega com `require("greet")`, que significa o arquivo `greet.lua`. Um ponto no nome é uma pasta: `require("util.text")` carrega `util/text.lua`. O luna procura na pasta do script e na pasta `lib/` dele.

Em um projeto criado com [`luna init`](../start/project.md), `src/main.lua` carrega `src/greet.lua` da mesma forma, porque os dois arquivos estão em `src/`.

## Carregando apenas uma vez

O segundo `require` de um nome não roda o arquivo de novo. Ele retorna a tabela que a primeira chamada criou:

```lua
local json = require("@std.json")
local again = require("@std.json")
json == again --> true
```

## Módulos padrão

Os módulos que vêm com o luna se chamam `@std.<name>`. O nome `std.<name>` é um alias do mesmo módulo, então as duas formas retornam uma só tabela:

```lua
local json = require("@std.json")
local alias = require("std.json")
alias == json --> true
type(json.encode) --> "function"
```

Estas páginas escrevem os módulos padrão como [`@std.json`] ou [`@std.fs`]. Cada módulo tem a sua própria página na [biblioteca padrão](../std/index.md).

Próximo: [Metatabelas e objetos](objects.md).
