# Spec: luna's repository as a luna project

Status: **implemented** (2026-11-10; Decisions 11-18 are the approval, 19-23 what the work found).
Measured on 3 cores: a full `luna build` (luna, mirrors and LuaLS) about 4.5 minutes; a rebuild after
an edit of a `src/cmd` Lua file about 1 minute; a no-op `luna build` about 4 seconds (gap 2, a
fast path for third-party objects, was not needed). Depends on `build.lua`
(internals/specs/build-script.md, implemented) and `luna task`
(internals/specs/luna-task.md, implemented). Roadmap: the "Later" item of
build-script.md.

## Objective

With a luna binary at hand, everything this repository needs is done by
luna itself, from a root `Luna.toml`, a `build.lua` and tasks:

```
luna task prepare       fetch the pinned sources, generate the tables
luna build              compile luna, the runtime/std mirrors, LuaLS (build.lua)
luna task tour          luna's documentation site
luna test | fmt | lint  the project's own checks
luna task smoke         the driver of tests/ (suites, items, profiles)
luna task bootstrap     gen 1 -> 2 -> 3, gen 2 == gen 3
```

`xmake` and `just` are not removed and not required: `xmake` stays the
way to get the very first luna from nothing but docker, and stays a
second, independent description of the build (reproducibility: a build
that depends on one tool is a build nobody can check). When the build
changes, both are updated, and a task proves they agree (Parity).

Not goals: Windows/macOS targets; replacing the gen 0 container;
porting the ~25 shell scripts under `tests/` (only the driver is ported);
a new feature of luna (gaps of `@std.build` are listed, not designed).

## Principles

