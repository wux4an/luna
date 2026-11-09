---
title: Leggere i file di configurazione
order: 130
---

# Leggere i file di configurazione

I programmi leggono le loro impostazioni da file TOML, YAML, JSON, file `.env` e variabili d'ambiente. Ogni formato ha un modulo con le stesse due funzioni, `decode` ed `encode`. Questa guida legge ciascun formato, controlla i valori con uno schema e segnala un file non valido.

## Leggere TOML

[`@std.toml`] decodifica un documento TOML in una tabella. Le chiavi diventano campi, e una sezione diventa una tabella annidata:

```lua
local toml = require("@std.toml")

local config = assert(toml.decode([[
[server]
host = "127.0.0.1"
port = 8080
]]))

config.server.port --> 8080
```

Per scrivere una tabella come TOML, usa [`toml.encode`]. Le sue chiavi escono ordinate:

```lua
local toml = require("@std.toml")
toml.encode({ name = "luna", port = 8080 }) --> 'name = "luna"\nport = 8080\n'
```

## Leggere YAML

[`@std.yaml`] decodifica YAML. Una chiave senza valore è `yaml.null`, non `nil`, quindi la chiave resta nella tabella:

```lua
local yaml = require("@std.yaml")

local config = assert(yaml.decode("name: luna\nport: 8080\ntags: [a, b]\n"))
config.port --> 8080
config.tags[2] --> "b"
```

## Leggere JSON

[`@std.json`] decodifica JSON. Ogni `null` nel testo diventa [`json.null`], così un `null` mantiene la sua chiave:

```lua
local json = require("@std.json")

local value = assert(json.decode('{"name":"luna","debug":null}'))
value.name --> "luna"
value.debug == json.null --> true
```

## Leggere un file .env

[`@std.dotenv`] analizza le righe `NAME=value` di un file `.env`. [`dotenv.parse`] restituisce una tabella, e [`dotenv.load`] imposta le variabili nell'ambiente:

```lua
local dotenv = require("@std.dotenv")

local vars = dotenv.parse("PORT=8080\nNAME=\"my app\"\n")
vars.PORT --> "8080"
vars.NAME --> "my app"
```

Le variabili che l'ambiente ha già mantengono i loro valori, a meno che non sia impostato `override`.

## Leggere le variabili d'ambiente

[`@std.env`] legge l'ambiente. [`env.get`] restituisce il valore, oppure un valore predefinito quando la variabile non è impostata:

```lua
local env = require("@std.env")
env.set("APP_PORT", "9000")

env.get("APP_PORT") --> "9000"
env.get("APP_HOST", "127.0.0.1") --> "127.0.0.1"
```

## Controllare i valori con uno schema

[`@std.schema`] controlla una tabella rispetto a una descrizione. Un campo che lo schema elenca deve avere il tipo giusto, e un campo opzionale può mancare. Il risultato è una copia della tabella con i valori predefiniti riempiti:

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

Un valore sbagliato dà `nil` e un messaggio che nomina il campo:

```lua
local schema = require("@std.schema")

local Config = schema.table({ port = schema.integer() })
local config, problem = Config:validate({ port = "8080" })
config --> nil
problem:find("port", 1, true) ~= nil --> true
```

## Cosa può andare storto

- Un file che non è TOML, YAML o JSON valido dà `nil`, un messaggio e un codice. Controlla il primo risultato prima di usare il valore:

```lua
local toml = require("@std.toml")

local config, message, code = toml.decode("port =")
config --> nil
code --> "invalid"
```

- Una variabile d'ambiente non impostata dà `nil` da [`env.get`]. Passa un valore predefinito quando il programma ha bisogno di un valore.
- Un valore del tipo sbagliato fa fallire lo schema. Leggi il messaggio per trovare il campo.

## Vedi anche

- [Leggere, scrivere e osservare file](files.md): leggere i file stessi.
- [Luna.toml](../reference/toml.md): le impostazioni di un progetto, che luna legge con lo stesso formato.
