# Spec: `@std.embed`

Status: **implemented**. Map: [`std.md`](std.md) (id `std-embed`, depends on
`std-core`). Plan and tasks: `tasks/archive/std-embed/`.

## Objective

A program declares in code which files it needs, like Go's `//go:embed`,
and `luna build` bakes exactly those files into the binary. The same code
reads them from disk under `luna run`. No special directory: the program
says what it embeds, relative to the file that declares it. It is the last
missing piece of `luna build` (AGENTS.md, "Still to do").

User: someone who ships a Lua program as a single file and needs its assets
(templates, configs, SQL, images…) inside it.

## Scope

**In:**
- `@std.embed`: `embed.files(patterns…)` → a read-only file system;
  `embed.file(path)` → the contents of one file.
- Static detection of the declarations on the compiled bytecode (the same
  technique as `require`), resolution of the patterns and embedding at build
  time.
- The same behavior in `luna run`, `luna test` and binaries.

**Out:**
- Writing, watching or reloading embedded files; compression.
- Patterns computed at runtime (non-literal arguments are a build error).
- `**`: a directory already embeds its whole tree (Go semantics).

## Behavior

```lua
local embed = require("@std.embed")

local static = embed.files("static", "templates/*.html")
local page = assert(static:read("templates/index.html"))
for _, entry in ipairs(assert(static:list("static/img"))) do
    print(entry.name, entry.is_dir, entry.size)
end

local schema = embed.file("schema.sql")   -- a string
```

### Declarations

| Function | Behavior |
|---|---|
| `embed.files(pattern, ...)` | A file system with every file matched by the patterns |
| `embed.file(path)` | The contents of exactly one file, as a string |

- Arguments must be **literal strings** in the call itself:
  `embed.files("a", "b")`. Anything else is a build error with
  `file:line`. Supported forms: `require("@std.embed").files(...)`,
  `local embed = require("@std.embed")` + `embed.files(...)` in the same
  function or in nested functions (as an upvalue). `std.embed` is accepted
  too.
