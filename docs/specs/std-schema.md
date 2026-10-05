# Spec: `@std.schema`

Status: **draft**. Map: [`tasks/std-3-toolbox.md`](../../tasks/std-3-toolbox.md)
(id `std-schema`).

## Objective

Validate data — configuration files, JSON bodies, command-line flags —
against a declared shape, with errors that say where (`server.port:
must be an integer from 1 to 65535`), defaults filled in, and every
problem reported at once.

## API

```lua
local schema = require("@std.schema")

local Config = schema.table({
    name = schema.string({min = 1}),
    server = schema.table({
        host = schema.string({default = "localhost"}),
        port = schema.integer({min = 1, max = 65535}),
        tls = schema.optional(schema.boolean()),
    }),
    tags = schema.list(schema.string(), {max = 10}),
    mode = schema.one_of({"dev", "prod"}),
}, {strict = true})

local config, err = Config:validate(decoded)
--> nil, "server.port: must be an integer from 1 to 65535", "invalid", {all errors}
```

| Constructor | Accepts |
|---|---|
| `string(opts)` | `min`, `max` (length in characters), `pattern` (a Lua pattern), `match` (a function) |
| `number(opts)`, `integer(opts)` | `min`, `max`; `integer` also accepts int64 values |
| `boolean()`, `literal(v)`, `one_of(values)` | |
| `table(fields, opts)` | `strict` (unknown keys are errors), `rest` (schema for other keys) |
| `list(item, opts)`, `map(key, value)` | `min`, `max` items |
| `optional(s)`, `nullable(s, null)`, `any()` | |
| `union(s1, s2, …)` | The first that validates |
| `custom(fn, message)` | `fn(value) → true | false, message` |

Every constructor accepts `default` (filled when the key is missing) and
`message` (replaces the default error text).

`s:validate(value)` returns the value (a copy with defaults filled), or
`nil, message, "invalid", errors` where `errors` lists every
`{path, message}`. `s:check(value)` raises instead (for code that wants
an assertion).

## Behavior

- Paths are `a.b[2].c` (quoted when a key is not an identifier:
  `["a b"]`).
- Validation never changes its input; defaults go into the copy.
- Messages are English and stable (they are part of the output of tools
  such as `luna build` reading `Luna.toml`).

## Technical design

Pure Lua. Schemas are plain tables with a metatable (no classes needed).
`luna.project.config` (the `Luna.toml` reader) is rewritten on it,
keeping its current messages, which its tests check.

## Testing strategy

`tests/std/schema_test.lua`: every constructor and option, nested paths
in errors, all errors collected, defaults, strict tables, unions;
`tests/project/unit/config_test.lua` stays unchanged and passes. Runs as
a binary.

## Success criteria

1. `Luna.toml`'s validation moves onto `schema` with its tests unchanged.

## Decisions

1. Errors are collected (all of them), the message is the first: a
   config file with three mistakes reports three.