1. **Docker only where Alpine is needed.** gen 0 (Alpine's static LLVM,
   LLD, the backend) and the target bundles (Alpine's packages) run in
   the gen 0 container, started by a task. Nothing else uses docker.
2. **`build.lua` is a function of the source tree.** It never writes the
   tree (the sandbox forbids it) and never fetches into it. What must
   exist in the tree (fetched sources, generated tables) is made by the
   task `prepare`, exactly where xmake puts it today (`deps/`,
   `src/std/*/deps/`, gitignored). Editors, LuaLS, clangd and the
   `lib/luna/std` mirror keep seeing a normal tree.
3. **One implementation of every algorithm.** Generators and parsers
   are plain Lua 5.1 modules in `scripts/lib/` that take their inputs as
   arguments and return text; xmake's scripts and luna's tasks are thin
   callers. (Today they are xmake Lua with `import(...)`; that is why
   they must be rewritten once, not copied.)
4. **Tasks are scripts or luna commands, never a shell** (luna-task.md).
   A task script may spawn programs (`docker`, `git`, `sh tests/x/run.sh`,
   `luna`) through `@std.process`, as any program does.

## The first luna (chicken and egg)

| You have | You do |
|---|---|
| nothing but docker + xmake | `xmake` (unchanged): gen 0 in the container, then luna by xmake. Then everything below works. |
| docker + any luna (an older build, a release) | `luna task gen0 && luna task all`. No xmake. |
| a luna and gen 0 already (`lib/luna/host/…`, `build/gen0`) | `luna task all`, or just `luna build` |

What needs docker (and only that):

| Task | Runs in the container | Produces |
|---|---|---|
| `gen0` | `scripts/gen0/build.sh` (LLD, the backend, the gen 0 compiler; **inside** the container it still uses xmake and the `in_gen0` half of `xmake.lua`) | `lib/luna/host/<triple>/` (libluna_backend.a, libstdc++, zstd, z), `lib/luna/targets/x86_64-…/`, `lib/clang/`, `vendor/`, `build/gen0/` |
| `bundle` | `scripts/target.sh <arch>` | `lib/luna/targets/<arch>-…/`, compiler-rt in `lib/clang/` |

The docker call is `scripts/lib/docker.lua` (a port of
`scripts/xmake/gen0.lua`: `docker build` with the arguments from
`scripts/alpine.lock`, `docker run --user <uid>:<gid> -v <root>:<root>`).
The host needs no xmake for it. `xmake.lua` therefore stays the
definition of gen 0 (its container half), and the Dockerfile and
`build.sh` are unchanged.

**Prebuilt inputs.** `libluna_backend.a` (about 510 MB) is built, not
fetched, and Alpine's packages are pinned by version, not by hash
(`scripts/alpine.lock`), so gen 0 is reproducible in versions, not in
bytes. `build.lua` treats the host bundle as an *input it checks*, with a
stamp: `gen0` writes `build/gen0.stamp` (sha256 of the lock, of the
Dockerfile, of `build.sh`, of `libluna_backend.a`) and `build.lua`
declares only that file with `build.input`, so a no-op build does not
hash 510 MB. A missing bundle is `build.fail("run: luna task gen0")`.
A published bundle with a pinned sha256 (so a developer needs no docker
at all) is possible later with the same stamp (open question 1).

## `Luna.toml`

```toml
[package]
name = "luna"
version = "0.1.0"          # equal to the version luna prints (a test checks it)
description = "A Lua 5.1 runtime and toolchain in one static binary"

[build]
entry = false              # only build.lua: it installs what it made
script = "build.lua"
output = "."               # luna and lib/luna/ where the prefix discovery looks for them
optimize = "speed"
allow = ["net"]            # fetching pinned sources is `prepare`'s: see Permissions

[test]
paths = ["tests", "src"]
timeout = 120
jobs = 0

[lint]
exclude = ["deps/**", "vendor/**", "build/**", "lib/**", ".downloads/**", "src/std/*/deps/**",
           "tests/*/fixtures/**"]

[fmt]
exclude = ["deps/**", "vendor/**", "build/**", "lib/**", ".downloads/**", "src/std/*/deps/**",
           "tests/*/fixtures/**"]

[tasks.gen0]
desc = "gen 0 in docker: LLD, the backend, the host bundle, the gen 0 compiler"
script = "scripts/tasks/gen0.lua"

[tasks.bundle]
desc = "A target bundle in docker: luna task bundle -- aarch64"
script = "scripts/tasks/bundle.lua"

[tasks.prepare]
desc = "Fetch scripts/deps.lock into the tree and generate the tables (unicode, tzdata, CLDR, mimedb, psl, lpeg)"
script = "scripts/tasks/prepare.lua"

[tasks.compile]
desc = "luna build"
luna = ["build"]

[tasks.tour]
desc = "luna's documentation site, lib/luna/docs (skipped when its inputs did not change)"
script = "scripts/tasks/tour.lua"

[tasks.all]
desc = "prepare, compile, tour: what `xmake` and `xmake tour` build together"
depends = ["prepare", "compile", "tour"]

[tasks.smoke]
desc = "The tests: luna task smoke -- [--changed] [-n] [-v] [suite | suite:items | quick | all]..."
script = "tests/run.lua"

[tasks.bootstrap]
desc = "gen 1 -> 2 -> 3, gen 2 == gen 3, then the quick tests with gen 3"
script = "scripts/tasks/bootstrap.lua"

[tasks.parity]
desc = "The xmake path and the luna path agree (see the spec)"
script = "scripts/tasks/parity.lua"

[tasks.units]
desc = "luna's unit tests"
luna = ["test", "tests/build/unit", "tests/project/unit"]

[tasks.fmt]
luna = ["fmt", "--check"]

[tasks.lint]
luna = ["lint"]

[tasks.check]
desc = "A checkpoint: fmt, lint, every suite, then the bootstrap"
script = "scripts/tasks/check.lua"

[tasks.clean]
desc = "Delete the tests' cache and logs (build/tests); `-- all` also build/ (not gen 0)"
script = "scripts/tasks/clean.lua"
```

Names have no hyphens (`xmake smoke` and `just test-changed` become
`smoke` and `smoke -- --changed`). `luna task smoke -- std:yaml build`
passes the selection to the one task named. The paths in `[lint]`/`[fmt]`
`exclude` are checked against the keys the schema really has (step 4).

### Permissions

`[build] allow` is read by every `luna build`/`run`/`test` of the
repository and **grants without asking**: a clone's `Luna.toml` decides
what `build.lua` may do, the honest note build-script.md already makes.
Here the list is short because the work is split:

- `build.lua` fetches nothing (principle 2): it needs **no** `net`, no
  `run`, no `env`. It reads only under the root. (`allow = []` is the
  goal; `net` is listed only while step 3 uses `build.fetch` for LuaLS's
  source, then it moves to `prepare`.)
- `prepare` is a task: unsandboxed, it downloads with `@std.http.client`,
  checks the sha256 of every archive before extracting (a mismatch deletes
  the file and fails), extracts with `@std.archive`, and runs `luna cc`
  to build `zic`. Its only network use is the URLs of `scripts/deps.lock`.
- `gen0` and `bundle` spawn `docker`: permission-free as tasks (a task
  runs with the user's rights, like `make`); a developer who runs
  `luna task gen0` asked for it by name.

## `build.lua` (outline)

Plain Lua 5.1, sandboxed. Everything it uses besides `@std.build` is a
pure module of `scripts/lib/` or one of the sandbox's `@std` modules
(`fs`, `path`, `hash`, `text`, `json`).

```lua
local build = require("@std.build")
local fs = require("@std.fs")
local path = require("@std.path")
local embed_lua = require("scripts.lib.embed_lua") -- (modules) -> C text
local stdconf = require("scripts.lib.std_conf")    -- build.conf -> defines, includes, sources
local luals = require("scripts.lib.luals")         -- LuaLS source units per OS

local host = build.host.triple                       -- x86_64-unknown-linux-musl
local bundle = "lib/luna/host/" .. host
build.input("build/gen0.stamp")
if not fs.is_file(bundle .. "/libluna_backend.a") then
  build.fail("gen 0 is missing: run `luna task gen0`")
end

-- 1. LuaLS: for the target being built (the host by default).
local function luals_for(target) ... end            -- step below

-- 2. luna itself: only for the host (the backend exists only for it).
if build.target.triple == host then
  local objects = {}
  local function cc(files, extra)                    -- one call per group of equal flags
    local spec = { sources = files, includes = extra.includes, defines = extra.defines,
                   flags = extra.flags }
    for _, o in ipairs(build.cc(spec)) do objects[#objects + 1] = o end
  end

  -- the frontend: src/cmd/main.c, run.c, src/std/*.c, src/runtime/*.c, core, argparse, Lua
  cc({ "src/cmd/main.c", "src/cmd/run/run.c" }, { includes = { "src", "src/backend" } })
  cc(fs.glob("src/std/*.c"), { includes = { "src", "src/backend" } })
  cc(fs.glob("src/runtime/*.c"), { includes = { "src" }, defines = { "LUA_USE_POSIX" } })
  cc({ "src/core/compiler.c", "src/core/sha256.c" }, { includes = { "src", "deps/lua-5.1.5/src" } })
  cc({ "deps/argparse-1.1.0/argparse.c" }, { includes = { "deps/argparse-1.1.0" }, flags = { "-w" } })
  cc(lua_sources(), { defines = { "LUA_USE_POSIX" }, flags = { "-Wno-parentheses-equality" } })

  -- every native @std module: its own files and deps/<lib>/ (third party with -w),
  -- the include paths, defines and sources of its build.conf
  for _, dir in ipairs(fs.list("src/std")) do
    if fs.is_file("src/std/" .. dir .. "/native.c") then
      local conf = stdconf.read("src/std/" .. dir)   -- reads build.conf, deps/*/ includes
      cc(conf.own, conf.own_flags)
      cc(conf.third_party, conf.third_party_flags)   -- flags = { "-w" }
    end
  end

  -- the embedded Lua table: luna.cmd.*, luna.i18n.*, the Lua @std modules
  build.file("embedded_lua.c", embed_lua.generate(embedded_modules()))
  cc({ build.out .. "/embedded_lua.c" }, { includes = { "src" } })

  local exe = build.executable({
    name = "luna", objects = objects, host = false,
    libdirs = { bundle }, libraries = { "luna_backend", "libstdc++.a", "unwind" },
    flags = { "-static" },
  })
  build.install(exe, "luna")

  -- what `luna build` compiles per program: exact mirrors of the sources
  for _, f in ipairs(runtime_files()) do build.install(f, "lib/luna/runtime/" .. relative(f)) end
  for _, f in ipairs(std_files())     do build.install(f, "lib/luna/std/" .. relative(f)) end
  for _, f in ipairs(doc_assets())    do build.install(f, "lib/luna/doc/" .. relative(f)) end
  build.file("units.txt", unit_list(objects))        -- parity: one line per translation unit
  build.install(build.out .. "/units.txt", "build/luna-units.txt")
end

-- 3. LuaLS: deps/luals-3.19.2, units from scripts/luals.sources (luamake's lists, per OS),
--    compiled with build.cc for build.target, linked, stripped; plus the files of luna's own
--    (src/luals/*, @std as its library) installed beside it.
luals_for(build.target)
```

What each step is, relative to `xmake.lua`:

| xmake | build.lua |
|---|---|
| `luna` target: `add_files` + per-file includes/defines | the `cc` groups above (a group per equal flags; `std_conf` gives each native module's groups, as `std_build.lua` does) |
| `before_build` tzdata | `prepare` (generated header in the tree) |
| `deps` target (`deps.prepare`) | `prepare` |
| the `mirror` functions (runtime, std, doc) | `build.install` per file (stale files: gap 3) |
| `embed_lua.generate` | `build.file` + `build.cc` of that file |
| link against the host bundle, `-static` | `build.executable` |
| `luals` target, `scripts/xmake/luals.lua` | `luals_for` over `scripts/luals.sources` (the source list written out once; both paths read it) |
| `tour` target | task `tour` (it needs the *new* luna and LuaLS installed: not a function of the tree) |
| gen 0 "recompile all when gen 0 is newer" | not needed: object keys hold the compiler (gap 1) |

### Caching and the no-op build

- `luna build` reruns the script only when an input changed (build-script.md:
  every file it read, every glob, `build.input`). Reading the tree makes
  the script depend on ~1,500 files: hashing them is milliseconds.
- Each `build.cc` object is cached by the preprocessed text and the
  command. A script rerun after editing one `src/cmd/*.lua` file
  regenerates `embedded_lua.c`, recompiles that one object and relinks;
  everything else is a cache hit. **Cost to measure (step 5):** every hit
  still preprocesses its source (`-E`), about 400 files including SQLite,
  PCRE2 and Lexbor; if that is over a few seconds, gap 2.
- A no-op `luna build` (nothing changed) must not run the script: the
  target is under 1 s, as `xmake` is today.

## Where the output goes

`[build] output = "."` and `build.install(path, dest)` with `dest` =
`luna`, `lib/luna/runtime/…`, `lib/luna/std/…`, `lib/luna/doc/…`,
`lib/luna/tools/luals/…`, `build/luna-units.txt`: **the same places
xmake writes**, so the prefix discovery (a `lib/luna/` up to three levels
above the executable) is untouched and tests keep using `./luna`.

- Both paths write the same files with the same bytes (that is what
  Parity checks), so running one after the other is idempotent. They are
  never run at the same time.
- The gen 0 data (`lib/luna/host`, `lib/luna/targets`, `lib/clang`,
  `vendor/`) is written by `gen0`/`bundle`, never by `build.lua`, and
  `build.lua` never deletes under `lib/luna/` besides the trees it
  installs.
- Another place is always possible: `luna build -o build/x` installs the
  same tree there (parity and bootstrap use it). Such a tree is not a
  prefix: a `lib/luna/` there would shadow the real one (it holds no
  targets), so the tasks that use `-o` keep only `luna` from it.
- Several targets (`luna build -t linux/arm64 -o build/luals`): the
  script builds **LuaLS only** for a target that is not the host (luna
  itself exists only for the host), one directory per target. This
  replaces `xmake luals <arch>` (`luna build -t linux/arm64 -t linux/rv64
  -o build/luals`, after `luna task bundle -- aarch64`).

## Tasks that replace xmake's and just's

| Was | Now | What it runs |
|---|---|---|
| `xmake` / `just build` | `luna build` (after `luna task prepare`) | prepare, `luna build`: the site is not part of it |
| `xmake tour` / `just tour` | `luna task tour` | the documentation site; `luna task all` is both (test-selection.md) |
| `xmake bundle <a>` / `just bundle` | `luna task bundle -- <a>` | docker: `target.sh <a>` |
| (implicit gen 0 of `xmake`) | `luna task gen0` | docker: `build.sh` |
| `xmake luals <a>` | `luna build -t linux/<a> -o build/luals` | LuaLS only |
| `xmake smoke …` / `just test …` | `luna task smoke -- …` | tests/run.lua |
| `just test-changed [ref]` | `luna task smoke -- --changed [ref]` | |
| `just std yaml html` | `luna task smoke -- std:yaml,html` | |
| `just cross yaml` | `luna task smoke -- cross:yaml` | |
| `just file f.lua` | `luna test f.lua` | |
| `just test-all` | `luna task smoke -- all` | |
| `xmake bootstrap` / `just bootstrap` | `luna task bootstrap` | below |
| `just check` | `luna task check` | fmt, lint, `smoke -- all`, `bootstrap` |
| `just clean-tests` | `luna task clean` | `rm build/tests` |
| (not before) | `luna task parity` | below |
| `LUNA_JOBS=N` | `LUNA_JOBS=N luna task gen0` (container); `build.jobs` is luna's own `-j` | |

`scripts/tasks/*.lua` are short (< 80 lines each) and share
`scripts/lib/{docker,alpine,lock,run}.lua`. A task script has the root as
its directory and finds `./luna` or `$LUNA` (the one running it is
`env.executable()`).

### `prepare`

1. Parse `scripts/deps.lock` (`scripts/lib/lock.lua`: the same TOML
   subset, one parser for xmake and luna: it can simply be `@std.toml`
   in the luna path and a 30-line reader in xmake's).
2. For each dependency not stamped (`build/deps/<name>.stamp` holds the
   whole install spec, as now): download into `.downloads/deps/`, check
   the sha256, extract `files`/`overlay` to `dest`.
3. Generate, each only when the stamp of its inputs changed:
   `unicode` (`tables.h`), `cldr` (`plural.lua`), `mimedb` (`mimedb.h`),
   `psl` (`psl.h`), `lpeg` (`re_lua.h`), `tzdata` (`tzdata.h`: `luna cc`
   builds `zic`, run on the fetched tzdata, as `tzdata.lua` does with gen
   0's compiler). The generators are the shared pure modules; the task
   only reads and writes the files.

### `bootstrap`

```
gen 1 = ./luna                              (built by xmake or by `luna build`)
gen 2 = ./luna build -o build/bootstrap/gen2     (keep only luna)
gen 3 = gen2 build -o build/bootstrap/gen3       (keep only luna)
assert sha256(gen2) == sha256(gen3)
LUNA=gen3 luna task smoke -- quick
```

`build.lua` is the only description of the compile, so the hand-written
loop of `xmake bootstrap` (groups, flags, one `cc -c` per directory) is
not repeated. Each generation uses its own cache directory
(`LUNA_CACHE_DIR`), because the object keys hold the compiler. The same
fixed point as today; `xmake bootstrap` stays for the xmake path.

## The tests

`tests/run.sh` (269 lines of sh: selection merging, the `affected`
map, logs, timing) is ported to `tests/run.lua`, same interface: suites
`compiler tools run test watch build project luals lint fmt lsp doc std
cross`, `suite:item,item`, profiles `quick` (default) and `all`,
`--changed [ref]`, `--list`, `-n`, `-v`, `LUNA=<path>`, logs in
`build/tests/logs/<suite>.log`, the same summary. Reasons: a task never
runs a shell, one driver instead of two (xmake's `smoke` and `bootstrap`
and the Justfile call `./luna run tests/run.lua` too and `tests/run.sh` is
deleted), and the `affected` table becomes data one test can check.

- A suite is still `sh tests/<suite>/run.sh` (spawned by the driver). The
  scripts keep their `env -i`: **the rule that luna runs with an empty
  environment is theirs, and does not change.** The driver itself passes
  only `LUNA`, `LUNA_TEST_TARGETS` and `LUNA_TEST_CACHE`. Porting those
  scripts, one suite at a time, is later and optional.
- `--changed` asks git (`git diff --name-only`, `git ls-files --others`).
- `tests/README.md` and the Justfile's comment are updated; `tests/run.sh`
  is gone.

## Consequences of a root `Luna.toml`

The repository root has had no `Luna.toml` on purpose. Now it has one,
and:

| Command at the root | Before | After |
|---|---|---|
| `luna test` | every `test_*.lua`/`*_test.lua` it finds | the same files (`[test] paths = tests, src`); chunknames root-relative; nested fixtures with their own `Luna.toml` stay roots of their own |
| `luna fmt`, `luna lint` | E0904/E0612 without paths | the project, minus `exclude`; tests/fmt/repo_test.lua checks that the same set is formatted |
| `luna build` | no entry: error | runs `build.lua`; `entry = false` |
| `luna run` | needs a file | E1110 without a file (`luna run file.lua` unchanged) |
| `luna doc` | E0715 | documents `src/` (not used; the site is the tour's) |
| `luna init`, `luna task` | outside a project | `luna task` lists the tasks above |

Gotchas and tests that change:

- AGENTS.md: "The repo root has no `Luna.toml` on purpose…" and "`luna
  fmt` and `luna lint` without paths … the repo root has no
  `Luna.toml`" are rewritten; "Build & commands" gets the table above;
  the repository layout gets `build.lua`, `Luna.toml`, `scripts/tasks/`,
  `scripts/lib/`, `tests/run.lua`; the xmake/gen 0 gotchas stay (xmake is
  still the first path).
- Tests that use the repo root as "a directory without a project" break
  (found by grep: `tests/fmt/repo_test.lua`, `fmt_test.lua`,
  `lint_test.lua`, `doc/arguments_test.lua`, `doctest_test.lua`,
  `run/run.sh`, `project/build.sh`, `build/unit/resolve_test.lua`,
  `project/unit/task_test.lua`): each moves its "no project" case to a
  temporary directory. Step 2 does exactly this, before anything else.
- The `.luarc.json` and `.gitignore` stay; `.luna/` is added to
  `.gitignore` (the editor's copy of what `build.lua` generated: here
  only `units.txt`).
- Fixtures that fail on purpose keep names that do not match the test
  patterns (no change); `[test] paths` includes `tests`, so `tests/*/fixtures`
  with their own `Luna.toml` are not entered by the root's `luna test`
  (verify in step 2; if they are, `[test] exclude` or the discovery
  rule "a nested `Luna.toml` ends the walk" is a gap).

## Parity (the two paths agree)

`luna task parity`, run by `check` and by hand when `xmake.lua`,
`build.lua` or `scripts/` change:

1. **Units.** `build/luna-units.txt` (one line per translation unit:
   file, sorted defines, sorted includes, extra flags, written by
   `build.lua`) against the same lines made from xmake's
   `compile_commands.json` (written at the root by xmake). A file added to
   one path only, or a changed define, shows as a diff. This is the
   check that catches drift cheaply.
2. **Trees.** `luna build -o build/parity` against the root after xmake:
   `lib/luna/runtime`, `std`, `doc`, `tools/luals` file by file (names and
   sha256). The generators are shared code, so equal.
3. **Embedded table.** `embedded_lua.c` of both (same module list, same
   bytes): `embed_lua` is shared; the test compares the generated file.
4. **Behavior.** `luna task smoke -- quick` with the binary of each path
   (`LUNA=`); the `quick` profile passes with both.
5. **Fixed point (goal, not yet a gate).** gen 2 of `xmake bootstrap` and
   gen 2 of `luna task bootstrap` byte-equal. It needs identical compile
   commands (`-O2`, the same defines; `-fdebug-compilation-dir`,
   `-ffile-prefix-map` that `luna build` adds and the xmake bootstrap does
   not). A spike in step 7 decides whether `xmake bootstrap` adopts those
   flags (then equal) or the check stays at 1–4 plus
   gen 2 == gen 3 on each path.

## Gaps found in `@std.build` (dependencies, not designs)

1. **The object cache key must be the compiler's, not luna's file.**
   Decision 17 keys objects with the luna executable; rebuilding luna with
   luna would recompile all ~400 files every time (xmake does not, its
   compiler is gen 0). Needed: key on the backend's identity (LLVM tag +
   `alpine.lock` sum + `libluna_backend.a` stamp), which a frontend-only
   change leaves alone.
2. **Fast hits for third-party code.** `build.cc` preprocesses every
   source to know it is unchanged. An option (`stable = true` for a
   `deps/` source) keyed on the file's and its include dirs' content hash
   would skip it. Measure first (step 5).
3. **Installing a tree.** `build.install` of ~1,500 files (the std mirror
   with its `deps/`) and removal of files a previous run installed and this
   one no longer does (xmake's `mirror` deletes leftovers); a call that
   installs a directory by glob would also do. No rewrite when the content
   is equal (keeps mtimes, keeps the cache key of the runtime stable).
4. **Linking prebuilt archives.** `build.executable` takes library *names*
   (decision 23: no `-L`, no paths). Needed: `libdirs` (project-relative,
   read-checked, inputs) or archives by project path, for
   `lib/luna/host/<triple>/libluna_backend.a`, `libstdc++.a`, `libunwind`.
5. **A source written by the script.** `build.cc` of `build.out/embedded_lua.c`
   (a file made by `build.file`); decision 17 reads sources from the root.
6. **Flags**: `-w` (third-party), `-Wno-parentheses-equality` and
   `-static` pass the allow-list; `-O2` equal to the bootstrap's (what
   `speed` adds); to be confirmed in step 5.
7. **Parallel compiles.** `build.jobs` exists; confirm `build.cc` runs its
   sources that many at a time (a cold build is ~400 C files plus LuaLS's
   C++; serial would be hours).
8. **Host tools.** Not needed: `zic` and the generators run in the task
   `prepare`, not in the sandbox (this is a reason for principle 2).

## Migration order

Each step ends green with `luna task smoke -- quick` (or the suites named)
and without touching what xmake does.

1. **Shared modules.** Move the algorithms of `scripts/xmake/{embed_lua,
   unicode,cldr,mimedb,psl,lpeg,tzdata,std_build,deps}.lua` and the lock
   parsers into `scripts/lib/*.lua` (pure, arguments in, text out); the
   xmake scripts become callers. Verify: `xmake` is a no-op or produces
   identical generated files; `xmake bootstrap` still reaches the fixed
   point.
2. **Root `Luna.toml` without a build script** (`script = false` for now,
   `entry = false`) and the tasks `smoke`, `fmt`, `lint`, `units`,
   `clean`; `tests/run.lua` replaces `tests/run.sh`; fix the tests that
   used the root as "no project"; xmake's smoke and the Justfile call the
   Lua driver. Verify: `luna task smoke -- all` equals the old `xmake
   smoke`; `luna fmt --check`, `luna lint` clean.
3. **`gen0`, `bundle`, `prepare`** as tasks (`docker.lua`, deps and
   generators). Verify: in a fresh clone with a luna binary,
   `luna task gen0 && luna task prepare` leave the tree xmake leaves (diff
   of the ignored files and `lib/`).
4. **`build.lua`, part 1: the runtime and std mirrors, the doc assets, the
   embedded table** (no C yet). Verify: `luna build -o build/parity` equals
   what xmake installs (`parity` check 2 and 3).
5. **`build.lua`, part 2: compile and link luna** with the gaps 1–7 closed
   or worked around (measure the cold build, the one-file rebuild and the
   no-op). Verify: `LUNA=<luna-built> luna task smoke -- quick`; `parity`
   check 1.
6. **LuaLS in `build.lua`**, then `tour`. Verify: tests/luals, tests/doc,
   `luna --tour`; cross `luna build -t linux/arm64 -o build/luals`.
7. **`bootstrap`, `parity`, `check`.** Verify: gen 2 == gen 3 on the luna
   path; the byte spike of Parity 5. Then AGENTS.md, tests/README.md and
   the Justfile are updated, and the roadmap line is ticked.

## Testing strategy

- `tests/run.lua`: a unit test of the selection (merging, items,
  profiles) and of the `affected` table against the old script's
  answers for a list of paths (captured once from `run.sh -n --changed`,
  then run.sh is deleted).
- Shared generators: the tests that exist for the tables keep passing
  (`tests/std/utf8_test.lua`, `datetime`, `i18n`, `mime`, `peg`, `http`);
  one test per generator that runs it on a tiny fixture.
- `prepare`: a local `file://` lock (a fixture archive and its sha256)
  fetches, rejects a wrong hash, skips with a current stamp.
- `build.lua`: the repository's own run is the test; plus
  tests/project/build.sh style reproducibility (the same `luna` bytes from
  two copies at different paths) once it compiles luna.
- Always with `env -i` where the suites already do; the tasks themselves
  run with the user's environment (`docker` needs `HOME` and `PATH`).

## Boundaries

- Always: `xmake` and `just` keep working until a decision here is
  reversed; `parity` is green before a commit that touches the build;
  tests run with the empty environment; one description of each algorithm.
- Ask first: removing `xmake.lua`'s host half; a prebuilt gen 0 download;
  `build.lua` getting `run:` or `net` permission; touching the Dockerfile.
- Never: `build.lua` writing the tree; a task as a shell string; luna
  calling a compiler or tool of the host (docker and git are the only
  host programs, and only from tasks).

## Decisions

1. Keep xmake as a second, independent path (user's request:
   reproducibility); the luna path is the daily one once it exists.
2. Fetching and generating are the task `prepare`, not `build.lua`: the
   sandbox cannot write the tree and the tree must hold the files (editors,
   mirrors, `#embed` paths relative to the C file).
3. Generators and parsers are shared pure modules, called by both paths:
   rewriting once is cheaper than keeping two copies equal.
4. gen 0 and the bundles stay in the container (the only place Alpine's
   static LLVM is), started by tasks; the host needs docker, not xmake.
   `xmake.lua`'s container half remains gen 0's definition.
5. `output = "."`: the luna path installs where xmake does and where the
   prefix discovery looks, instead of a second prefix that would need the
   host bundle and the targets copied (hundreds of MB, no links allowed).
6. LuaLS is part of `build.lua` (a function of the tree and the compiler),
   built for `build.target`, so cross LuaLS is `luna build -t …`; the
   tour is a task (it needs the installed result).
7. The test driver is ported to Lua, the suites' scripts are not: the
   driver has the logic, the scripts are straight lines that already run
   luna with an empty environment.
8. The bootstrap is `luna build` applied three times: the compile is
   described once, in `build.lua`.
9. A root `Luna.toml` has `entry = false`, so `luna run` without a file
   says E1110 and `luna test` keeps finding every test file.
10. No hyphens in task names: `smoke -- --changed`, `bundle -- aarch64`.

11. In the repository `luna build` creates everything needed in `build/`,
    `lib/` and `./luna`: the layout xmake makes (prefix discovery is
    untouched).
12. Bootstrap is byte-exact like GCC's three-stage compare, on the luna
    path: `luna task bootstrap`, gen 2 == gen 3 byte for byte, is a hard
    gate. Across the two paths (xmake and luna) the check is functional
    parity (`luna task parity`: the same translation units, the same
    installed `lib/luna` trees, the same quick tests); byte-equal across
    paths is a goal, not a gate (answers open question 2).
13. No prebuilt gen 0: `luna task gen0` (docker) stays the way to get the
    first compiler and host bundle; xmake stays as the independent,
    reproducible path and is updated only when needed (open question 1:
    docker stays the only way).
14. Third-party preprocessing on reruns is measured; it is optimised
    (gap 2) only if a no-op `luna build` is slow (more than a few
    seconds). A no-op build does not run the script at all.
15. `luna test` skips directories that have their own `Luna.toml` (a
    subproject is another project, Cargo's rule), in every project and not
    only here (answers open question 4; recorded in luna-test.md).
16. `sh` stays as the host dependency of the suites' scripts for now; the
    driver `tests/run.sh` becomes Lua (`tests/run.lua`, same interface) so
    that tasks can run it (answers open question 5).
17. The developer commands are tasks of the root `Luna.toml` (`fmt`,
    `lint`, `test`, `smoke`, `check`, `bootstrap`, `parity`, `gen0`,
    `bundle`, `luals`, `tour`, `prepare`, ...) with this repository's paths
    and excludes. No hyphens in task names, keys or flags.
18. Gap 3 is solved without a new permission: `build.install` also takes a
    file of the project (a read, with the sandbox's rules and an input of
    the script), and the driver, which writes the installs, skips a file
    whose content is equal and removes only files that an earlier run of
    the same project installed in the same directory and this one does
    not (a manifest in luna's cache): a script cannot make luna delete
    what luna did not install.

19. The luna path's generators and parsers are plain Lua modules in
    `scripts/lib/` (`gen/<table>.lua`, `deps.lua`, `embed_lua.lua`,
    `std_conf.lua`, `luals_units.lua`) and the xmake scripts stay as they are:
    xmake's Lua cannot load a plain module (no `loadfile`, and `import`
    exports only global functions), and the second description is meant to be
    independent. They are ports that must give the same bytes, and
    `luna task parity` and `tests/build/unit/gen_test.lua` compare them with
    the files xmake wrote (a drift shows at once). This replaces Principle
    3's "xmake's scripts are thin callers", which would have made the two
    paths one.
20. `.tar.bz2` is unpacked in Lua (`scripts/lib/bzip2.lua`, CRC-checked, about
    a minute for Mbed TLS's 68 MB): `@std.compress` has no bzip2 and two
    archives of the lock need it. Nothing of the host unpacks anything.
21. `[build] output = "."` is allowed (the project's own directory) so the
    repository installs where xmake does; other paths stay relative and
    inside.
22. `build.lua` returns at once in `debug` mode: `luna run` and `luna test`
    build in debug and have no use for a luna, so working in the repository
    never starts the build.
23. The compiler's identity in an object's key is Clang's version line
    (`luna cc --version`), with the bundle's files and the preprocessed text;
    where luna is installed and where the project is are made neutral in the
    key. A change of `src/backend` without a new LLVM tag does not change the
    key: clear luna's cache then.

## Open questions (answered: 1 by decision 13, 2 by 12, 4 by 15, 5 by 16)

1. A prebuilt gen 0 (host bundle) released with a pinned sha256 would
   remove docker for everyone but the maintainers. Worth the hosting and
   the trust (a 510 MB binary blob in the build's root of trust), or does
   docker stay the only way, as Zig-style bootstraps do?
2. Does the byte comparison of gen 2 across the two paths matter, or is
   "tables and trees equal, both pass `quick`, each reaches its own fixed
   point" enough? The first forces xmake's bootstrap to adopt luna's
   reproducibility flags.
3. `build.lua` rerun cost after a one-line change (Caching): if
   preprocessing 400 files is slow, is gap 2 (`stable`) acceptable in
   `@std.build`, or should third-party objects be one cached archive per
   module, built once by `prepare`?
4. Should `luna test` at the root skip directories that have their own
   `Luna.toml` (a nested project is not part of the parent's tests)? It
   is the rule Cargo uses and the fixtures need; if discovery does not do
   it today, it is a small change to luna test, not to this repository.
5. Is `sh` for the suites' scripts acceptable as the last host dependency
   of the tests (besides `git`, `docker` and qemu for cross), or is
   porting them (one suite at a time) part of "must not depend on …"?
