# Spec: `@std` conventions (errors, mixed modules)

Status: **implemented**. Plan and tasks: `tasks/archive/std-system/`. Map: [`std-system.md`](std-system.md) (id
`std-conventions`, depends on `std-core` in [`std.md`](std.md)).

## Objective

Every `@std` module fails the same way, so a program handles an error from
`fs`, `process`, `json` or `toml` with the same three lines, and a module
author reports one with one call. And a module can be written as a Lua API
over a small native core, which `fs` and `process` need.

## Error convention

### Functions that can fail

```lua
local text, err, code = fs.read("config.toml")
if not text then
    if code == "not_found" then
        text = DEFAULTS
    else
        error(err)
    end
end

local data = assert(fs.read("config.toml"))   -- or fail loudly
```

- An **expected failure** returns `nil, message, code`:
  - `message` is for humans, `<module>.<function>: <subject>: <reason>`
    (`fs.read: config.toml: no such file or directory`). Its text may
    change between versions.
  - `code` is for programs: a short string from the table below. Codes are
    part of the API: they never change meaning and are only added to.
- A function with nothing to return gives `true` on success, so
  `assert(fs.write(path, data))` works.
- A **programming error** raises (like a Go panic), with the caller's
  position: a wrong argument type, an unknown option, an invalid enum
  value, a negative size. It is a bug to fix, not a condition to handle.
- **Functions defined for every input never fail** (most of `@std.path`):
  they have no error values at all.

### Several steps: handles and iterators

- A **handle's method** that can fail follows the same rule
  (`handle:wait()` → `result` or `nil, message, code`).
- An **iterator** (`for entry in fs.walk(dir)`) cannot return `nil` without
  ending the loop, so a failure in the middle is yielded as an item that
  carries it (`entry.err`, `entry.code`); the loop goes on with what
  remains. Each module documents how its iterators report errors.
- An iterator whose items are plain values (the lines of a file) cannot
  carry an error, so a failure in the middle raises; failures that can be
  known before the first item (the file cannot be opened) are returned by
  the function that makes the iterator: `for line in assert(fs.lines(p))`.
- **Nothing fails silently**: an error is always returned, raised or
  yielded, never skipped.

### Codes

| Code | Meaning | From (POSIX) |
|---|---|---|
| `not_found` | The file, directory, program or process does not exist | `ENOENT`, `ESRCH` |
| `exists` | It already exists | `EEXIST` |
| `permission` | Not allowed | `EACCES`, `EPERM` |
| `is_dir` | A directory where a file was expected | `EISDIR` |
| `not_dir` | A file where a directory was expected | `ENOTDIR` |
| `not_empty` | The directory is not empty | `ENOTEMPTY`, `EEXIST` on rmdir |
| `busy` | In use | `EBUSY`, `ETXTBSY` |
| `cross_device` | Cannot move across file systems | `EXDEV` |
| `no_space` | No space or quota left | `ENOSPC`, `EDQUOT` |
| `read_only` | Read-only file system | `EROFS` |
| `loop` | Too many symbolic links | `ELOOP` |
| `name_too_long` | A path or name is too long | `ENAMETOOLONG` |
| `invalid` | Invalid input data (a malformed path, date, JSON, TOML…) | `EINVAL` and module checks |
| `timeout` | A time limit was reached | `ETIMEDOUT`, module checks |
| `exit` | A program exited with a failure (`@std.process`) | module checks |
| `not_terminal` | A terminal was needed (`@std.tty`) | `ENOTTY`, module checks |
| `closed` | The input ended where more was needed (`tty.read_key`, `@std.cli` prompts) | module checks |
| `truncated` | Data ended inside what it was still describing (`@std.compress`, `@std.archive`) | module checks |
| `too_long` | Past a limit on size or count (`max`, `entries`) | module checks |
| `unsafe` | Refused as hostile: an archive entry that would leave its destination (`@std.archive`) | module checks |
| `unsupported` | Valid input using what the module does not implement (an encrypted zip entry, bzip2) | module checks |
| `constraint` | A database constraint failed (`@std.sqlite`; a 4th value says which: `unique`, `foreign_key`…) | module checks |
| `io` | Any other system error | everything else |

`reason` for a system error is `strerror` with its first letter in lower
case (`no such file or directory`), as Go prints it.

### Existing modules

`@std.json`, `@std.toml` and `@std.embed` adopt the third value:
`json.decode`/`toml.decode` return `invalid`; `embed` returns `not_found`,
`is_dir` or `invalid`. Messages keep their current text.

## Mixed modules

A module can be a Lua API over a native core:

```
src/std/<name>/<name>.lua   the public module: Lua code + LuaLS annotations
src/std/<name>/native.c     the core: luaopen_std_<name>_native
src/std/<name>/*.c          more C of the module (shared with luna, like embed/match.c)
```

- The core is registered as `@std.<name>.native` and only the module's
  own Lua requires it. It is internal: not documented, not stable, and
  `luna build` rejects `require("@std.<name>.native")` outside `@std`.
- Kinds: **Lua** (only `<name>.lua`), **native** (`native.c` +
  `---@meta` stub, as today) and **mixed** (`<name>.lua` without `---@meta`
  + `native.c`). The kind is decided by the files, as today.
- `luna run`: the core is preloaded like any native module; the Lua part
  is embedded like any Lua module.
- `luna build`: the Lua part is compiled from luna's embedded copy; its
  `require` of the core adds the native module to the binary (compiled
  per target and mode, cached), as a native module used directly.
