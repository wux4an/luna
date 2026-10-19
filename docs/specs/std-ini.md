# Spec: `@std.ini`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-2-text.md`](../../tasks/archive/std-maps/std-2-text.md)
(id `std-ini`).

## Objective

Read and write INI files (`.gitconfig`-like, `php.ini`, desktop entries,
`setup.cfg`): as a plain table for reading, and as a document that keeps
comments and order when a program edits a file a person also edits.

## API

```lua
local ini = require("@std.ini")

local config = assert(ini.decode(text))
print(config.server.port)                 --> "8080" (values are strings)

local doc = assert(ini.parse(text))       -- round-trip document
doc:set("server", "port", "9090")
doc:remove("old", "key")
assert(fs.write("app.ini", doc:tostring()))   -- comments and order kept
```

| Function | Result |
|---|---|
| `ini.decode(text, opts?)` | `{[section] = {[key] = value}}`; keys before any section under `opts.root` (default `""`); `nil, message, "invalid"` with the line |
| `ini.encode(t, opts?)` | Text; root keys first, then sections and keys sorted |
| `ini.parse(text, opts?)` | A document: `get(section, key)`, `set(section, key, value)`, `remove(section, key?)`, `sections()`, `keys(section)`, `tostring()` |

Options: `opts.comments` (comment prefixes, default `{";", "#"}`),
`opts.separators` (`{"=", ":"}`), `opts.duplicates` (`"last"` (default),
`"first"`, `"error"`, `"list"`: a list of values).

## Behavior

- Sections `[name]` (dots and spaces kept as written), `key = value`
  with spaces around separators trimmed, quotes around a whole value
  removed (`"…"`, `'…'`), blank lines and full-line comments; inline
  comments only after whitespace (`key = a ; comment`).
- Values are strings: the format has no types (`ini` never guesses
  numbers or booleans).
- `parse` + `set` + `tostring` changes only the lines it touched;
  new keys go after the last key of their section, new sections at the
  end.

## Technical design

Lua module; the document keeps the file's lines and an index of
sections and keys to them.

## Testing strategy

`tests/std/ini_test.lua`: decoding of each syntax variant, duplicates in
every mode, encode determinism; round trips that edit a commented file
and compare the whole expected text; malformed lines with line numbers.
Runs as a binary on the three targets.

## Success criteria

1. Editing one value with `parse`/`set`/`tostring` changes exactly that
   line of the file.

## Decisions

1. Strings only: INI has no types, and guessing (`"no"` → false) breaks
   real files.
2. A key line keeps its prefix (key, separator, spacing) and its inline
   comment: `set` replaces only the value. New keys go after the last key
   of their section (root keys before the first section), with
   `key = value`; new sections at the end after a blank line; removing a
   section leaves no doubled blank lines. CRLF files stay CRLF.
3. A line without a separator is `invalid` (no bare flag keys); a
   repeated `[section]` adds to the earlier one.
4. Values are quoted when written only if they need it (outer spaces, a
   leading quote, a comment prefix); quotes are not escaped, so a value
   that needs quoting and has both quote characters raises.
