---
title: Llegeix fitxers de configuració
order: 130
---

# Llegeix fitxers de configuració

Els programes llegeixen la seva configuració de fitxers TOML, YAML, JSON, `.env` i variables d'entorn. Cada format té un mòdul amb les mateixes dues funcions, `decode` i `encode`. Aquesta guia llegeix cada format, comprova els valors amb un esquema, i informa d'un fitxer malmès.

## Llegeix TOML

[`@std.toml`] decodifica un document TOML en una taula. Les claus esdevenen camps, i una secció esdevé una taula imbricada:

```lua
local toml = require("@std.toml")

local config = assert(toml.decode([[
[server]
host = "127.0.0.1"
port = 8080
]]))

config.server.port --> 8080
```

Per escriure una taula com a TOML, fes servir [`toml.encode`]. Les seves claus surten ordenades:

```lua
local toml = require("@std.toml")
toml.encode({ name = "luna", port = 8080 }) --> 'name = "luna"\nport = 8080\n'
```

## Llegeix YAML

[`@std.yaml`] decodifica YAML. Una clau sense valor és `yaml.null`, no `nil`, així que la clau es manté a la taula:

```lua
local yaml = require("@std.yaml")

local config = assert(yaml.decode("name: luna\nport: 8080\ntags: [a, b]\n"))
config.port --> 8080
config.tags[2] --> "b"
```

## Llegeix JSON

[`@std.json`] decodifica JSON. Cada `null` del text esdevé [`json.null`], així que un `null` conserva la seva clau:

```lua
local json = require("@std.json")

local value = assert(json.decode('{"name":"luna","debug":null}'))
value.name --> "luna"
value.debug == json.null --> true
```

## Llegeix un fitxer .env

[`@std.dotenv`] analitza les línies `NOM=valor` d'un fitxer `.env`. [`dotenv.parse`] retorna una taula, i [`dotenv.load`] defineix les variables a l'entorn:

```lua
local dotenv = require("@std.dotenv")

local vars = dotenv.parse("PORT=8080\nNAME=\"my app\"\n")
vars.PORT --> "8080"
vars.NAME --> "my app"
```

Les variables que ja té l'entorn conserven els seus valors, tret que `override` estigui activat.

## Llegeix variables d'entorn

[`@std.env`] llegeix l'entorn. [`env.get`] retorna el valor, o un valor per defecte quan la variable no està definida:

```lua
local env = require("@std.env")
env.set("APP_PORT", "9000")

env.get("APP_PORT") --> "9000"
env.get("APP_HOST", "127.0.0.1") --> "127.0.0.1"
```

## Comprova els valors amb un esquema

[`@std.schema`] comprova una taula amb una descripció. Un camp que l'esquema enumera ha de tenir el tipus correcte, i un camp opcional pot faltar. El resultat és una còpia de la taula amb els valors per defecte omplerts:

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

Un valor incorrecte dona `nil` i un missatge que nomena el camp:

```lua
local schema = require("@std.schema")

local Config = schema.table({ port = schema.integer() })
local config, problem = Config:validate({ port = "8080" })
config --> nil
problem:find("port", 1, true) ~= nil --> true
```

## Què pot sortir malament

- Un fitxer que no és TOML, YAML o JSON vàlid dona `nil`, un missatge i un codi. Comprova el primer resultat abans d'usar el valor:

```lua
local toml = require("@std.toml")

local config, message, code = toml.decode("port =")
config --> nil
code --> "invalid"
```

- Una variable d'entorn que no està definida dona `nil` de [`env.get`]. Passa un valor per defecte quan el programa necessita un valor.
- Un valor de tipus incorrecte no passa l'esquema. Llegeix el missatge per trobar el camp.

## Vegeu també

- [Llegeix, escriu i vigila fitxers](files.md): llegir els fitxers mateixos.
- [Luna.toml](../reference/toml.md): la configuració d'un projecte, que luna llegeix amb el mateix format.
