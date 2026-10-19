# Spec: `@std.dotenv`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-2-text.md`](../../tasks/archive/std-maps/std-2-text.md)
(id `std-dotenv`).

## Objective

Read `.env` files the way the common tools do (docker compose, the
`dotenv` packages): variables for local development and deployment, with
quotes, escapes and `${VAR}` expansion, and errors that name the line.

## API

```lua
local dotenv = require("@std.dotenv")

local vars = assert(dotenv.parse('PORT=8080\nURL="http://localhost:${PORT}"\n'))
print(vars.URL)                         --> http://localhost:8080
assert(dotenv.load())                   -- ./.env into the environment
assert(dotenv.load(".env.local", {override = true}))
```

| Function | Result |
|---|---|
| `dotenv.parse(text, opts?)` | `{[name] = value}`, or `nil, message, "invalid"` with the line |
| `dotenv.load(path?, opts?)` | Parses `path` (default `".env"`) and sets each variable with `env.set`; variables already set win unless `opts.override`; returns the table; a missing file is `nil, message, "not_found"` |

## Behavior

- Lines: `NAME=value`, optional `export ` prefix, blank lines, `#`
  comments. Names: letters, digits and `_`, not starting with a digit.
- Unquoted values: trimmed; ` #` starts a comment; no escapes.
- Single quotes: literal, no expansion, may not contain `'`.
- Double quotes: escapes `\n`, `\r`, `\t`, `\"`, `\\`, `\$`; may span
  lines; expansion of `${NAME}`, `$NAME`, `${NAME:-default}` and
  `${NAME-default}` from earlier variables of the file, then the process
  environment (`opts.env` replaces it, e.g. `{}` to expand only from the
  file).
- Unquoted values expand too; single-quoted never.
- A duplicated name: the last wins.

## Technical design

Lua module over `@std.env` (`env.get`, `env.set`) and `@std.fs`.

## Testing strategy

`tests/std/dotenv_test.lua`: every quoting form, escapes, multiline
values, comments, `export`, every expansion form (from the file, from the
environment, defaults, undefined → empty), override rules with a
temporary file, malformed lines with numbers. Runs as a binary on the
three targets.

## Success criteria

1. The same results as docker compose's `.env` interpolation for the
   test's cases (its documented rules).

## Decisions

1. Spaces around `=` are allowed (`KEY = value`); a line without `=` or
   with an invalid name is `invalid`.
2. In double quotes, a backslash before another character keeps both
   (`"\x"` stays `\x`); `\$` is a literal `$` that expansion never sees.
3. `$` not followed by a name or `{` is a literal `$`; a malformed
   `${…}` (unclosed, or an operator other than `:-` and `-`) is
   `invalid`. Defaults are plain text (no nested expansion).
4. `load` returns the file's variables, including those it did not set
   because they were already in the environment.
