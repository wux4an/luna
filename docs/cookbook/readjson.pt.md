---
title: Ler um arquivo JSON para uma tabela
order: 10
---

# Ler um arquivo JSON para uma tabela

```lua
local fs = require("@std.fs")
local json = require("@std.json")

-- A file to read: in a real program, this file already exists.
assert(fs.write("config.json", '{"port": 8080, "debug": false, "hosts": ["a", "b"]}\n'))

local text, err = fs.read("config.json")
if not text then error(err) end

local config, problem = json.decode(text)
if not config then error(problem) end

print(config.port, config.debug, #config.hosts)
```

```text
8080	false	2
```

`json.decode` retorna `nil` e uma mensagem para um texto que não é JSON, então a receita verifica o resultado antes de ler um campo. Um `null` no arquivo vira [`json.null`], e não `nil`, então a sua chave continua na tabela.
