---
title: Leer archivos de configuración
order: 130
---

# Leer archivos de configuración

Los programas leen sus ajustes de archivos TOML, YAML, JSON, `.env` y variables de entorno. Cada formato tiene un módulo con las mismas dos funciones, `decode` y `encode`. Esta guía lee cada formato, comprueba los valores con un esquema e informa de un archivo roto.

## Leer TOML

[`@std.toml`] decodifica un documento TOML en una tabla. Las claves se convierten en campos, y una sección se convierte en una tabla anidada:

```lua
local toml = require("@std.toml")

local config = assert(toml.decode([[
[server]
host = "127.0.0.1"
port = 8080
]]))

config.server.port --> 8080
```

Para escribir una tabla como TOML, usa [`toml.encode`]. Sus claves salen ordenadas:

```lua
local toml = require("@std.toml")
toml.encode({ name = "luna", port = 8080 }) --> 'name = "luna"\nport = 8080\n'
```

## Leer YAML

[`@std.yaml`] decodifica YAML. Una clave sin valor es `yaml.null`, no `nil`, así que la clave se mantiene en la tabla:

```lua
local yaml = require("@std.yaml")

local config = assert(yaml.decode("name: luna\nport: 8080\ntags: [a, b]\n"))
config.port --> 8080
config.tags[2] --> "b"
```

## Leer JSON

[`@std.json`] decodifica JSON. Cada `null` del texto se convierte en [`json.null`], así que un `null` conserva su clave:

```lua
local json = require("@std.json")

local value = assert(json.decode('{"name":"luna","debug":null}'))
value.name --> "luna"
value.debug == json.null --> true
```

## Leer un archivo .env

[`@std.dotenv`] analiza las líneas `NOMBRE=valor` de un archivo `.env`. [`dotenv.parse`] devuelve una tabla, y [`dotenv.load`] define las variables en el entorno:

```lua
local dotenv = require("@std.dotenv")

local vars = dotenv.parse("PORT=8080\nNAME=\"my app\"\n")
vars.PORT --> "8080"
vars.NAME --> "my app"
```

Las variables que el entorno ya tiene conservan sus valores, salvo que se active `override`.

## Leer variables de entorno

[`@std.env`] lee el entorno. [`env.get`] devuelve el valor, o un valor por defecto cuando la variable no está definida:

```lua
local env = require("@std.env")
env.set("APP_PORT", "9000")

env.get("APP_PORT") --> "9000"
env.get("APP_HOST", "127.0.0.1") --> "127.0.0.1"
```

## Comprobar los valores con un esquema

[`@std.schema`] comprueba una tabla contra una descripción. Un campo que el esquema lista debe tener el tipo correcto, y un campo opcional puede faltar. El resultado es una copia de la tabla con los valores por defecto rellenados:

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

Un valor incorrecto devuelve `nil` y un mensaje que nombra el campo:

```lua
local schema = require("@std.schema")

local Config = schema.table({ port = schema.integer() })
local config, problem = Config:validate({ port = "8080" })
config --> nil
problem:find("port", 1, true) ~= nil --> true
```

## Qué puede salir mal

- Un archivo que no es TOML, YAML o JSON válido devuelve `nil`, un mensaje y un código. Comprueba el primer resultado antes de usar el valor:

```lua
local toml = require("@std.toml")

local config, message, code = toml.decode("port =")
config --> nil
code --> "invalid"
```

- Una variable de entorno que no está definida devuelve `nil` desde [`env.get`]. Pasa un valor por defecto cuando el programa necesita un valor.
- Un valor de tipo incorrecto falla el esquema. Lee el mensaje para encontrar el campo.

## Ver también

- [Leer, escribir y vigilar archivos](files.md): leer los archivos en sí.
- [Luna.toml](../reference/toml.md): los ajustes de un proyecto, que luna lee con el mismo formato.
