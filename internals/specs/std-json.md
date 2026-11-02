# Spec: `@std.json`

Status: **implemented**. Map: [`std.md`](std.md) (id `std-json`).
Plan and tasks: `tasks/archive/std/`.

## Objective

Encode and decode JSON from Lua, in `luna run` and in binaries, with a
lossless round trip (`null` and `[]` included). It is the first
native `@std` module and proves the "C module in a binary, only if
used" path.

## Scope

**In:** `json.encode`, `json.decode`, `json.null`, `json.array`.

**Out:** streaming, JSON5/comments, configurable key order,
64-bit integers (Lua 5.1 only has `double`).

## API

```lua
local json = require("@std.json")

local text = json.encode({name = "luna", tags = json.array({})})
-- {"name":"luna","tags":[]}
local value, err = json.decode('{"a":[1,null]}')
-- value.a[2] == json.null
```

| Function | Behavior |
|---|---|
| `json.encode(value, opts?)` | Returns the text. `opts.pretty = true` indents (cJSON's format). Raises an error on: cycles, NaN/±inf, keys that are neither strings nor numbers, functions, userdata, threads |
| `json.decode(text)` | Returns the value, or `nil, "json.decode: line L, column C: <reason>"` if the text is not valid JSON |
| `json.null` | Sentinel: `decode` returns it for each `null`; `encode` writes it as `null` |
| `json.array(t?)` | Marks `t` (or a new table) as an array and returns it |

### `encode` rules

- A table is an **array** if it is marked with `json.array` or if its keys
  are exactly `1..n` (n ≥ 1). Otherwise it is an **object**.
- An empty unmarked table is `{}`.
- In an object, numeric keys are written as strings (`[2]` →
  `"2"`); they are not dropped.
- `nil` cannot exist inside an array in Lua; `json.null` is used instead.
- Numbers: cJSON's (`%1.15g`, and `%1.17g` if needed to not lose
  precision); integers come out without decimals.

### `decode` rules

- Objects → tables; arrays → tables marked as arrays (so `[]` comes back
  as `[]`); `null` → `json.null`; numbers → `number`.
- Duplicate keys: the last one wins.
- Maximum depth: cJSON's (`CJSON_NESTING_LIMIT`, 1000); deeper is an
  error with a position.

## Technical design

- `src/std/json/native.c` + cJSON **1.7.19** (MIT) fetched unchanged
  into `src/std/json/deps/cjson/` (`scripts/deps.lock`).
- `encode` builds the cJSON tree from the table (with a set of visited
  tables to detect cycles) and prints it; `decode` uses
  `cJSON_ParseWithOpts` and computes line and column from the error
  pointer.
- `src/std/json/json.lua`: a `---@meta` stub with annotations and one example
  per function.

## Testing strategy

`tests/std/json_test.lua`, with `@std.test` and run by `luna test`: round
trip, `null`, `[]` and `{}`, nested values, numeric keys, escapes and UTF-8,
numbers (integers, decimals, exponents), `pretty`, `encode` errors
(cycle, NaN, function, boolean key) and `decode` errors with line and column. In
`tests/build/build.sh`: a binary that uses `@std.json` gives the same output
as `luna run`.

## Success criteria

1. Lossless round trip of `null`, `[]` and `{}`.
2. `decode` errors with line and column; clear `encode` errors.
3. It works the same in `luna run` and in binaries of the three targets.

## Decisions

1. `decode` returns `nil, err` (external data, an expected failure); `encode`
   raises an error (the failure is the program's).
2. `null` is `json.null`, not `nil`; arrays carry a mark to keep
   `[]`.

### Taken during implementation

3. **Strings with a NUL byte**: cJSON works with C strings. `encode`
   rejects them with an error instead of truncating them; in `decode`, a `\u0000`
   cuts the string short (a cJSON limitation).
4. `encode` applies the same nesting limit as `decode` (1000) and that
   error carries no path (it would have 1000 components).
5. `json.null` is a userdata with `__tostring` = `"json.null"`.
   `json.array` fails if the table already has another metatable: it does not overwrite it.
6. The cJSON tree lives in a userdata with `__gc`: a Lua error in the
   middle of the conversion does not leak memory.
7. `pretty` uses cJSON's format (tabs).
8. **Control characters are rejected before cJSON parses**: cJSON skips
   every byte up to 32 as whitespace, so `"[\1]"` used to decode. JSON only
   allows space, `\t`, `\n` and `\r`, and never an unescaped control
   character, so any other byte below 0x20 is an error at its position.
9. Errors carry the code `"invalid"` (internals/specs/std-conventions.md). A
   byte that is not printable is shown in hex (`unexpected byte 0x80`;
   Lua 5.1's `lua_pushfstring` has no `%x`, which used to print `0x%x`).
