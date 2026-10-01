# Spec: `@std.path`

Status: **implemented**. Plan and tasks: `tasks/archive/std-system/`. Map: [`std-system.md`](std-system.md) (id `std-path`).

## Objective

Paths as strings, without touching the disk: build them, take them apart
and clean them, with results a person can predict. Pure Lua; the same in
`luna run` and in a binary.

## API

```lua
local path = require("@std.path")

path.join("src", "lib", "../util.lua")  --> "src/util.lua"
path.normalize("./a//b/../c/")          --> "a/c"
path.dirname("/srv/app/main.lua")       --> "/srv/app"
path.basename("/srv/app/main.lua")      --> "main.lua"
path.ext("archive.tar.gz")              --> ".gz"
path.stem("archive.tar.gz")             --> "archive.tar"
path.relative("/srv/app", "/srv/lib/x") --> "../lib/x"
```

| Function | Result |
|---|---|
| `path.join(...)` | The parts joined with `/` and normalized; empty parts are ignored; `join()` is `"."`. An absolute part does **not** reset the result (`join("a", "/b")` → `"a/b"`, as Go). |
| `path.normalize(p)` | Lexically clean: collapse `//`, drop `.` components, resolve `x/..` where `x` is not `..`, drop `..` right after the root (`/../a` → `/a`), no trailing `/` (except the root). An empty result is `"."`. |
| `path.split(p)` | `dir, base`: everything up to and including the last `/`, and the rest (`split("a/b")` → `"a/", "b"`; `split("b")` → `"", "b"`). `dir .. base == p`. |
| `path.parts(p)` | The normalized components as an array (`"/a/b"` → `{"/", "a", "b"}`, `"."` → `{}`). |
| `path.dirname(p)` | The normalized directory: `"."` for a bare name, `"/"` for the root. Trailing `/` are ignored (`dirname("a/b/")` → `"a"`). |
| `path.basename(p)` | The last component; `"/"` for the root, `"."` for `""`. Trailing `/` are ignored. |
| `path.ext(p)` | The extension of the basename, from its last `.`, or `""`. A leading dot is not an extension: `ext(".bashrc")` → `""`, `ext(".config.lua")` → `".lua"`, `ext("a.")` → `"."`. |
| `path.stem(p)` | The basename without `ext(p)`. |
| `path.with_ext(p, ext)` | `p`, normalized, with its extension replaced (`ext` with or without the leading dot; `""` removes it). |
| `path.is_absolute(p)` | Starts with `/`. |
| `path.relative(base, target)` | The path that goes from `base` to `target`, both normalized. Both must be absolute or both relative, else `nil, message, "invalid"`; a relative `base` with `..` that cannot be followed (`relative("..", "a")`) is `invalid` too. |
| `path.starts_with(p, prefix)` | Whether `prefix` is `p` or one of its ancestors, by whole components (`starts_with("/srv/app", "/srv")` is true, `("/srv2", "/srv")` false). |
| `path.separator` | `"/"`. |

## Behavior

- Paths are byte strings. No encoding is assumed; `/` is the only
  separator (Windows paths come with a Windows target).
- Every function is pure: no file system, no working directory, no errors
  except `relative`'s documented `invalid` (see
  [`std-conventions.md`](std-conventions.md)).
- A non-string argument raises.
- Things that need the disk or the current directory (`absolute`,
  `realpath`, globbing) live in [`@std.fs`](std-fs.md).

## Testing strategy

`tests/std/path_test.lua`, table-driven: Go's `path/filepath` test tables
for `Clean`, `Join`, `Split`, `Dir`, `Base`, `Ext` and `Rel`, adapted where
Luna deliberately differs (`ext` of dot files, `join` of absolute parts),
plus the root, empty strings, repeated slashes, `..` chains and bytes
beyond ASCII. The same file runs in a built binary.

## Success criteria

1. Every function matches its table in both modes.
2. `dirname(p)`, `basename(p)` and `join(dirname(p), basename(p))` agree
   with `normalize(p)` for every test input.

## Decisions

1. Go's `path/filepath` semantics (clean, join, rel), with Node's
   `extname` rule for dot files, which is what people expect.
2. Pure Lua, no native core.