- Patterns are relative to the **directory of the declaring file** and use
  `/`. They follow the glob rules shared with `fs.glob` and
  `@std.pattern` (`*`, `?`, `[...]`, `**`, `{a,b}`, `\` escapes;
  internals/specs/std-pattern.md): a leading `.` must be matched explicitly. No
  `.` or `..` components, no leading or trailing `/`, no empty components.
- A pattern that names a directory embeds its whole tree, skipping entries
  whose name starts with `.`; a hidden file named explicitly (or matched by
  a pattern component that starts with `.`) is included.
- A pattern that matches nothing is an error. Only regular files (symlinks
  are followed); anything else is an error.
- `embed.file` accepts one pattern that must match exactly one regular file.
- The same calls work at runtime: in `luna run` they resolve the patterns
  on disk (same rules, same errors); in a binary they return the embedded
  files. A declaration the build did not see (a form the analysis does not
  follow) is a runtime error in the binary, never a silent empty result.

### The file system object

| Method | Behavior |
|---|---|
| `fs:read(path)` | Contents as a string, or `nil, err` |
| `fs:exists(path)` | `true` for a file or an implied directory |
| `fs:size(path)` | Size in bytes, or `nil, err` |
| `fs:list(dir?)` | Entries of a directory (`""`/`nil` = root), sorted: `{name, path, is_dir, size}`; or `nil, err` |
| `fs:paths()` | Every file path, sorted |

- Paths are the matched paths, relative to the declaring directory
  (`static:read("static/logo.png")`). Directories exist only as prefixes of
  embedded files (as in Go's `embed.FS`).

## Technical design

- **Detection** (`luna.internal.compile`, C, on the bytecode): besides
  `requires`, it returns `embeds = {{line, kind = "files"|"file",
  patterns}}` and `embed_errors = {{line, message}}`. It tracks the register
  that holds a literal `require("@std.embed")` result until it is
  overwritten (`testAMode`), and nested closures that capture it
  (`CLOSURE` + `MOVE`/`GETUPVAL` pseudo-instructions).
- **Matching:** one implementation in C (`src/std/embed/match.c`), used by
  the module in `luna run` and by the build through
  `luna.internal.embed_match(dir, patterns)`. Output: sorted file paths.
- **Build:** `resolve` collects the declarations of every module
  (`chunkname`, directory, line, kind, patterns); `main` resolves them
  (errors with `file:line`); `codegen` emits one `#embed` per distinct file
  (C23; `main.c` is compiled with `-std=gnu23`, so no bytes are written into
  the generated C) and a declaration table keyed by (chunkname, patterns).
- **Runtime:** `luna_runtime_bundle_main` gets the declaration table and
  stores it in the Lua registry. `@std.embed` (native) finds the caller's
  chunkname with `lua_getinfo`: in a binary it looks the declaration up in
  the table; in `luna run` it matches on disk under the chunk's directory.
- **Module layout:** `embed` is the first native module with more than one
  C file; every `.c` of a module directory is compiled (luna and the cached
  per-target object already do that for `deps/`).

## Testing strategy

- Unit (`tests/build/unit/`): detection (chained, local, upvalue, `file`,
  several patterns, non-literal → error, `std.embed` alias); matching
  (`embed_match`: directories, hidden files, explicit hidden, no match,
  invalid patterns, character classes); codegen of the tables.
- `tests/std/embed_test.lua` (`luna test`, disk mode): every function and
  method, path rules, errors.
- `tests/build/build.sh`: a program built from a copy of its tree, the copy
  deleted, run from another directory with `env -i` → same output as
  `luna run` (including a checksum of a binary asset); build errors for a
  non-literal argument and a pattern without matches; hello does not grow;
  a multi-megabyte asset builds; cross-target run under qemu.

## Boundaries

- **Always:** binaries read embedded data only from themselves; build and
  run use the same matching code.
- **Ask first:** runtime-computed patterns, compression, a `**` syntax.
- **Never:** embed files the program did not declare; fall back to the disk
  in a binary.

## Success criteria

1. The same program gives the same output with `luna run` and with its
   binary, run elsewhere with `env -i`, after its assets were deleted.
2. Only declared files are in the binary; programs that do not use
   `@std.embed` do not grow.
3. Non-literal declarations and patterns without matches fail the build
   with `file:line`.
4. A multi-megabyte asset builds without a noticeable slowdown.
5. `xmake smoke` and `xmake bootstrap` green.

## Decisions

1. Declarations in code (Go style), not a special `embed/` directory.
2. Patterns relative to the declaring file; Go's matching rules; hidden
   entries skipped inside directories.
3. `#embed` instead of byte arrays in the generated C.
4. A declaration the build missed fails loudly at runtime.
5. No `read_bytes` (use `string.byte` on `read`).

### Taken during implementation

6. **`fnmatch(3)` with `FNM_PERIOD` instead of Go's `path.Match`**: the
   same syntax, standard in musl (and in every target bundle), and
   `FNM_PERIOD` is exactly the hidden-file rule: `*` does not match `.env`
   (Go's `*` does), `.env` and `.*` do.
7. **The resolution lives in `luna.cmd.build.embed`**: declarations → distinct
   absolute files (`luna.internal.realpath`) and per-declaration entries.
   A path with `"`, `\` or a control character cannot be written in
   `#embed "..."` and is a build error.
8. **The registry key `luna.embed` is always set in binaries**, even with
   no declarations: its presence is what tells the module it runs in a
   binary, so a binary never falls back to the disk.
9. Hello world grows 192 bytes (the empty declaration table and the
   registry setup). A 4 MB asset adds ~70 ms to a build.
10. The shared fixture tree lives in `tests/std/embed_data/`, next to the
    `@std.embed` test that declares it (patterns are relative to the
    declaring file); `tests/build/fixtures/embed/` is the build program.
12. Round 3: the matcher is the shared one (`src/std/glob.h`) instead of
    `fnmatch(3)`, which replaces decision 6: the same component rules
    (the leading-dot rule included), plus `**` and `{a,b}` (braces are
    expanded before the walk, so an alternative may contain `/`), and
    syntax errors named in the message (`invalid pattern "x[": an
    unclosed [`).
