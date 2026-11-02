# Spec: `@std.schema`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-3-toolbox.md`](../../tasks/archive/std-maps/std-3-toolbox.md)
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
`luna.cmd.lib.config` (the `Luna.toml` reader) is rewritten on it,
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
2. A default is validated like a given value, so a default table gets
   its fields' defaults (`[build]` missing in `Luna.toml`).
3. Order: unknown keys first (sorted), then the fields in `order` (or
   sorted); the message is the first error. Each error is
   `{path, message, text}`.
4. Messages are overridable per rule with `messages` (`required`, `type`,
   `unknown`, `min`, `max`, `pattern`, `match`): `Luna.toml` keeps its
   exact texts ("required table", "unknown table", "must be speed, size
   or debug"). `custom` checks may return a new value to keep (the
   targets list as a plain list).
5. A `table` rejects lists (keys 1..n); `plain = true` also rejects
   tables with a metatable (decoded arrays).
6. `integer` accepts int64 values and compares them with their own
   methods.
