# Spec: `@std.env`

Status: **implemented**. Plan and tasks: `tasks/archive/std-system/`. Map: [`std-system.md`](std-system.md) (id `std-env`).

## Objective

The process's surroundings: environment variables, the current directory,
the platform, the user's standard directories and the process identity,
without parsing `os.getenv` results by hand.

## API

```lua
local env = require("@std.env")

local port = tonumber(env.get("PORT", "8080"))
assert(env.set("APP_MODE", "production"))
print(env.os, env.arch)                    --> linux  amd64
print(env.expand("$HOME/.config/${APP}"))  --> /home/luna/.config/myapp
local cache = assert(env.cache_dir())      --> /home/luna/.cache
```

### Variables

| Function | Result |
|---|---|
| `env.get(name, default?)` | The value, or `default` (or `nil`) when unset. An empty value is a value. |
| `env.set(name, value)` | `true`, or `nil, message, "invalid"` for an empty name or one with `=` or `\0`, or a value with `\0` |
| `env.unset(name)` | `true` (unsetting a missing variable is fine); `invalid` as for `set` |
| `env.all()` | A table `{name = value}` of the whole environment (a copy) |
| `env.expand(text, lookup?)` | `text` with `$NAME` and `${NAME}` replaced by their values (`""` if unset) and `$$` by `$`. `${NAME:-default}` uses `default` when `NAME` is unset or empty. `lookup(name)` replaces `env.get` as the source (a table is accepted too). No other shell syntax. |

Changes are visible to `os.getenv`, to later `env` calls and to child
processes (`@std.process`), in both modes.

### Directory and platform

| Function / field | Result |
|---|---|
| `env.cwd()` | The current directory, absolute |
| `env.chdir(dir)` | `true` |
| `env.os` | `"linux"` (later `"macos"`, `"windows"`, `"wasi"`) |
| `env.arch` | `"amd64"`, `"arm64"` or `"rv64"`: the names `--target` uses |
| `env.target` | `env.os .. "/" .. env.arch`, e.g. `"linux/arm64"` |
| `env.hostname()` | The host name |

`env.os`/`env.arch` describe what the code runs on: the binary's target
after `luna build`, luna's own platform under `luna run`.

### User directories

| Function | Result |
|---|---|
| `env.home()` | `$HOME`, else the user database (`getpwuid`); `not_found` if neither |
| `env.user()` | The user name (`$USER`, else `getpwuid`) |
| `env.temp_dir()` | `$TMPDIR` or `/tmp` |
| `env.config_dir()` | `$XDG_CONFIG_HOME` or `~/.config` |
| `env.cache_dir()` | `$XDG_CACHE_HOME` or `~/.cache` |
| `env.data_dir()` | `$XDG_DATA_HOME` or `~/.local/share` |
| `env.state_dir()` | `$XDG_STATE_HOME` or `~/.local/state` |

An XDG variable that is set but relative is ignored, as the XDG spec says.
These only compute paths; they never create directories.

### Process identity

| Function | Result |
|---|---|
| `env.pid()`, `env.ppid()` | Process ids |
| `env.uid()`, `env.gid()` | Real user and group ids |
| `env.executable()` | The absolute path of the running executable (`luna` under `luna run`, the program in a binary) |

## Behavior

- Absence is not an error: `env.get` returns `nil`/the default. Only
  invalid names and system failures return errors (with codes).
- Non-string arguments raise.

## Technical design

Mixed module ([`std-conventions.md`](std-conventions.md)): `native.c`
does `setenv`/`unsetenv`/`environ`, `getcwd`/`chdir`, `gethostname`,
`getpwuid_r`, `getpid`… and `env.lua` the API, `expand` and the XDG
directories. The platform fields are compile-time constants of the target,
so a binary built for arm64 reports `arm64`.

## Testing strategy

`tests/std/env_test.lua`: get/set/unset round trips and invalid names
(codes); `set` visible to `os.getenv` and to a child (`@std.process` once
it exists; until then, `luna run` of a script); `expand` table (`$A`,
`${A}`, `${A:-d}`, `$$`, unknown names, `$` at the end, a lookup table);
`chdir`/`cwd`; XDG fallbacks with variables set, unset and relative; `home`
with and without `$HOME`. `tests/build/`: `env.target` of a binary built
for each target (qemu) is that target.

## Success criteria

1. Every function works in both modes and returns codes on failure.
2. `env.os`/`env.arch` of a binary match its `--target`.

## Decisions

1. `expand` supports `$A`, `${A}`, `${A:-default}` and `$$` only: enough
   for configuration files, nothing a person would mistake for a shell.
2. Target names (`amd64`, `rv64`) instead of `uname` names, so they match
   `luna build --target`.

### Taken during implementation

3. **Mixed, not native**: `expand` and the XDG rules are text handling;
   in Lua they carry their annotations in the real code.
4. `tests/std/binaries.sh` passes `LUNA_TARGET` to each binary, and
   `env_test.lua` checks `env.target` against it on every target (qemu).
5. The "visible to child processes" check waits for `@std.process`
   (`process_test.lua`).
6. `env.cpus()`: the processors the process may run on, from its CPU
   affinity (a container's or `taskset`'s limit), at least 1; for
   @std.http's `workers = 0`.
