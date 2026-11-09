---
title: Citește fișierele de configurare
order: 130
---

# Citește fișierele de configurare

Programele își citesc setările din fișiere TOML, YAML, JSON, `.env` și din variabilele de mediu. Fiecare format are un modul cu aceleași două funcții, `decode` și `encode`. Acest ghid citește fiecare format, verifică valorile cu o schemă și raportează un fișier defect.

## Citește TOML

[`@std.toml`] decodează un document TOML într-un tabel. Cheile devin câmpuri, iar o secțiune devine un tabel imbricat:

```lua
local toml = require("@std.toml")

local config = assert(toml.decode([[
[server]
host = "127.0.0.1"
port = 8080
]]))

config.server.port --> 8080
```

Ca să scrii un tabel ca TOML, folosește [`toml.encode`]. Cheile ies sortate:

```lua
local toml = require("@std.toml")
toml.encode({ name = "luna", port = 8080 }) --> 'name = "luna"\nport = 8080\n'
```

## Citește YAML

[`@std.yaml`] decodează YAML. O cheie fără valoare este `yaml.null`, nu `nil`, deci cheia rămâne în tabel:

```lua
local yaml = require("@std.yaml")

local config = assert(yaml.decode("name: luna\nport: 8080\ntags: [a, b]\n"))
config.port --> 8080
config.tags[2] --> "b"
```

## Citește JSON

[`@std.json`] decodează JSON. Fiecare `null` din text devine [`json.null`], deci un `null` își păstrează cheia:

```lua
local json = require("@std.json")

local value = assert(json.decode('{"name":"luna","debug":null}'))
value.name --> "luna"
value.debug == json.null --> true
```

## Citește un fișier .env

[`@std.dotenv`] analizează liniile `NAME=value` dintr-un fișier `.env`. [`dotenv.parse`] returnează un tabel, iar [`dotenv.load`] setează variabilele în mediu:

```lua
local dotenv = require("@std.dotenv")

local vars = dotenv.parse("PORT=8080\nNAME=\"my app\"\n")
vars.PORT --> "8080"
vars.NAME --> "my app"
```

Variabilele pe care mediul le are deja păstrează valorile lor, cu excepția cazului în care `override` este setat.

## Citește variabilele de mediu

[`@std.env`] citește mediul. [`env.get`] returnează valoarea sau o valoare implicită când variabila nu este setată:

```lua
local env = require("@std.env")
env.set("APP_PORT", "9000")

env.get("APP_PORT") --> "9000"
env.get("APP_HOST", "127.0.0.1") --> "127.0.0.1"
```

## Verifică valorile cu o schemă

[`@std.schema`] verifică un tabel față de o descriere. Un câmp pe care schema îl listează trebuie să aibă tipul potrivit, iar un câmp opțional poate lipsi. Rezultatul este o copie a tabelului cu valorile implicite completate:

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

O valoare greșită dă `nil` și un mesaj care numește câmpul:

```lua
local schema = require("@std.schema")

local Config = schema.table({ port = schema.integer() })
local config, problem = Config:validate({ port = "8080" })
config --> nil
problem:find("port", 1, true) ~= nil --> true
```

## Ce poate merge greșit

- Un fișier care nu este TOML, YAML sau JSON valid dă `nil`, un mesaj și un cod. Verifică primul rezultat înainte să folosești valoarea:

```lua
local toml = require("@std.toml")

local config, message, code = toml.decode("port =")
config --> nil
code --> "invalid"
```

- O variabilă de mediu care nu este setată dă `nil` din [`env.get`]. Dă o valoare implicită când programul are nevoie de o valoare.
- O valoare de tip greșit nu trece schema. Citește mesajul ca să găsești câmpul.

## Vezi și

- [Citește, scrie și urmărește fișiere](files.md): citirea fișierelor în sine.
- [Luna.toml](../reference/toml.md): setările unui proiect, pe care luna le citește cu același format.
