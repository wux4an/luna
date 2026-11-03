---
title: Read configuration files
order: 130
---

# Read configuration files

Programs read their settings from TOML, YAML, JSON, `.env` files and environment variables. Each format has a module with the same two functions, `decode` and `encode`. This guide reads each format, checks the values with a schema, and reports a broken file.

## Read TOML

[`@std.toml`] decodes a TOML document into a table. Keys become fields, and a section becomes a nested table:

```lua
local toml = require("@std.toml")

local config = assert(toml.decode([[
[server]
host = "127.0.0.1"
port = 8080
]]))

config.server.port --> 8080
```

To write a table as TOML, use [`toml.encode`]. Its keys come out sorted:

```lua
local toml = require("@std.toml")
toml.encode({ name = "luna", port = 8080 }) --> 'name = "luna"\nport = 8080\n'
```

## Read YAML

[`@std.yaml`] decodes YAML. A key without a value is `yaml.null`, not `nil`, so the key stays in the table:

```lua
local yaml = require("@std.yaml")

local config = assert(yaml.decode("name: luna\nport: 8080\ntags: [a, b]\n"))
config.port --> 8080
config.tags[2] --> "b"
```

## Read JSON

[`@std.json`] decodes JSON. Each `null` in the text becomes [`json.null`], so a `null` keeps its key:

```lua
local json = require("@std.json")

local value = assert(json.decode('{"name":"luna","debug":null}'))
value.name --> "luna"
value.debug == json.null --> true
```

## Read a .env file

[`@std.dotenv`] parses the `NAME=value` lines of a `.env` file. [`dotenv.parse`] returns a table, and [`dotenv.load`] sets the variables in the environment:

```lua
local dotenv = require("@std.dotenv")

local vars = dotenv.parse("PORT=8080\nNAME=\"my app\"\n")
vars.PORT --> "8080"
vars.NAME --> "my app"
```

Variables that the environment already has keep their values, unless `override` is set.

## Read environment variables

[`@std.env`] reads the environment. [`env.get`] returns the value, or a default when the variable is not set:

```lua
local env = require("@std.env")
env.set("APP_PORT", "9000")

env.get("APP_PORT") --> "9000"
env.get("APP_HOST", "127.0.0.1") --> "127.0.0.1"
```

## Check the values with a schema

[`@std.schema`] checks a table against a description. A field that the schema lists must have the right type, and an optional field may be missing. The result is a copy of the table with the defaults filled in:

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

A wrong value gives `nil` and a message that names the field:

```lua
local schema = require("@std.schema")

local Config = schema.table({ port = schema.integer() })
local config, problem = Config:validate({ port = "8080" })
config --> nil
problem:find("port", 1, true) ~= nil --> true
```

## What can go wrong

- A file that is not valid TOML, YAML or JSON gives `nil`, a message and a code. Check the first result before you use the value:

```lua
local toml = require("@std.toml")

local config, message, code = toml.decode("port =")
config --> nil
code --> "invalid"
```

- An environment variable that is not set gives `nil` from [`env.get`]. Pass a default when the program needs a value.
- A value of the wrong type fails the schema. Read the message to find the field.

## See also

- [Read, write and watch files](files.md): reading the files themselves.
- [Luna.toml](../reference/toml.md): the settings of a project, which luna reads with the same format.
