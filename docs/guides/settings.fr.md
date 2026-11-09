---
title: Lire les fichiers de configuration
order: 130
---

# Lire les fichiers de configuration

Les programmes lisent leurs réglages dans des fichiers TOML, YAML, JSON, `.env` et dans les variables d'environnement. Chaque format a un module avec les mêmes deux fonctions, `decode` et `encode`. Ce guide lit chaque format, vérifie les valeurs avec un schéma, et signale un fichier défectueux.

## Lire du TOML

[`@std.toml`] décode un document TOML en table. Les clés deviennent des champs, et une section devient une table imbriquée :

```lua
local toml = require("@std.toml")

local config = assert(toml.decode([[
[server]
host = "127.0.0.1"
port = 8080
]]))

config.server.port --> 8080
```

Pour écrire une table en TOML, utilisez [`toml.encode`]. Ses clés sortent triées :

```lua
local toml = require("@std.toml")
toml.encode({ name = "luna", port = 8080 }) --> 'name = "luna"\nport = 8080\n'
```

## Lire du YAML

[`@std.yaml`] décode du YAML. Une clé sans valeur devient `yaml.null`, et non `nil`, donc la clé reste dans la table :

```lua
local yaml = require("@std.yaml")

local config = assert(yaml.decode("name: luna\nport: 8080\ntags: [a, b]\n"))
config.port --> 8080
config.tags[2] --> "b"
```

## Lire du JSON

[`@std.json`] décode du JSON. Chaque `null` du texte devient [`json.null`], donc un `null` conserve sa clé :

```lua
local json = require("@std.json")

local value = assert(json.decode('{"name":"luna","debug":null}'))
value.name --> "luna"
value.debug == json.null --> true
```

## Lire un fichier .env

[`@std.dotenv`] analyse les lignes `NOM=valeur` d'un fichier `.env`. [`dotenv.parse`] renvoie une table, et [`dotenv.load`] définit les variables dans l'environnement :

```lua
local dotenv = require("@std.dotenv")

local vars = dotenv.parse("PORT=8080\nNAME=\"my app\"\n")
vars.PORT --> "8080"
vars.NAME --> "my app"
```

Les variables que l'environnement possède déjà gardent leur valeur, sauf si `override` est défini.

## Lire les variables d'environnement

[`@std.env`] lit l'environnement. [`env.get`] renvoie la valeur, ou une valeur par défaut quand la variable n'est pas définie :

```lua
local env = require("@std.env")
env.set("APP_PORT", "9000")

env.get("APP_PORT") --> "9000"
env.get("APP_HOST", "127.0.0.1") --> "127.0.0.1"
```

## Vérifier les valeurs avec un schéma

[`@std.schema`] vérifie une table par rapport à une description. Un champ que le schéma liste doit avoir le bon type, et un champ optionnel peut manquer. Le résultat est une copie de la table, avec les valeurs par défaut ajoutées :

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

Une valeur fausse donne `nil` et un message qui nomme le champ :

```lua
local schema = require("@std.schema")

local Config = schema.table({ port = schema.integer() })
local config, problem = Config:validate({ port = "8080" })
config --> nil
problem:find("port", 1, true) ~= nil --> true
```

## Ce qui peut mal tourner

- Un fichier qui n'est pas du TOML, du YAML ou du JSON valide donne `nil`, un message et un code. Vérifiez le premier résultat avant d'utiliser la valeur :

```lua
local toml = require("@std.toml")

local config, message, code = toml.decode("port =")
config --> nil
code --> "invalid"
```

- Une variable d'environnement non définie donne `nil` depuis [`env.get`]. Passez une valeur par défaut quand le programme a besoin d'une valeur.
- Une valeur d'un mauvais type échoue au schéma. Lisez le message pour trouver le champ.

## Voir aussi

- [Lire, écrire et surveiller des fichiers](files.md) : lire les fichiers eux-mêmes.
- [Luna.toml](../reference/toml.md) : les réglages d'un projet, que luna lit avec le même format.
