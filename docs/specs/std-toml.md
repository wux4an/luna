# Spec: `@std.toml`

Status: **draft**. Map: [`project.md`](project.md) (id `std-toml`).

## Objective

Decode TOML from Lua, in `luna run` and in binaries, with a strict,
standard-compliant parser. luna itself uses it to read `Luna.toml`.

## Scope

**In:** `toml.decode(text)`. **Out:** encoding (later, with a spec of its
own), comments or order preservation.

## API

```lua
local toml = require("@std.toml")
local config, err = toml.decode('[package]\nname = "hello"\n')
-- config.package.name == "hello"
```

| Function | Behavior |
|---|---|
| `toml.decode(text)` | A table, or `nil, "toml.decode: line L: <message>"` |

Types:

| TOML | Lua |
|---|---|
| table, inline table | table |
| array | table with keys `1..n`, marked with `toml.array` metatable so empty arrays can be told apart |
| string | string |
| integer | number; beyond ±2^53 it is an error (it would lose precision) |
| float | number (`inf`, `nan` included) |
| boolean | boolean |
| offset date-time, local date-time, local date, local time | the text as written in the document (RFC 3339), a string |

## Technical design

- tomlc17 (MIT, TOML 1.1, passes `toml-test`), fetched unchanged into
  `src/std/toml/deps/tomlc17/` (`scripts/deps.lock`), pinned to a release tag.
- `native.c` converts the tree to Lua tables (recursion bounded by the
  parser's own depth limit); `toml.lua` is the `---@meta` stub.

## Testing strategy

`tests/std/toml_test.lua`: every type, nested and inline tables, arrays of
tables, dotted keys, empty arrays, dates as strings, big integers → error,
syntax errors with the line, duplicate keys → error.

## Success criteria

1. Valid TOML 1.1 decodes; invalid TOML fails with the line.
2. Works the same in `luna run` and in binaries.