- A module may have **submodules**: `src/std/<name>/<sub>.lua` is
  `@std.<name>.<sub>` (and `std.<name>.<sub>`), embedded like the module
  (`---@meta` stubs excepted). @std.compress has one per format.
- An **internal submodule**, `src/std/<name>/internal/<sub>.lua`, is
  `@std.<name>.internal.<sub>`: a Lua file of the module that is not API
  (@std.http's parts). Like a core, only @std code may require it
  (`luna build` rejects it elsewhere) and it has no `std.` alias.
- A **part** of a core is an entry of its own, `@std.<name>.native.<part>`
  (`luaopen_std_<name>_native_<part>`, in any C file of the module), for
  what only some programs need: `luna build` links the module's object
  once, and the part's code stays out of a binary that does not require
  it (sections are collected). `@std.tls` uses `@std.crypto.native.tls`,
  so a program that only hashes does not carry Mbed TLS.

## C helper

`src/std/errors.h`, header-only (`static` functions) and installed with
the native modules (`lib/luna/std/`): each module that includes it gets its
own copy, so a binary linking several modules has no duplicate symbols and
one that uses none carries nothing:

```c
/* nil, "<func>: <subject>: <strerror(err)>", <code of err>; returns 3 */
int luna_std_fail_errno(lua_State *L, const char *func, const char *subject, int err);
/* nil, "<func>: <message>", <code>; returns 3 */
int luna_std_fail(lua_State *L, const char *func, const char *code, const char *fmt, ...);
/* the code of an errno ("io" if unknown) */
const char *luna_std_errno_code(int err);
```

A module's Lua code uses a small helper in the same spirit (in each
module, not a shared public module).

## Build manifest

By default a native module compiles every `.c` of its directory and of
its `deps/<lib>/` (at any depth, but not under `included/`), and each
`deps/<lib>/` (and its `included/`) is an include path. A library whose
build system does more — defines, a source list, a nested include
directory (PCRE2) — says so in an optional `src/std/<name>/build.conf`:

```
# comments and blank lines are ignored
define HAVE_CONFIG_H
define PCRE2_CODE_UNIT_WIDTH=8
include deps/pcre2/src
source native.c
source deps/pcre2/src/pcre2_compile.c
```

- `define NAME[=VALUE]`: `-DNAME[=VALUE]` for every C file of the module.
- `include DIR`: one more include path, after the default ones.
- `source FILE`: when there is at least one, exactly these files are
  compiled instead of the default set (each must exist).
- Paths are relative to the module's directory and may not leave it
  (no absolute paths, no `..`). Anything else is an error.

The same file drives the three builds of a module, so they cannot
diverge: xmake (luna's own copy), `xmake bootstrap` (from the luna
target's file configuration) and `luna build` (`runtime.std_object`,
which also puts the manifest in the object's cache key). It is installed
with the module in `lib/luna/std/<name>/`.

### Files per operating system

Code that differs per system lives in `<part>_<system>.c` (`linux`, `darwin`, `windows`, or `posix` for what
Linux and macOS share), beside `native.c`, which stays the portable binding of C to Lua. A file with a system suffix is
compiled only for targets of that system; every other file of the module compiles everywhere. The module's files talk
through a small internal header (`poll.h`, `core.h`...) whose functions are named `luna_<module>_<what>`. One rule,
implemented in xmake, in the luna path and in `luna build` and tested to agree: see
[`native-per-os.md`](native-per-os.md).

## Testing strategy

- `tests/std/conventions_test.lua`: every code of the table for the
  errno values that produce it (through `fs`, which exercises the
  helper); `json`, `toml` and `embed` return their codes.
- `tests/build/`: the first real mixed module (`@std.fs`) in a binary,
  cross under qemu; `require("@std.fs.native")` from a program is a build
  error.

## Boundaries

- **Always:** a new failure mode gets an existing code if one fits.
- **Ask first:** a new code.
- **Never:** change the meaning of a code; raise for an expected failure;
  return `nil` without a message.

## Success criteria

1. Every function of this round follows the convention, checked by tests
   (the code, not only `nil`).
2. `json`, `toml` and `embed` return codes.
3. A mixed module works the same in `luna run` and in a binary, and its
   core cannot be required from a program.

## Decisions

1. Go's `value, err` in Lua's own terms (`io.open` already returns
   `nil, message, errno`), with a string code instead of an errno number:
   portable and readable (`code == "not_found"`).
2. Programming errors raise; expected failures return. Functions defined
   for every input have no error values.
3. Iterators yield their errors as items instead of stopping.

### Taken during implementation

4. **Header-only helper** (`static inline` in `src/std/errors.h`): a binary
   that links several native modules has no duplicate symbols, and one
   that links none carries nothing.
5. An iterator whose items are plain values (lines) raises on a failure in
   the middle; what can fail before the first item is returned by the
   function that makes the iterator (`assert(fs.lines(p))`).
6. The core of a mixed module gets no `std.` alias, and `resolve` adds it
   to the binary's natives (`"fs.native"`, compiled from
   `lib/luna/std/fs/`) only when `@std` code requires it.
7. Writing this convention down found two bugs in `@std.json`
   (internals/specs/std-json.md, decisions 8 and 9).
8. There is no `conventions_test.lua`: every module's own tests check the
   code of each failure (`fs_test.lua` covers the errno table), which
   keeps each check next to the function it is about.
9. **`build.conf`** (round 3, for PCRE2): one manifest read by xmake,
   the bootstrap and `luna build`, instead of special cases per library
   in each. Its sources are plain paths, not globs: a library's source
   list is short and fixed, and a missing file is reported by name.
