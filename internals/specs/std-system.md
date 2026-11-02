# Spec: `@std` system modules (capability map)

Status: **implemented**. Plan and tasks: `tasks/archive/std-system/`.

## Objective

A Luna script can replace a shell script: paths, files, environment, time
and child processes, the same in `luna run` and in a static binary, with
one error convention across every `@std` module. These are the foundation
the later modules (`dotenv`, `log`, `csv`, `template`, `http`…) build on.

## Capability map

| id | Responsibility | Depends on | Spec |
|---|---|---|---|
| `std-conventions` | Error convention for every `@std` module (`nil, message, code`) and its C helper (errno → code); mixed modules (Lua API over a native core) in `luna run` and `luna build` | std-core | [`std-conventions.md`](std-conventions.md) |
| `std-path` | Lexical path operations (Lua): join, normalize, split, dirname, basename, ext, relative | std-conventions | [`std-path.md`](std-path.md) |
| `std-fs` | Files and directories: read/write (atomic), stat, list, walk, glob, mkdir, remove, copy, rename, links, temp files | std-conventions, std-path | [`std-fs.md`](std-fs.md) |
| `std-env` | Environment variables, working directory, platform, user directories, process identity | std-conventions | [`std-env.md`](std-env.md) |
| `std-time` | Wall clock, monotonic clock, sleep, durations, RFC 3339 and strftime formatting/parsing, UTC and local offsets | std-conventions | [`std-time.md`](std-time.md) |
| `std-process` | Run and spawn programs: arguments without a shell, cwd, env, stdin/stdout/stderr pipes, timeouts, signals, exit | std-conventions, std-env, std-time | [`std-process.md`](std-process.md) |

Build order: std-conventions → std-path → std-fs, std-env, std-time →
std-process.

luna's own internals (`luna.internal`: stat, mkdir_p, list, realpath, the
process pool) move onto the same C code as `std-fs` and `std-process`, as
`@std.embed` already shares its matcher: one implementation, tested once.

## Error convention (proposed, applies to every `@std` module)

Go's style, in Lua's own terms (`io.open` already returns `nil, message,
errno`):

```lua
local text, err, code = fs.read("config.toml")
if not text then
    if code == "not_found" then text = DEFAULTS else error(err) end
end

local data = assert(fs.read("config.toml"))  -- or let it fail loudly
```

- An expected failure (missing file, permission, timeout, invalid input
  data) returns `nil, message, code`. Functions with nothing to return give
  `true` on success, so `assert(fs.write(p, s))` works.
- `message` is for humans: `fs.read: config.toml: no such file or
  directory`. `code` is for programs: a short, stable string
  (`not_found`, `exists`, `permission`, `is_dir`, `not_dir`, `not_empty`,
  `invalid`, `timeout`, `busy`, `io`, …), part of the API.
- A programming error (wrong argument type, unknown option) raises, with
  the caller's position, like Go's panics.
- It is for functions that **can fail**. Functions defined for every input
  (most of `@std.path`) have no error values; handles and iterators, whose APIs have several steps,
  apply it per step (details in
  [`std-conventions.md`](std-conventions.md)).

## Assumptions

1. POSIX only (Linux targets today); no Linux-only detail leaks into the
   API, so macOS and Windows can come later without breaking it.
2. Blocking APIs: no event loop or coroutine scheduler in this round.
   `process.spawn` returns a handle to wait on or kill; async I/O belongs
   with `net`/`http`.
3. Strings are bytes, as in Lua 5.1: no encoding is assumed for file
   contents or paths.
4. `@std.cc` stays `luna run` only; nothing here changes it.

## Out of scope

File watching (it comes with `--watch`), async I/O, Windows paths,
`luna lint`/`fmt`/`doc`.
