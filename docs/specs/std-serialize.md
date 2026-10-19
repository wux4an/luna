# Spec: `@std.serialize`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-3-toolbox.md`](../../tasks/archive/std-maps/std-3-toolbox.md)
(id `std-serialize`).

## Objective

Save Lua values as Lua source and read them back **without running
code**: caches, snapshots of tests, state files and configuration that
keep Lua's types (integer keys, nested tables, int64) where JSON would
not.

## API

```lua
local serialize = require("@std.serialize")

local text = serialize.dump({name = "luna", [1] = true, nested = {1, 2}})
--> 'return {true, name = "luna", nested = {1, 2}}'
local value = assert(serialize.load(text))
print(serialize.dump(value, {pretty = true}))
```

| Function | Result |
|---|---|
| `serialize.dump(value, opts?)` | Lua source (`return …`); `opts.pretty` (indented, one entry per line); deterministic key order |
| `serialize.load(text)` | The value, or `nil, message, "invalid"` (with line and column) |

## Behavior

- Values: nil, booleans, numbers (`1/0`, `-1/0`, `0/0` for inf and NaN;
  shortest exact form otherwise), strings (escaped, any bytes), tables,
  int64 (`int64("…")`/`int64.unsigned("…")` forms).
- Shared tables are written once per occurrence (no references); cycles,
  functions, threads and other userdata raise.
- `load` parses only that literal language (tables, strings, numbers,
  `true`/`false`/`nil`, the forms above): it never calls `load`/
  `loadstring`, so a file cannot run code, and nesting is limited (1000).

## Technical design

Pure Lua: a writer shared with `fmt.inspect`'s key order, and a small
recursive-descent reader with an explicit depth limit.

## Testing strategy

`tests/std/serialize_test.lua`: round trips of every type, random
nested values, tricky strings (all bytes), number edge cases; `load`
rejecting function calls, operators, globals and deep nesting with
positions. Runs as a binary.

## Success criteria

1. `load(dump(x))` equals `x` for any value of the supported types.
2. No input makes `load` execute code.

## Decisions

1. The format is a subset of Lua (readable, diffable, loadable by Lua
   itself when trusted), parsed by luna's own reader for safety.
2. Strings keep printable ASCII and valid UTF-8; other bytes are `\ddd`
   (three digits, so a following digit cannot join the escape).
3. `load` accepts what a person may write by hand: comments, both quote
   kinds, long strings, `;` separators, trailing commas, hexadecimal and
   exponents, an optional `return`. Division is allowed only as `1/0`
   and `0/0`. `load("return nil")` returns `nil` with no message: check
   the second value.
