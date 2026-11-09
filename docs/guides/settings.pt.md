---
title: Ler arquivos de configuração
order: 130
---

# Ler arquivos de configuração

Os programas leem suas configurações de arquivos TOML, YAML, JSON, `.env` e de variáveis de ambiente. Cada formato tem um módulo com as mesmas duas funções, `decode` e `encode`. Este guia lê cada formato, confere os valores com um schema e informa quando um arquivo está quebrado.

## Ler TOML

[`@std.toml`] decodifica um documento TOML em uma tabela. As chaves viram campos, e uma seção vira uma tabela aninhada:

```lua
local toml = require("@std.toml")

local config = assert(toml.decode([[
[server]
host = "127.0.0.1"
port = 8080
]]))

config.server.port --> 8080
```

Para escrever uma tabela como TOML, use [`toml.encode`]. Suas chaves saem ordenadas:

```lua
local toml = require("@std.toml")
toml.encode({ name = "luna", port = 8080 }) --> 'name = "luna"\nport = 8080\n'
```

## Ler YAML

[`@std.yaml`] decodifica YAML. Uma chave sem valor é `yaml.null`, não `nil`, então a chave permanece na tabela:

```lua
local yaml = require("@std.yaml")

local config = assert(yaml.decode("name: luna\nport: 8080\ntags: [a, b]\n"))
config.port --> 8080
config.tags[2] --> "b"
```

## Ler JSON

[`@std.json`] decodifica JSON. Cada `null` do texto vira [`json.null`], então um `null` mantém a sua chave:

```lua
local json = require("@std.json")

local value = assert(json.decode('{"name":"luna","debug":null}'))
value.name --> "luna"
value.debug == json.null --> true
```

## Ler um arquivo .env

[`@std.dotenv`] analisa as linhas `NOME=valor` de um arquivo `.env`. [`dotenv.parse`] retorna uma tabela, e [`dotenv.load`] define as variáveis no ambiente:

```lua
local dotenv = require("@std.dotenv")

local vars = dotenv.parse("PORT=8080\nNAME=\"my app\"\n")
vars.PORT --> "8080"
vars.NAME --> "my app"
```

As variáveis que o ambiente já tem mantêm os seus valores, a menos que `override` esteja definido.

## Ler variáveis de ambiente

[`@std.env`] lê o ambiente. [`env.get`] retorna o valor, ou um padrão quando a variável não está definida:

```lua
local env = require("@std.env")
env.set("APP_PORT", "9000")

env.get("APP_PORT") --> "9000"
env.get("APP_HOST", "127.0.0.1") --> "127.0.0.1"
```

## Conferir os valores com um schema

[`@std.schema`] confere uma tabela contra uma descrição. Um campo que o schema lista precisa ter o tipo certo, e um campo opcional pode faltar. O resultado é uma cópia da tabela com os padrões preenchidos:

```lua
local schema = require("@std.schema")
local toml = require("@std.toml")

local Config = schema.table({
  host = schema.string({ default = "127.0.0.1" }),
  port = schema.integer(),
})

local config, problem = Config:validate(toml.decode('port = 8080\n'))
config.host --> "127.0.0.1"
config.port --> 8080
```

Um valor errado resulta em `nil` e em uma mensagem que nomeia o campo:

```lua
local schema = require("@std.schema")

local Config = schema.table({ port = schema.integer() })
local config, problem = Config:validate({ port = "8080" })
config --> nil
problem:find("port", 1, true) ~= nil --> true
```

## O que pode dar errado

- Um arquivo que não é TOML, YAML ou JSON válido resulta em `nil`, uma mensagem e um código. Verifique o primeiro resultado antes de usar o valor:

```lua
local toml = require("@std.toml")

local config, message, code = toml.decode("port =")
config --> nil
code --> "invalid"
```

- Uma variável de ambiente que não está definida resulta em `nil` de [`env.get`]. Passe um padrão quando o programa precisar de um valor.
- Um valor de tipo errado reprova no schema. Leia a mensagem para encontrar o campo.

## Veja também

- [Ler, escrever e vigiar arquivos](files.md): ler os próprios arquivos.
- [Luna.toml](../reference/toml.md): as configurações de um projeto, que o luna lê com o mesmo formato.
