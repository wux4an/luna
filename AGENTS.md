# Luna — Agent Guide

**Luna** is a Lua 5.1 runtime and toolchain shipped as **one static binary**.
`luna run` executes Lua scripts; `luna build` turns a Lua program into a
standalone static executable for any supported target. The binary embeds
everything it needs — Lua VM, standard library and a full C/C++ compiler
(Clang + LLVM + LLD) — and never calls tools installed on the host. Its
only companion program, LuaLS (for lint, fmt, lsp and doc), is compiled
by luna itself from pinned sources and installed beside it.

Status: **pre-alpha**. The compiler backend, `luna run`, `luna build`
(Linux targets), `luna test`, `luna init`, projects (`Luna.toml`) and
self-hosting work; the rest of the product surface below is specified but
not implemented.

Deep dive on the compiler: [`internals/compiler.md`](internals/compiler.md). Read it
before touching `src/backend/`, `scripts/` or the build. Feature specs live
in [`internals/specs/`](internals/specs/) (e.g. [`luna-build.md`](internals/specs/luna-build.md));
implementation plans and task lists in `tasks/`; the order of the work
in [`tasks/roadmap.md`](tasks/roadmap.md).

---

## Current state vs. spec

| Area | State |
|---|---|
| `luna cc` / `luna c++` (full Clang driver, embedded LLD) | ✅ done |
| Drop-in tools: `luna ar`, `ranlib`, `objcopy`, `strip`, `nm`, `readelf` | ✅ done |
| compiler-rt: UBSan, coverage, profiling, safe-stack (static) | ✅ done |
| Target bundles: `x86_64`/`aarch64`/`riscv64`-linux-musl | ✅ done |
| Self-hosting (`xmake bootstrap`, gen 2 == gen 3) | ✅ done |
| `luna run [file]` (project entry without a file), `--watch` | ✅ done |
| `luna build` (Lua modules, `-O`, repeatable `--target` linux/amd64·arm64·rv64) | ✅ done |
| Projects: `Luna.toml`, root discovery, root-relative chunknames | ✅ done |
| `luna build` project mode, several targets, reproducible, build report (phases with a live line, a plain summary, `build.summary`) | ✅ done |
| `luna init` (safe, ready to run/test/build, native `git init`) | ✅ done |
| `@std` in `luna run` and in binaries (Lua and native, only what is used) | ✅ done |
| `@std.cc` (`luna run` only), `@std.test`, `@std.json`, `@std.embed`, `@std.toml` | ✅ done |
| `@std.path`, `@std.fs` (replaces `io`), `@std.env`, `@std.time`, `@std.process` | ✅ done |
| One error convention for every `@std` module (`nil, message, code`) | ✅ done |
| `@std` round 1: `bit`, `int64`, `bytes`, `encoding`, `hash`, `utf8`, `random`, `uuid`, `crypto`, `password` | ✅ done |
| `@std` round 2: `text`, `fmt`, `semver`, `mime`, `shlex`, `ini`, `csv`, `dotenv`, `html`, `template`, `yaml`, `xml`, `markdown`; JSONC/JSON Lines/int64 in `json`; `toml.encode` | ✅ done |
| `@std` round 3: `tablex`, `iter`, `collections`, `class`, `schema`, `math`, `pattern`, `serialize`, `datetime`, `peg`, `regex`, `signal`, `tty`, `color`, `log`, `cli`, `bench`; `@std.test` additions | ✅ done |
| `luna test` (project mode, `--filter`, `-j`, `--timeout`, failure summary, `--watch`, `--update-snapshots`, `--bench`) | ✅ done |
| LuaLS 3.19.2 compiled by luna (`luna cc`/`c++`, every Linux target, cross), installed in `lib/luna/tools/luals/` with `@std` as its library; `luna.cmd.lib.luals` | ✅ done |
| Error codes for everything luna prints (E/W/L, rustc's layout, `internals/errors.md`), `luna --explain`; `luna --explain` drawn on the terminal | ✅ done |
| `luna lint` (LuaLS + luna's lints, Clippy's groups, `[lint]`, `--fix`, cache) and the middleware (`luna build` refuses error-level lints; failing `run`/`test` explained) | ✅ done |
| `luna fmt` (EmmyLuaCodeStyle inside LuaLS, one process, to a fixed point; `[fmt]` for any option; `--check`, `-`; `.editorconfig`; sorted requires) | ✅ done |
| `luna lsp` (LuaLS behind luna: lint's codes and levels live, fmt's formatting, `--fix` as quick fixes, `Luna.toml` followed; `@std.template` files; docs/start/editors.md) | ✅ done |
| `luna doc` (a static site on LuaLS's model: search, guides, sources, Markdown and `llms.txt`; the terminal; doctests in `luna test`, `--check`, `--fix`; the `doc` lints, `--annotate`; Topics, re-exports, inventories; `--serve`, `--coverage`; `luna --tour` serves luna's whole documentation, built by `xmake tour` / `luna task tour` into `lib/luna/docs/`) | ✅ done |
| `luna graph` (the module viewer: the tree of literal requires from bytecode, `--format grouped\|dot\|json\|svg\|treemap`, `--layout down\|right\|radial`, `--style box\|dot`, `--std`, `--deps`, `--sizes`, `--focus`, `--depth`; luna draws the SVG itself; a "Module graph" page in luna doc's site; codes E15xx; guide docs/guides/graph.md) | ✅ done |
| `luna task` (`[tasks]` in `Luna.toml`: `script`, `luna`, `depends`, `env`; several names, `--dry-run`, `-- args`; `luna init` writes `check`) | ✅ done |
| `build.lua` (Cargo's `build.rs`: `@std.build` generates modules and files, compiles C with luna's compiler, runs tools, downloads sources checked by sha256, installs; a sandbox with Deno's permissions; reruns only when what it read changed; before `luna build`, `run` and `test`; `[build] entry = false`) | ✅ done |
| `luna add`, `luna tidy`, `Luna.lock`, `[dependencies]` (git libraries Go style, a dependency's `build.lua` with C modules per target; run/test/build/lint/lsp/doc find them; `.luna/deps/`; `--offline`) | ✅ done |
| The backend from Alpine's packages and LLVM's sources, compiled by luna (`luna task backend`, no docker; release-pipeline.md phase 2) | ✅ done |
| luna cross-compiles luna: `luna build -t linux/arm64\|rv64` (`luna task dist`); CI tests the arm64 luna natively and the rv64 one under qemu (phase 3) | ✅ done |
| Project templates | ❌ spec below |
| `@std` round 4 base: `async` (tasks, groups, scopes, channels, select, threads; waits through pcall/coroutines; `time.sleep`, `process`, `fs.watch`, `tty`, signals wait through it) | ✅ done |
| `@std` round 4: `net` (TCP, Unix streams and datagrams, UDP and multicast, DNS on core threads, IP/CIDR, interfaces), `url` (WHATWG URL Standard), `tls` (Mbed TLS 4.1 in crypto's core), `compress` (zlib, brotli, zstd) | ✅ done |
| `@std` round 4: `http` (`.server`, `.client`, `.middleware`, `.acme`, `.jar`; HTTP/1.1 over llhttp, HTTP/2 over nghttp2, WebSocket, SSE, workers, ACME) | ✅ done |
| `@std` round 4: `archive` (`.tar`, `.zip`: read, write, extraction that hostile archives cannot escape) | ✅ done |
| `@std` round 4: `sqlite` (SQLite 3.54.0, synchronous: safe defaults, values by rule, transactions that cannot stay open, Lua functions, backup, an untrusted mode) | ✅ done |
| `@std` round 4: `sql` (an ORM over a driver contract: tables, chained queries, relations in batches, a pool with one writer, transactions, migrations inside the program, `sync`/`diff` with SQLite's rebuild, a CLI command, logs; row types for LuaLS) | ✅ done |
| `@std.i18n` (catalogs, locale, CLDR plurals, `i18n.check`), @std.cli and luna in es, pt, fr, it, ro, ca (`LUNA_LANG`) | ✅ done |
| `@std.sandbox` (Lua states with limits: instructions, timeout, interrupt, memory; values copied; `require` limited; tasks pumped from outside; the base of the REPL) | ✅ done |
| `luna -e`, `luna -`, `luna run -` (code without a file, the runtime of `luna run <file>`) | ✅ done |
| `luna repl` on a pipe (entries line by line, results as the terminal shows them, session locals, `_`, tasks waited, errors with their code; exit 0, or 1 when the last entry failed) | ✅ done |
| `luna repl` on a terminal: its own line editor on `@std.tty` (colours as you type, brackets, several lines, Emacs keys, history by prefix and Ctrl-R, bracketed paste, resize, tasks run while typing, Ctrl-C stops an entry), history file (`$XDG_STATE_HOME/luna/history`) | ✅ done |
| The REPL's completion (Tab: names, fields, `require` strings; a menu with kind and summary; signature hints; from luna doc's model, built in a child process), its commands (`:help :doc :load :reload :reset :clear :quit`), projects (`luna run`'s modules, deps mirror, `build.lua`), the plaque welcome with the moon's phase and the goodbye, `luna repl -q`, a second Ctrl-C that ends a call stuck in C (`@std.signal`'s `escalate`); docs/guides/repl.md | ✅ done |
| Symbiosis: `luna bridge init`/`serve [--dev] [--detach]`/`add`/`bundle`, the SDK (`luna/init.lua`, core Lua over named pipes), `@std.bridge` (luna-side code calls the engine), bridge packages (`luna bridge add`, `luna.use`; LÖVE's and Cuberite's live in their own repositories), `fs.mkfifo`/`fs.fifo`; guide docs/guides/bridge.md (internals/specs/luna-bridge.md, tasks/bridge/) | ✅ done |
| Rounds 5 (GUI) and 6 (proposals) of the standard library (tasks/std-maps.md) | ❌ beta (tasks/roadmap.md) |
| Windows (`x86_64-windows-gnu`) and macOS (`aarch64`/`x86_64-apple-darwin`) targets: `luna build -t windows/amd64\|macos/arm64\|macos/amd64`, bundles by `luna task bundle -- <triple>`, @std per system in internals/specs/release-pipeline.md | ✅ done (all of @std on Linux, macOS and Windows; what a system cannot do is a named skip in `tests/std/skips.txt`) |
| luna running on macOS (arm64, amd64): LLVM and Clang compiled from the pinned sources for darwin by luna (`luna task backend -- macos/arm64`), libc++ in the macOS bundles, kqueue under @std.async/net, LuaLS with stand-ins for CoreServices and the Objective-C runtime, @std.sandbox and the bridge; `luna task dist -- macos/arm64` in CI (`dist-macos`, `quick-macos`) | ✅ runs, builds for macOS and Linux, lint/fmt/lsp/doc |
| luna running on Windows (x86_64-windows-gnu): the backend, libc++ (with libunwind's SEH) and LuaLS compiled from the pinned sources by luna, a platform layer (async poller over handles, CreateProcess, console API, UTF-8 manifest), `luna task dist -- windows/amd64` in CI (`dist-windows`, `quick-windows`, `std-windows`) | ✅ runs, builds for Windows and Linux, compiles C and C++, lint/fmt/lsp/doc; `@std.net` over Winsock (and tls, http, sql over it), dependencies (`luna add`/`tidy`, the mirror) and the bridge work (phase 5b stage 4); no module is `E0413` there |
| LuaLS on macOS and Windows (phase 5b, stage 3): the `lint`, `fmt`, `lsp` and `doc` suites gate `quick-macos` (both runners) and `quick-windows`; `run`, `test` and `tools` gate on both; the bridge's end-to-end suite gates on macOS and runs on Windows (internals/specs/release-pipeline.md) | ✅ done (stage 4: the bridge's suite, the deps suite and every `tests/std` file gate on Windows too) |
| Wasm target | ❌ planned |
| CI | ❌ intentionally none before a stable V1 |

---

## Build & commands

Host requirements: **xmake** (or any luna, for the luna path). Nothing else —
no system compiler is used for Luna itself, and no docker: gen 0 is the seed
(a release, pinned by sha256 in `scripts/seed.lock`) plus the backend `luna task backend`
makes. Docker stays as the from-nothing check (`xmake f --gen0=docker`,
`luna task gen0 -- --docker`; weekly in CI). `just` is an optional front door
(`Justfile`: `just` lists the recipes).

| Command | Action |
|---|---|
| `luna task prepare` | Fetch `scripts/deps.lock` into the tree and generate the tables (Unicode, CLDR, mime-db, PSL, LPeg, tzdata); stamps skip what is current |
| `luna build` (in the repo) | Compile luna, the runtime/std/doc mirrors and LuaLS (`build.lua`) into `./luna`, `lib/` and `build/`, the layout xmake makes. Needs gen 0 (`luna task gen0`, or xmake) |
| `luna task tour` / `all` | luna's documentation site (`lib/luna/docs`); `all` = prepare, compile, tour. `xmake` does not build the site (minutes after any @std change): `xmake tour` does, and the tests that need it are skipped, with the reason, until it is current |
| `luna task backend -- <arch>` / `dist -- <arch>` | The backend (`lib/luna/host/<triple>/`) from Alpine's packages and LLVM's sources, compiled by the luna that runs it, no docker (`scripts/lib/backend.lua`, pins in `scripts/backend.lock`); `dist`: luna cross-compiled for that architecture into `dist/<arch>` (backend, `luna build -t`, the arch-neutral trees) |
| `luna task seed` | Download the seed of `scripts/seed.lock` for this machine (a release, checked by sha256) and unpack it into `build/seed/` |
| `luna task gen0` / `bundle -- <arch>` / `luals -- <arch>` | gen 0 = the seed + `luna task backend`: `build/gen0/{luna,clang,clang++}`, the seed's target bundles and Clang files in `lib/`, the backend (no docker); `gen0 -- --docker` builds it from nothing in the container (then `build/gen0.stamp`); a target bundle in docker; LuaLS for another target |
| `luna task smoke -- [selection]` | The tests (`tests/run.lua`, Lua). **With no argument: only the tests the working tree's changes reach** (what each test used when it last ran, `build/tests/reach/`; `--why` says which and why, `--changed <ref>` since a ref). A selection runs what it names (`std:yaml build`; suites `compiler tools run test watch build project deps luals lint fmt lsp doc repl bridge std cross`); profiles `quick` and `all` only when asked for. `-n`, `-v`, `--list`; see tests/README.md |
| `luna task fmt` / `lint` / `units` / `test` / `clean` | `luna fmt --check`, `luna lint src/std`, luna's unit tests, every test file, delete the tests' cache |
| `luna task bootstrap` | Self-hosting on the luna path: gen 1 -> 2 -> 3 with `luna build`, **gen 2 == gen 3 byte for byte (a hard gate)**, then `quick` with gen 3 |
| `luna task parity` | After `xmake`: the xmake path and the luna path agree (translation units, embedded table, installed trees, `quick` with both) |
| `luna task check` | A checkpoint: fmt, lint, the documentation site, every suite, bootstrap |
| `xmake` | Build `./luna` the independent way (gen 0 from the seed if missing, with xmake's own downloader; `xmake f --gen0=docker` makes it in docker instead), without the documentation site (`xmake tour`) |
| `xmake smoke [selection]` | The same driver, `tests/run.lua` (no selection: the tests the changes reach) |
| `just std <m>…`, `just test`, `just check` | One module's tests and binaries; the tests the changes reach; every suite + bootstrap |
| `luna test [paths]` | Run `@std.test` files (`test_*.lua`, `*_test.lua`); from the root it runs Luna's own unit tests (a directory with its own `Luna.toml` is another project and is skipped) |
| `xmake bootstrap` | Rebuild luna with itself the xmake way: gen 1 → 2 → 3, assert gen 2 == gen 3, then the `quick` tests with gen 3 |
| `xmake bundle <arch>` | Install target bundle `<arch>-unknown-linux-musl` in docker (the seed already carries them) |
| `xmake luals <arch>` | Compile LuaLS for another target into `build/luals/<triple>/` (the host's is built and installed by `xmake`) |
| `LUNA_JOBS=N xmake` | Parallelism of the backend and of the container (default 2) |

Two paths build luna and each is the check of the other (internals/specs/repo-build.md):
**xmake** (the seed, downloaded by xmake itself, then luna by xmake) and **luna** (`luna build` with an existing luna
and gen 0). Docker's gen 0 is a third way, the check that nothing descends from the seed alone: a weekly workflow
(`.github/workflows/gen0-docker.yml`) builds luna from docker's gen 0 and from the seed and compares gen 2 of both. A change to the build is made in both (`xmake.lua`, `scripts/xmake/` and
`build.lua`, `scripts/lib/`, `scripts/tasks/`) and `luna task parity` proves they agree.

While working, run `luna task smoke` (no arguments): it runs the tests the working tree's changes
reach and nothing else (`--why` shows the choice; `just std <module>` for one module). `quick`, `all`
and the bootstrap are for the **end of a feature that touched C or the build** (the backend,
`src/runtime`, `src/core`, `xmake.lua`, `build.lua`, anything linked into luna), at a checkpoint
(`just check` does both): never after every edit, they load the machine for 15 minutes or more.
`luna test` uses the cores it is allowed less one (taskset counts) and the driver runs it niced.

Tests run with an **empty environment** (`env -i`, no `PATH`) on purpose:
they prove luna uses nothing from the host. Keep it that way.

### Releases (internals/specs/release-pipeline.md, phase 4)

A release is a tag `v<version>` on a commit whose `ci` run is green. To cut one:

1. `Luna.toml`'s `version` is the release's; `scripts/releases.txt` names it (`0.1.0 Alba`); the notes are
   `docs/releases/<version>.md` (they become the release's body, with the checksums).
2. Push the commit to `pipeline` (or `moon`) and wait for `ci` to be green. The release refuses a commit without a
   green run (`plan` looks for it), and takes its `workspace` artifact for the tests' files.
3. Dry run: `gh workflow run release.yml --ref pipeline -f tag=v<version>-dryrun`. It does everything but
   publish (the tag is made locally in the job, so luna says `luna <version> <Name> (<sha>)`).
4. Push a **lightweight** tag (`git tag v<version> <commit>`, not `-a`): `luna`'s build reads tags as plain files
   and a loose annotated tag is invisible to it, so the build would say `creciente`. `release.yml` then builds
   luna from the tag (amd64 by xmake, arm64 and rv64 by `luna task dist`), packs
   `luna-<version>-linux-<arch>.tar.gz` (`luna` and `lib/` in one directory) and `SHA256SUMS`, verifies each
   tarball on a clean runner (sums, `luna version`, the quick suites; rv64 a reduced selection under qemu) and
   only then runs `gh release create`.
5. A tag push cannot read the caches of a branch (`tree-…`, `backend-objects-…`): the amd64 build starts from
   the green run's artifacts and compiles luna again (about half an hour), the backends of arm64 and rv64 too.
6. `scripts/seed.lock` records the release's asset URLs and sha256 (written after the release exists).
7. Since Lucero (0.2.0) a release has six archives: `luna-<version>-linux-{amd64,arm64,rv64}.tar.gz`,
   `luna-<version>-macos-{arm64,amd64}.tar.gz`, `luna-<version>-windows-amd64.zip`. `dist-host` cross-compiles the macOS and
   Windows lunas (350 minutes each: cold, they take about 2.5 hours; a dry run on a branch restores the branch's objects and
   takes minutes), `verify`, `verify-macos` and `verify-windows` check each system on a clean runner (the archive, the website's
   installers against the assets through `LUNA_INSTALL_BASE`, the gating suites) and `publish` needs them all. A verify job
   that fails on a known flake (macOS's lsp and bridge tests) is re-run with `gh run rerun <id> --failed`. The Windows zip
   holds one of each pair of names that differ only in case (internals/specs/release-pipeline.md, phase 6).

---

## Repository layout

```
src/cmd/                the command line, and nothing about it elsewhere (internals/specs/luna-cli.md):
  main.c                process entry (includes build/gen/luna_build.h: version, commit): backend first, the `luna run <file>` fast path, then the app
  cmd.lua               the app (luna.cmd): an @std.cli app of the commands below, the drop-in tools
  <command>/<command>.lua  a command (run, build, test, init): its cli.command and what it does
  <command>/*.lua       its pipeline (build: targets, resolve, embed, runtime, codegen, jobs; and build.lua's
                        (internals/specs/build-script.md): script (the driver's side: rerun check, results), child
                        (the process that runs it), sandbox, permissions, inputs, results, inject, compile
                        (build.cc/archive/native/executable), tools (run/fetch/install);
                        test: discover, scan, child; run: watch, native; init: templates)
  run/run.c             runs a script in a Lua state of its own (fast path, luna.cmd.native.run_script)
  lib/                  what commands share: config (Luna.toml), paths, ui (errors), i18n (luna's translator),
                        luals (LuaLS), markdown + highlight (Markdown drawn on a terminal)
  diagnostics/          the registry of codes (codes.lua, codes/<range>.lua), render (rustc's layout,
                        short, json), classify + report (a program's errors), index (internals/errors.md)
  task/                 luna task: task (the cli.command), plan (order from depends), runner (a child per task)
  add/ tidy/ deps/      luna add, luna tidy and what they share (names, req, semver, resolve, lock, manifest, fetch, tree, git,
                        modules, sources, apply, project (.luna/deps/), scripts, scan)
  lint/                 luna lint: levels, engine (LuaLS -> luna's codes), fix, middleware
  explain/              `luna --explain <code|name>` (a flag of luna, not a command)
  tour/                 `luna --tour` (a flag too): serves lib/luna/docs/; build.lua makes that site (run by xmake)
  repl/                 luna repl: repl (the cli.command), loop (a pipe, and the terminal: entries, Ctrl-C and its escalation), commands (`:help :doc :load :reload :reset :clear :quit`),
                        project (the box's modules as `luna run` finds them, build.lua, deps), names (completion outside the box: context,
                        candidates, `require` strings, the documentation index built by a child), banner (the plaque, the moon, the goodbye),
                        session (a box with the agent: what an entry does from outside), agent (the code that runs inside the
                        box: entries, session locals, `_`, results inspected there, tasks waited, names read without calling,
                        what the code prints while the editor is on screen), complete (is the input whole, the `return` try,
                        the top-level locals rewrite, block depth, bracket match), show (results, errors in luna's style),
                        editor (the line editor: `Editor` is text and screen with no I/O, `editor.read` the loop on @std.tty),
                        history (the history file)
  bridge/               luna bridge: bridge (the cli.command group), scaffold (`init`), serve (the host's command, `add`), bundle (the scan and the build),
                        sdk/init.lua (the SDK `init` writes: core Lua, its wire copy in step with src/std/bridge/internal/wire.lua)
  graph/                luna graph: graph (the cli.command), model (the graph from resolve's edges, cycles, collapse, focus, depth: pure), sizes (bytecode and
                        object sizes, savings), tree (terminal tree and grouped view), dot (DOT and JSON), layout (layers, order, positions: pure),
                        svg, treemap, page (luna doc's "Module graph" page)
  llms/                 `luna --llms` (a flag too): the primer for AI agents (English text + the generated @std module list)
  fmt/                  luna fmt: style (the default, [fmt], .editorconfig), format (drives LuaLS), requires
  doc/                  luna doc: model (LuaLS's raw model, src/luals/doc.lua), comments, markdown, terminal, export,
                        html + site (site/: views, css, js), doctest + check, lints, uses, links, coverage, serve
  lsp/                  luna lsp: rpc (framing), proxy (the messages luna changes), workspace (Luna.toml,
                        settings), documents (open texts), format, templates (.lt); lsp.lua runs both ways
                        every src/cmd/**.lua is embedded as luna.cmd.<path> (<dir>/<dir>.lua -> luna.cmd.<dir>)
src/i18n/<lang>.lua     luna's translations (luna.i18n.<lang>): English (src/cmd/) -> text
src/runtime/            shared entry of `luna run` and built binaries (also compiled per target)
src/core/compiler.c     luna.internal: bytecode + require detection, sha256, root and loading helpers
                        (files and processes are @std.fs and @std.process)
src/core/embedded.h     table of embedded Lua modules (generated: build/gen/embedded_lua.c)
src/std/std.{c,h}       @std registry for `luna run` (natives + embedded Lua) and luaopen_std_* decls
src/std/errors.h        the error convention (nil, message, code), header-only
src/std/int64.h         @std.int64's C API (push, test, format), header-only, for any native module
src/std/glob.h          the glob matcher of @std.pattern, fs.glob and @std.embed, header-only
src/luals/              luna's files for LuaLS, installed in its luna/: plugin.lua (`std.x` requires,
                        luna's lints, templates through OnSetText), lint.lua (what they share),
                        diagnostics/<name>.lua, format.lua (luna fmt), doc.lua (luna doc's export script)
src/std/build/build.lua @std.build, only in build.lua (its functions call luna.cmd.build.child; for the editor it
                        is installed as library/@luna/build.lua, given to the build script alone by the plugin)
src/std/bridge/        @std.bridge: bridge.lua (the public part: `engine`, `client`, `main`) and internal/{wire,host,server}.lua (the protocol, the host, a client's server in its box)
src/std/<name>/         one @std module: <name>.lua (code, or ---@meta stub if native),
                        native.c (luaopen_std_<name>, or luaopen_std_<name>_native for the
                        core of a mixed module), deps/<lib>/ (fetched: scripts/deps.lock),
                        build.conf (optional: defines, include dirs, sources)
src/backend/            C++ compiler backend behind the C API luna_backend.h
  driver.cpp            Clang driver (`luna cc`) + -cc1/-cc1as entry
  lld.cpp               embedded LLD (`luna ld.lld`)
  dispatch.cpp          luna_backend_main(): subcommands, internal jobs, argv[0] multicall
  tools.cpp             drop-in tools table (ar, ranlib, objcopy, strip, nm, readelf)
  (LLVM clone)          llvm-{ar,objcopy,nm,readobj}, compiled unchanged in gen 0
  gen0_main.c           compiler-only main for the gen 0 bootstrap compiler
  (LLVM clone)          cc1_main.cpp, cc1as_main.cpp, compiled unchanged in gen 0
scripts/alpine.lock     pinned Alpine branch + package versions (single source of truth)
scripts/backend.lock    pins of the backend built without docker: LLVM's tarball and, per arch, the .apk files (sha256)
scripts/lib/backend.lua the backend from packages (luna task backend); backend_units.lua keeps LLD's file lists
scripts/deps.lock       pinned third-party sources (URL + sha256), fetched by xmake (scripts/xmake/deps.lua)
scripts/xmake/unicode.lua  generates @std.utf8's tables from the fetched UCD
scripts/gen0/           Alpine container: builds LLD, host bundle, gen 0 compiler
scripts/target.sh       builds a target bundle from Alpine packages
scripts/seed.lock       the seed: the release luna is built from (URLs and sha256 per architecture)
scripts/xmake/gen0.lua  gen 0 for xmake (the seed, or docker) and docker's helpers; scripts/xmake/seed.lua downloads the seed
scripts/xmake/embed_lua.lua  generates the embedded Lua table (luna.cmd.*, Lua @std)
scripts/add_header.sh   adds the project file header to C sources
tests/compiler/         compiler smoke tests (C, C++, multi-file, asm, cross + qemu);
                        tools.sh: drop-in tools, compiler-rt runtimes, --help
Luna.toml               the repository as a luna project: [build] (entry = false, output = "."), [test], [lint], [fmt] and the tasks
build.lua               luna's own build (sandboxed @std.build): luna, the lib/luna mirrors and LuaLS
scripts/lib/            what build.lua and the tasks share: embed_lua, std_conf, luals_units, deps, docker, stamp, bzip2, gen/<table>
scripts/tasks/          the task scripts of Luna.toml (prepare, gen0, bundle, bootstrap, parity, check, tour, luals, clean)
tests/run.lua           the test driver (suites, selection, times) and tests/lib/suites.lua (its pure part); tests/README.md maps the tree
tests/run/              `luna run`, std.x alias, @std.test output, @std.cc
tests/test/             `luna test` (run.sh + fixtures; failing ones don't match *_test.lua)
tests/watch/            `luna run --watch` and `luna test --watch`, driven by lib/drive.lua (run.sh)
tests/std/              @std modules: *_test.lua run with `luna test`, and binaries.sh runs each as a
                        built binary (cross under qemu); crypto_data/, tls_data/: keys and
                        certificates made by OpenSSL (make.sh); compress_data/: files made
                        by gzip, brotli and zstd (make.sh); sql_data/: migrations and
                        luals.sh (row types under lua-language-server, by hand)
tests/build/            unit/*_test.lua (@std.test, run with `luna test`), build.sh (integration), fixtures/
tests/deps/             dependencies: unit/ (pure parts, hosts.lua: the servers playing github.com), e2e/ (luna add,
                        tidy, run, test, build as children)
tests/lint/             error codes of luna run (errors_test), luna lint (lint_test, fixtures/), the middleware;
                        codes/<code>.lua marks where each of luna's lints fires (`--! <code>`),
                        fix/<code>.lua and its .fixed.lua (luna lint --fix)
tests/fmt/              luna fmt (fmt_test), and the repository in luna's style (repo_test)
tests/lsp/              luna lsp, driven by an LSP client of its own (lib/client.lua, deadlines on every read)
tests/graph/            luna graph: unit (model, sizes, layout invariants, snapshots of the views) and end to end (e2e_test.lua, run.sh)
tests/bridge/           luna bridge: wire and scan units, and end to end with a plain Lua 5.1 compiled from deps/lua-5.1.5 as the engine (run.sh; a fixture bridge package from the local git host)
tests/doc/              luna doc: model, terminal, export, site, search, doctests (fixtures/doctests), lints, --serve
tests/project/          run.sh: unit/config_test.lua, init.sh (luna init), build.sh (project build/run)
deps/                   Lua 5.1.5 and argparse, fetched (scripts/deps.lock) — do not modify
internals/compiler.md        compiler architecture, decisions and rationale
internals/errors.md          every code (generated: luna run scripts/errors_md.lua > internals/errors.md)
internals/specs/             feature specs (objective, behavior, decisions)
tasks/                  implementation plans and task lists
.luarc.json             LuaLS: Lua 5.1, generated dirs ignored
```

Generated, gitignored, all reproducible with `xmake`: `luna`, `deps/` and
`src/std/*/deps/` (fetched from `scripts/deps.lock`), `lib/`
(target/host bundles, Clang resource headers, `lib/luna/docs/` (luna's documentation), `lib/luna/runtime/` and
`lib/luna/std/` sources for `luna build`), `vendor/` (LLD + LLVM headers), `build/` (including
`build/gen/embedded_lua.c`), `.downloads/` (source + `.apk` cache).

---

## Architecture

### One binary, two layers

```
frontend (C): CLI, Lua 5.1 VM, @std modules     ← recompiled every generation
        │  C API: src/backend/luna_backend.h (argv-style, C only)
backend (C++): Clang driver + cc1, LLVM, LLD    ← compiled once, in gen 0
```

- The C API is the **only** boundary. No C++ types, exceptions or LLVM
  headers cross it. It takes argv arrays so any Clang/LLD flag works without
  ABI changes. The drop-in tools do not cross it: `luna_backend_main()`
  dispatches them inside the backend.
- `luna_backend_main()` must run **first** in `main()`: luna re-executes
  itself as `luna -cc1 …`, `luna -cc1as …` and `luna ld.lld …`, and acts as
  clang when invoked as `clang`/`clang++`/`cc`/`c++` (symlink), or as the
  tool of the same name (`ar`, `strip`, `readelf`…).

### Compiler invariants (see internals/compiler.md)

- The compiler never executes another program. The Clang driver builds jobs; each
  `-cc1`/`-cc1as` job re-executes luna; the link job is redirected to
  embedded LLD.
- Driver defaults live in `lib/luna/targets/<triple>/luna.cfg` (a Clang
  config file), **not** in argv: argv defaults trigger "argument unused"
  warnings on `-c`.
- The install prefix is found by walking up to three levels from the
  executable looking for `lib/luna/` (like Zig). No symlinks needed.
- Target bundles use a standard sysroot layout so Clang computes include
  paths and link lines itself. Never hand-write link lines per target.
- Default output: static executables, `x86_64-linux-musl`.

### Generations

- **gen 0**: the **seed** (`scripts/seed.lock`: the release Alba, sha256) is the compiler
  (`build/gen0/luna`, `clang`, `clang++`), and `luna task backend` makes the **host bundle**
  `lib/luna/host/<triple>/` (`libluna_backend.a`, a single `ld -r` object with only the LLVM members
  used, plus libstdc++/zlib/zstd) from Alpine's packages and LLVM's sources, no docker. From nothing
  (docker, Alpine): static LLVM/Clang + LLD built from source → the same bundle → compiler-only
  `build/gen0/luna`; the weekly check proves both give the same luna.
- **gen 1**: xmake compiles the full luna with the gen 0 compiler (xmake
  toolchain `luna`) and links it against the host bundle → `./luna`.
- **gen 2, 3**: `xmake bootstrap`. Must be byte-identical.

The host is musl + **libstdc++** (Alpine's LLVM is built with it); programs
built by luna use **libc++** from their target bundle.

### Runtime

- Lua **5.1.5** (not 5.2+), vendored, built with `LUA_USE_POSIX`.
- `src/runtime/runtime.c` is the single entry for `luna run` **and** built
  binaries: `arg` table like `lua.c`, traceback on error, exit code. Keep
  both modes on it so they cannot diverge.
- Module search is the same in both modes: `luna run` sets `package.path` to
  `<entry dir>/?.lua;<entry dir>/lib/?.lua` and empties `cpath`; built
  binaries have the modules in `package.preload` and both paths empty
  (nothing is loaded from disk).
- **Project root** (internals/specs/project.md): the nearest directory with a
  `Luna.toml` above the entry's directory, else the entry's directory. One
  finder in C (`luna_runtime_find_root`, `luna.internal.find_root` in Lua).
  Chunknames are relative to the root in `luna run`, `luna test` and
  binaries: `luna_runtime_use_root` replaces `package.loaders[2]` and keeps
  the root in the registry (`luna.root`). Diagnostics of `luna build` show
  paths as given; reports and headers show them relative to the cwd
  (`luna.cmd.lib.paths`).
- `@std.<name>` modules are registered in `package.preload` (see
  internals/specs/std.md). In `luna run` all of them are there: native ones
  compiled into luna, Lua ones embedded as source. The runtime adds
  `std.<name>` as an alias loader that calls `require("@std.<name>")`, in
  both modes, so both names return the same table. Code that drives the
  compiler from Lua spawns luna as a child process (LLVM global state must
  not live inside the interpreter).
- **Yields through pcall** (internals/specs/std-async.md): the runtime
  replaces `pcall`, `xpcall` and `coroutine.resume`/`wrap` (Lua wrappers
  inside coroutines, the native ones in the main thread) so @std.async's
  waits (yields marked with `registry["luna.yield"].mark`) pass outward,
  up to the scheduler or to the main thread's `pump`; it calls
  `registry["luna.yield"].on_exit` when the main chunk ends.
  `registry["luna.new_state"]` makes the Lua state of an `async.thread`
  as the program's (same preload, path and root), marked with
  `registry["luna.thread"]`.
- **Error convention** (internals/specs/std-conventions.md): every `@std`
  function that can fail returns `nil, message, code`, `code` a stable
  string (`not_found`, `exists`, `permission`, `invalid`, `timeout`,
  `exit`…) from `src/std/errors.h`; programming errors raise. Iterators
  yield their errors as items, or raise when items are plain values.
- **Mixed modules**: a Lua API (`<name>.lua`, not `---@meta`) over a native
  core preloaded as `@std.<name>.native`. Only `@std` code may require a
  core (`luna build` rejects it elsewhere) and it gets no `std.` alias.
  `fs`, `env`, `time`, `process`, `bytes`, `encoding`, `hash`, `utf8`,
  `random`, `crypto`, `json`, `toml`, `mime`, `html`, `template`, `yaml`,
  `xml`, `markdown`, `pattern`, `datetime`, `peg`, `regex`, `signal`,
  `tty`, `async`, `net`, `compress`, `sqlite` and `sandbox` are mixed (`compress` with a
  submodule per format, @std.compress.gzip…); `uuid` and `password` are Lua over
  other modules' APIs (`password` also uses the crypto core), and `tls` is
  Lua over crypto's core part `@std.crypto.native.tls` and net. `int64`,
  `bit`, `embed` and `cc` are native (a `---@meta` stub).
- **Third-party C per module**: `src/std/<name>/deps/<lib>/`, fetched
  from `scripts/deps.lock` (globs can install flat; `overlay` copies a
  repository file over the installed tree, e.g. a config header). A
  module's C files see each of its `deps/<lib>/` as an include path, in
  xmake (per file), in `xmake bootstrap` (one `cc -c` per directory, then
  a link) and in `luna build` (`runtime.std_includes`). A library lives in
  one module's core only (Monocypher and TF-PSA-Crypto are crypto's):
  two copies would clash in a binary that links both modules.
- luna's own pipelines use `@std.fs` and `@std.process` (and
  `@std.time`): one implementation for luna and for programs.
- `luna.*` modules (`luna.internal`, `luna.cmd.*`) are
  **internal and unstable**. `luna run` preloads them only so the pipeline can be tested
  with Lua scripts; they never go into `@std` or into built binaries.

### `--watch` (see internals/specs/watch.md)

- **Load trace**: with `LUNA_TRACE` set, `luna_runtime_main` (luna run and
  the luna test children) appends every file it loads from disk —
  `luna_runtime_load_file` and `@std.embed` disk reads — one absolute path
  per line, and unsets the variable for the program's children.
- `luna run --watch` (`luna.cmd.run.watch`) runs `luna run` in a process group
  with a trace and restarts it when a traced file, the entry or
  `Luna.toml` changes. `luna test --watch` keeps each test file's trace and
  re-runs the files whose trace has the changed path.
- Both use `fs.watch`: inotify on directories (or polling) only as a
  wake-up; every batch rescans what is watched and compares snapshots, so
  both backends report the same events.

### `luna build` (see internals/specs/luna-build.md)

```
args → target → resolve (bytecode + requires) → cached runtime.o + native @std objects
     → main.c (data only) → link
```

- `require`s are found on the **compiled bytecode** (`GETGLOBAL "require"`,
  `LOADK`, `CALL`), not by text: comments and strings cannot produce false
  positives. Non-literal uses are warnings.
- The runtime (Lua VM + `runtime.c`) is compiled per (target, mode) from
  `lib/luna/runtime/`, joined with `luna ld.lld -r` and cached atomically in
  `$LUNA_CACHE_DIR` → `$XDG_CACHE_HOME/luna` → `~/.cache/luna`. The key
  includes the luna executable's size+mtime: every rebuild of luna
  recompiles the runtime once.
- `@std` in binaries: `std.x` is normalized to `@std.x`. Lua modules are
  compiled from the copy embedded in luna (`luna.internal.embedded`).
  Native ones (`lib/luna/std/<name>/`, installed by xmake) are compiled per
  (target, mode, module) with the same cache as the runtime and registered
  through the `natives` table of the generated `main.c`. Only the modules a
  program requires go in.
- `@std.embed` (internals/specs/std-embed.md): `embed.files(...)`/`embed.file(...)`
  calls with literal strings are found on the bytecode (the register holding
  a literal `require("@std.embed")`, also through upvalues), resolved with
  the matcher shared with the module (`src/std/embed/match.c`, via
  `luna.internal.embed_match`) and embedded with C23 `#embed` (`main.c` is
  compiled with `-std=gnu23`). The runtime stores the declaration table in
  the registry; in a binary the module never reads the disk.
- Outputs are written to a temporary next to the destination and renamed:
  a failed build never leaves a partial binary.
- Project mode (internals/specs/build-project.md): without an entry, `[build]` of
  the nearest `Luna.toml`; flags override it. Several targets give
  `<output>/<name>-<os>-<arch>`. A report per target on stdout (`-q` hides it).
- **Reproducible:** the same sources give the same bytes in every mode,
  from any path or cwd: root-relative chunknames, `-fdebug-compilation-dir=.`
  and `-ffile-prefix-map` (luna prefix → `luna`, work dir → `.`). Nothing
  with a timestamp, PID or absolute path may reach a binary.

### `build.lua` (see internals/specs/build-script.md)

- Run by `luna build` (per target), `luna run` and `luna test` (host, debug) before they build, in project
  mode only (`luna run <file>` and `luna build <file>` never run it); `lint`, `doc` and `lsp` read the last
  run's modules from `<root>/.luna/build/` (gitignored). `[build] script`, `allow`, `entry = false`.
- It runs in a **child luna** (`luna build --script <request>`, empty environment) that writes `results.lua` in
  `<cache>/script/<root hash>-<triple>-<mode>/`; the driver (`luna.cmd.build.script`) reuses the results unless
  an input changed: files read through `@std.fs`, listings, globs, env variables, C headers, tool inputs, and
  **every permission decision** (a refusal granted later reruns it). Nothing in it may depend on the clock or
  on randomness (fixed), and a failed run is never reused.
- The sandbox (`sandbox.lua`) is a whitelist environment, never a blacklist; refusals are E1103 (raised) or
  `nil, message, "permission"` (E1102) for what a permission grants (`net`, `run:<name>`, `env:<NAME>`,
  `read:<path>`; flags `--allow-*`, `-A`, `--no-prompt`; the y/n/A prompt only when stdin and stderr are
  terminals). Nothing is remembered between commands. The sandbox confines the Lua script itself: **running
  any program** (`build.run` of `luna`, of a program the script built, or of a host one) needs `run:<name>`
  and then runs with the user's rights, outside it; `build.cc`/`executable` need none but take only flags that
  cannot read or write a file, and what the compiler reads (the `.d`) must pass the read rules.
- The request file holds no environment: the command's variables reach the child as its own process
  environment (`LUNA_BUILD_ENV_<NAME>`, taken at start), and `request.lua` is 0600 and removed after the run.
- C (`compile.lua`): `luna cc`/`c++` as children, objects cached by the preprocessed text in
  `<cache>/build-cc/`, headers become inputs; `build.native` modules are linked only when the program
  requires them (`resolve.program` finds them, codegen registers `luaopen_<name>` in the natives table).
  luna loads no shared object: `luna run` of a project with natives builds a host program and runs it
  (`luna.cmd.run.native`); `luna test` builds each test file that requires one into a host debug program
  (`luna.cmd.test.native`, whose entry is `luna.cmd.test.driver` and the file a module `@test.file`) and runs that in
  place of the `--file` child (its trace for `--watch` is the files it holds); benchmarks and doctests get E1108.
- `@std.build` exists only in the script: a runtime error elsewhere, E1111 in `luna build`, L1050 in lint, and
  the editor gets its annotations (`library/@luna/build.lua`) for the build script alone through luna's
  plugin (`--build-script=<relative path>`, `OnSetText` rewrites the literal require).
- Tests: tests/build/script/ (end to end, shared build cache, empty environment), tests/lsp for the editor.

### `luna test` (see internals/specs/luna-test.md, test-robust.md)

- One child process per file (`luna test --file f --report r`), `-j` at a
  time, each a `process.spawn` with `group = true` (stdout and stderr
  captured together, KILL to the group on timeout, Ctrl-C forwarded).
  Output is printed per file in discovery order, so it never depends on
  `-j`.
- The child writes `<passed> <failed> <skipped> <todo>\n` and
  `name\0message\0` per failure; no report, a timeout or a crash counts as
  a failure of the file.
- Tests run as they are declared, so `test.only` is found before the file
  runs, on its tokens (`luna.cmd.test.scan`). `--bench` runs `*_bench.lua` and
  `bench_*.lua` (not test files) one at a time, with `@std.bench`.
- In a project, the child also adds the entry's directory to
  `package.path`, so tests `require` the modules under `src/`.
- Lua 5.1 bytecode fixes endianness and type sizes: only targets with the
  host's format (64-bit little-endian) are accepted.

---

## Product spec (target behavior)

Derived from the previous prototype. Implement against this, not against
the old code.

### CLI

| Command | Behavior |
|---|---|
| `luna run [--watch [--clear]] [file\|-] [-- args]` | Run a script, the program on stdin (`-`, as `luna -`), or the project entry; `--watch` restarts it when a file it loaded changes (done) |
| `luna build [file] [-t os/arch]… [-O speed\|size\|debug] [-o out] [-q]` | Standalone static binaries, file or project mode (done for Linux; default `-O speed`) |
| `luna test [paths…] [--filter p] [-j N] [--timeout S] [--watch [--clear]] [--update-snapshots] [--bench]` | Discover and run `@std.test` files, one process per file; `--watch` re-runs the affected ones; `--bench` runs the benchmarks (done) |
| `luna doc [name] [-o dir] [--format md\|json] [--check\|--fix] [--annotate] [--coverage] [--serve [--port N]] [--private]` | Docs from LuaLS annotations: the project's site, one name in the terminal, `@std`'s modules (terminal only); examples are doctests (done) |
| `luna repl [-q] [--timeout s]`, `luna` (on a terminal) | The REPL (`:help :doc :load :reload :reset :clear :quit`, Tab completion, a project's modules): on a terminal its line editor, on a pipe entries line by line without colours or editing (exit 0, or 1 when the last entry failed); `luna repl` and a bare `luna` on a terminal skip the command line's modules (about 20 ms to the prompt) (internals/specs/luna-repl.md) |
| `luna graph [file] [--format tree\|grouped\|dot\|json\|svg\|treemap] [--layout down\|right\|radial] [--style box\|dot] [-o out] [--std] [--deps] [--sizes] [-t os/arch] [-O mode] [--focus m] [--depth N]` | How the modules fit, from the literal requires on bytecode (nothing runs); relations are worded "depends on" and "used by"; the SVG and treemap need `-o` or a pipe (done; docs/guides/graph.md) |
| `luna bridge init [dir]`, `serve [--dev] [--detach]`, `add <libs>…`, `bundle [-t os/arch]…` | Symbiosis: luna runs beside an engine that embeds Lua (LÖVE, Cuberite…: their packages are `github.com/lunaboxhq/love_bridge` and `cuberite_bridge`); its scripts `require("luna")` an SDK and reach `@std` through the host (done; docs/guides/bridge.md) |
| `luna --tour` | Serves luna's own documentation (guides + `@std`'s reference) from `lib/luna/docs/` on localhost (done) |
| `luna fmt [paths…] [--check]`, `luna fmt -` | Format Lua in luna's style, `[fmt]` over it (done) |
| `luna lint [paths…] [-W/-A/-D x]… [--format pretty\|short\|json] [--list] [--fix]` | Lint Lua sources: LuaLS's checks and luna's own, Clippy's groups (done) |
| `luna --explain <code\|name>` | What a code means, an example and its fix (done) |
| `luna --llms` | Prints a primer for AI agents on stdout: what luna is, projects, where and how to read the docs, `@std`'s conventions and its module list (done) |
| `luna lsp` | Language server for editors: LuaLS with luna's lints, style and @std, templates too (done) |
| `luna init [dir] [--name n] [--no-git]` | Create a project (done) |
| `luna add <name>[@version\|@commit\|@latest]…`, `luna tidy [--check]` | Dependencies: add, resolve, fetch, pin in `Luna.lock`; keep `Luna.toml`/`Luna.lock` true to the code (done; internals/specs/dependencies.md) |
| `luna task [names…] [--dry-run] [-- args]` | Run the `[tasks]` of `Luna.toml`, each after its `depends`; no names lists them (done) |
| `luna cc`, `luna c++` | C/C++ compiler (done) |
| `luna ar`, `ranlib`, `objcopy`, `strip`, `nm`, `readelf` | LLVM's tools, same arguments (done); `luna --help` lists them apart, like `zig -h` |

### `luna build` pipeline

Done (see Architecture): recursive resolution of literal `require`s from the
entry's directory and its `lib/`, bytecode compiled inside luna, data-only
`main.c`, cached per-target runtime, static link. Hello world: ~260 KB
(`speed`), ~225 KB (`size`).

`@std` modules in binaries are done too (internals/specs/std.md): only the
modules actually used are compiled and linked. Files are embedded in code
with `@std.embed`, Go style (internals/specs/std-embed.md): there is no special
directory. Project mode, several targets, reproducible binaries and the
build report are done (internals/specs/build-project.md).

### Targets

- User syntax `os/arch` or `arch`: `linux/amd64`, `linux/arm64`,
  `linux/rv64`, `windows/amd64`, `macos/arm64`, `wasm`, `wasi`.
  Friendly names map to triples (`amd64` → `x86_64`, `arm64` → `aarch64`);
  Linux defaults to musl.
- Linux: target bundles from Alpine packages (`xmake bundle <arch>`).
- macOS: follow Zig's approach (bundled headers and libSystem stubs).
- Windows: mingw-w64; needs LLD's COFF driver (re-enables libxml2).

### Standard library

- Import as `require("@std.<name>")`; `std.<name>` is an accepted alias.
- Layout per module: `src/std/<name>/` with `<name>.lua`, optional
  `native.c` and fetched C deps in `deps/`. A module is Lua (the `.lua` is
  the code and the LuaLS annotations), native (the `.lua` is a `---@meta`
  stub) or mixed (a Lua API over a native core).
- Existing: `cc` (`luna run` only), `test`, `json`, `embed`, `toml`,
  `path`, `fs`, `env`, `time`, `process` (specs: internals/specs/luna-test.md,
  std-json.md, std-embed.md, std-toml.md, and std-system.md for the last
  five and the error convention), and round 1 (below).
- Round 1 (specs: internals/specs/std-{bit,int64,bytes,encoding,hash,utf8,
  random,uuid,crypto,password}.md): `bit`, `int64`, `bytes`, `encoding`,
  `hash`, `utf8` (Unicode 17 tables generated at build time), `random`,
  `uuid`, `crypto` (TF-PSA-Crypto 1.1 LTS + Monocypher), `password`.
- Round 2 (specs: internals/specs/std-{text,fmt,semver,mime,shlex,ini,csv,
  dotenv,html,template,yaml,xml,markdown,json-plus,toml-encode}.md):
  `text`, `fmt`, `semver`, `mime` (mime-db), `shlex`, `ini`, `csv`,
  `dotenv`, `html` (lexbor), `template` (`<% %>` tags, LuaLS-typed
  inputs), `yaml` (libyaml + YAML 1.2 Core Schema), `xml` (expat),
  `markdown` (md4c + a Lua renderer, front matter); `json` gained JSONC,
  JSON Lines and exact integers, `toml` gained `encode` and int64.
- Round 3 (specs: internals/specs/std-{tablex,iter,collections,class,schema,
  math,pattern,serialize,datetime,peg,regex,signal,tty,log,cli,test-plus,
  bench}.md): the toolbox; `datetime` embeds IANA's tzdata (compiled by
  zic), `peg` is LPeg, `regex` is PCRE2 with its JIT.
- Round 4's base (spec: internals/specs/std-async.md): `async`, tasks over an
  epoll loop that is implicit (the main code pumps it while it waits),
  structured concurrency (groups, scopes, timeouts), channels, `select`,
  threads in Lua states of their own.
- Round 4 (specs: internals/specs/std-{net,url,tls,compress}.md): `net`, sockets that wait
  through `async` when it is loaded and block otherwise; `url`, the WHATWG
  URL Standard in Lua, checked against the web-platform-tests' cases;
  `tls`, Mbed TLS 4.1 over the crypto core's TF-PSA-Crypto, a TLS
  connection being a net connection over a TLS transport; `compress`,
  gzip/zlib/deflate (zlib), brotli and zstd with a limit on what
  decompression produces.
- Round 4, HTTP (spec: internals/specs/std-http.md): a module per side,
  `@std.http` (status, errors, headers), `.server` (router, context,
  HTTP/1.1 and 2, WebSocket, SSE, workers with reloads), `.client`
  (pool, HTTP/2, cookies through `.jar` and the Public Suffix List,
  retries, proxies), `.middleware` (one internal file per group), `.acme`
  (RFC 8555, TLS-ALPN-01 and HTTP-01, ARI renewal); the internal parts
  are `@std.http.internal.*` over a native core with `h1` (llhttp),
  `h2` (nghttp2), `ws` and `psl` parts.
- Round 4, archives (spec: internals/specs/std-archive.md): `@std.archive.tar`
  and `.zip` (Lua over @std.compress, @std.hash and @std.fs), each a
  reader, a writer, `extract` and `list`; `@std.archive` picks
  the format and adds `create`; internal parts `source`, `output`,
  `extract`.
- Round 4, SQLite (spec: internals/specs/std-sqlite.md): `@std.sqlite`, a
  synchronous driver over SQLite 3.54.0's amalgamation
  (`src/std/sqlite/deps/sqlite/`, `build.conf`: multi-thread mode, no
  extension loading, FTS5, math functions); the driver `@std.sql`
  builds on.
- Round 4, SQL (spec: internals/specs/std-sql.md): `@std.sql`, Lua over a
  driver contract (`sql.driver`, `sql.use`; SQLite's driver is
  `internal/sqlite.lua` over @std.sqlite): tables and their DDL, immutable
  queries with the operator in the key, relations loaded one query per
  level, a writer's turn per file (waits through @std.async), reading
  connections, transactions whose `tx` raises, migrations embedded in
  the program, `sync`/`diff` (`internal/diff.lua`), `sql.command` (an
  @std.cli group) and `log = true`.
- i18n (spec: internals/specs/std-i18n.md): `@std.i18n`, catalogs keyed by
  the English text, CLDR's plural rules for every language (generated
  from plurals.xml by scripts/xmake/cldr.lua), `i18n.check`; @std.cli's
  own text and luna's command line in the Romance languages.
- Sandbox (spec: internals/specs/std-sandbox.md): `@std.sandbox`, a Lua state of its own made by
  the runtime's state factory (as an `async.thread`'s), with its own allocator (memory limit), a count
  hook (instructions, time, interrupt) and values copied through `src/std/async/copy.h`; what runs
  inside is `internal/boot.lua`, sent to the state as bytecode.
- Bridge (spec: internals/specs/luna-bridge.md): `@std.bridge`, Lua only: the wire (`internal/wire.lua`), the host
  (`internal/host.lua`), a client's server (`internal/server.lua`, run as the main chunk of the client's box) and
  `bridge.engine.<name>(…)` for luna-side code to call the engine. `@std.fs` gained `fs.mkfifo` and `fs.fifo`
  (non-blocking read-write FIFOs, the transport).
- Rounds 1–4 are done (their maps in `tasks/archive/std-maps/`); rounds 5
  (GUI) and 6 (proposals) are for the beta (tasks/std-maps.md,
  tasks/roadmap.md).
- Every public function carries LuaLS annotations and an example.

### Projects

- Done (internals/specs/project.md, luna-init.md): `luna init` creates
  `Luna.toml`, `README.md`, `.gitignore`, `.luarc.json`, `src/main.lua`,
  `src/greet.lua`, `tests/greet_test.lua` and an empty `.git`. It never
  overwrites a file. `Luna.toml` has `[package]`
  (`name`, `version`, `description`), `[build]` and `[test]`, with a strict
  schema: unknown keys are errors.
- Done (internals/specs/luna-task.md): `[tasks.<name>]` (`desc`, `script`,
  `luna`, `depends`, `env`) with `luna task`; `luna init` writes the `check`
  task (`fmt --check`, `lint`, `test`).
- Done (internals/specs/dependencies.md): `[dependencies]` + `Luna.lock` with `luna add`/`tidy`.
- Still to do: project templates (`npx create-…` style), with the ecosystem.
- Tests: `tests/test_<name>.lua` or `*_test.lua`, using `@std.test`
  (`test()`, `describe()`, `each()`, `eq()` (deep), `neq()`, `ok()`,
  `fail()`, `raises()`; `skip`, `todo`, `only`, hooks, `snapshot`, `spy`,
  `mock`, `fake_time`), run with `luna test`.

---

## Conventions

- C sources: gnu11; the backend is C++17. Own C/C++ files start with the
  project header generated by `scripts/add_header.sh <file> "<description>"`
  (it rewrites an existing leading `/* … */` block — do not run it on a file
  whose first line opens a normal comment).
- Third-party code is never committed: C sources are pinned in
  `scripts/deps.lock` and fetched by `xmake`; Clang's `cc1_main`/`cc1as_main`
  and the LLVM tools are compiled unchanged from gen 0's LLVM clone
  (`llvm-tag`).
- Nothing built by the system compiler or against glibc may be linked into
  luna. New C dependencies are pinned in `scripts/deps.lock` (fetched, never
  committed) and compiled as part of a luna target.
- New features start with a spec in `internals/specs/` and a plan in `tasks/`;
  decisions taken during implementation are recorded in the spec.
- Command-line code is `src/cmd/` only, one directory per command: its
  `<command>.lua` returns the `cli.command` and turns the flags into the
  pipeline's options; the pipeline's files are Lua 5.1 modules returning a
  table (or a function), no globals; shared code goes to `src/cmd/lib/`; a
  new command is added in `src/cmd/cmd.lua`. Their unit tests are `tests/build/unit/*_test.lua`,
  written with `@std.test` and run with `luna test` (`tests/build/run.sh`,
  which provides a temporary cache).
- Lua code is in luna fmt's style (2 spaces, 120 columns, double quotes; internals/specs/luna-fmt.md):
  run `luna fmt` on what you change; tests/fmt/repo_test.lua checks the repository.
- Commits: Conventional Commits, `type(scope): description`
  (`feat`, `fix`, `docs`, `build`, `chore`, `refactor`, `test`).
- Everything in the repository is written in English: code, comments, CLI messages and help, test names and output, docs, specs, plans and commit messages. The only exception is translations: `src/i18n/<lang>.lua` and @std's catalogs (`src/std/cli/internal/locales.lua`).
- License: MPL-2.0.

---

## Gotchas

- **Windows and macOS targets** (internals/specs/release-pipeline.md, phase 3b): bundles `lib/luna/targets/x86_64-unknown-windows-gnu`
  (mingw-w64 headers and CRT built from Zig's pinned lib/libc, import libraries from `.def` files by `luna dlltool`, UCRT merged
  as libmsvcrt.a) and `<arch>-apple-darwin` (Zig's macOS headers and `libSystem.tbd`), both with compiler-rt's builtins
  compiled from LLVM's sources; `scripts/lib/sysroot.lua`, pins in `scripts/sysroot.lock`. LLD's COFF/MinGW/Mach-O drivers
  are `luna ld64.lld` and `luna lld-link` (the Clang driver picks the name from the triple); WindowsManifest's libxml2 calls
  are stubs (`src/backend/xml_stub.cpp`). The runtime of those targets is an archive (`ar`), not an `ld -r` object. What a
  system cannot run is `src/cmd/build/platforms.lua` (E0413); the native modules' platform layers are `src/std/os.h` and
  `src/std/winposix.h`. Windows binaries need `_set_fmode(_O_BINARY)` (the runtime does it). Tests a system fails are named in
  `tests/std/skips.txt`, whole modules a system lacks are `E0413` skips in `tests/std/binaries.sh`. C++ is not available for
  these targets yet (no libc++ bundle).

- **luna on macOS** (internals/specs/release-pipeline.md, phase 5b): the backend for darwin is `scripts/lib/backend_src.lua` (data read
  from LLVM's CMake by `scripts/gen_backend_units.lua`: rerun it, and review the diff, when LLVM's version changes), libc++/libc++abi come from
  `scripts/lib/libcxx.lua` into the macOS bundles, `src/std/os.h` holds the platform layer (notifier, sockets, executable path, cpus),
  `luna_host_triple` is darwin there, the driver passes `--ld-path=<self>` only on macOS (the cfgs say `/proc/self/exe`), and
  `build.executable` links with the target's flags. A `luna task backend` for darwin runs hours of compilation (about 80 minutes warm in CI,
  cached by `dist-macos` with `actions/cache` saved even on failure); never run it whole locally, use `--libs <path>` to try a library.
  `tests/std/skips.txt` names what macOS binaries cannot test (they have no luna: `/nonexistent/luna`).
- **Tests on Windows and macOS** (internals/specs/release-pipeline.md, phase 5b, stage 3): a test that needs a symbolic link, a FIFO
  or a POSIX mode is skipped on Windows by name, with the reason in its name (`posix(name, reason, fn)`, defined in the files
  that need it); what needs `@std.net` is skipped there the same way (`needs_net`). Shell suites take their temp dirs from
  `physical_dir` (tests/lib/env.sh: macOS's `/var` is `/private/var`, MSYS's `/tmp` is `C:/...`), use `grep -E` (BSD grep has
  no `\|`) and skip what needs ELF files or the Linux compiler-rt runtimes on both systems (`tools.sh`). `quick-macos` and
  `quick-windows` unpack luna into the checkout: the tests of `luna doc` in `src/std` and of the tour need `src/std` and
  `docs/` beside the binary. LuaLS is several times slower on Windows: the lint, lsp and doc suites triple their per file
  timeout there.
- **Names that differ only in case** (`User` and `user`) are one file on Windows and macOS: `luna doc`'s pages and Markdown
  files spell the one with capitals `User.case.html`/`User.case.md` when another name collides; search parts are named by a
  whole UTF-8 character (a lone byte is no file name there).
- **Paths across drives** (Windows): nothing climbs from `C:/` to `D:/`; `paths.from_cwd` gives the absolute path, LuaLS's
  `docScriptPath` (a string joined to the workspace) needs the script on the workspace's drive (luals.lua copies it), and
  `--configpath` is given with backslashes (LuaLS compares it with its watcher's paths). A file URI with a drive is
  `file:///c%3A/a/b` (`luna.cmd.lsp.workspace.path`/`uri`).
- **`fs.walk` and file ids**: Lua writes a number with 14 digits and NTFS file ids have 15: an identity is spelled with
  `%.0f` (`("%.0f:%.0f")`), never `..`, or two directories get one key. An inode of 0 is an identity the system could not give.
- **macOS's file watcher** for LuaLS is a polling stub (`src/luals/macos/filewatch_stub.cpp`, once a second); FSEvents is not in the
  bundle. A named pipe on Windows (the bridge) has no connect event: an idle server backs off to 40 ms, its end is
  `fifo:gone()` (the SDK has no pid there), and `ERROR_NO_DATA` from a nonblocking connect means a client that wrote and left:
  its data is still to be read.
- **Files on Windows go through `src/std/winfs.h`** (phase 5b, stage 5): included last by a native module, it replaces `open`, `stat`, `mkdir`,
  `rmdir`, `unlink`, `rename`, `chmod`, `link`, `opendir`/`readdir`, `realpath`, `getcwd`, `chdir` and `mkostemp` with UTF-8 → wide
  functions that answer as POSIX does (`ENOTDIR`, `EISDIR`, 64-bit sizes, nanosecond times, `FILE_SHARE_DELETE` so an open file can be
  removed). New Windows file code in a module calls those (or `luna_widen`), never a narrow `*A` function or the C library's `_stat`:
  the code page and the manifest must not decide what a name means. `struct stat` there is `struct luna_stat` (`st_mtim`...);
  `fs.mkfifo` leaves an empty system-attribute file as the pipe's marker, which `stat` reads as a `fifo`.
- **`@std.env` on Windows reads and writes the Win32 environment block** (`core.get`, `win_set`, `core_all`), where a value may be empty;
  the C library's `getenv` misses what only the block has. `@std.time` on Windows has its own calendar and reads `TZ` as POSIX does
  (`luna_parse_tz` in `time/native.c`, checked against glibc): never `localtime_s`/`_mkgmtime` (1970 to year 3000, and the system's zone
  names). `pack`'s `l` is 8 bytes everywhere, gzip's OS byte is 3 everywhere: a result that differs by system is a bug, not a skip.
- **`tests/std/skips.txt` is for concepts a system lacks or a measured difference, with the reason** (symbolic links and modes on Windows,
  USR1, pty, `/proc`, a case-insensitive volume...). "Differs on Windows" is not a reason: fix luna, or the test when its expectation is a
  POSIX spelling (a path starting with `/`, `$TMPDIR`). A test that only a system's skips pass is checked by its run's log: a line that
  never prints is stale. The tests that start luna and skip macOS binaries run in `quick-macos` through `luna test` (so they must not use
  `/proc` or Linux's signal numbers); on Windows they run as binaries in `std-windows` (`LUNA_WINDOWS`).
- **A path in an archive is judged for Windows too**: backslash is a separator there, and `:`, a device name or a trailing dot are unsafe
  (`windows_unsafe` in `archive/internal/extract.lua`, only on Windows).
- **xmake `os.tryrm`/`os.rm` follow symlinks to directories** and delete the
  target's contents. Use `rm -rf` (via `os.vrunv`) for anything that may
  contain a directory symlink.
- **Clang rewrites `-lstdc++`** to the configured C++ stdlib (libc++). To
  link GCC's libstdc++ (host bundle), use `-l:libstdc++.a`; in xmake,
  `add_links("libstdc++.a")`.
- The xmake toolchain `luna` points to `build/gen0/clang`. Its `on_check`
  builds gen 0 when missing so xmake never silently falls back to the system
  compiler. The `gen0` target has `build.fence` so luna waits for it.
- xmake does not notice a changed compiler at the same path, nor changed
  `-l` libraries. The `luna` target forces a full rebuild when
  `build/gen0/luna` is newer than `./luna`; keep that check if the build
  changes.
- `LUNA_LLVM_ROOT` is set only inside the gen 0 container; `xmake.lua` uses
  it to describe the container side and the host side in one file.
- Alpine's Clang driver carries distro patches: it adds `-lssp_nonshared` and
  `usr/include/fortify`. Target bundles include both.
- LLVM tools' options are TableGen `.td` files: the `llvm.tablegen` rule in
  `xmake.lua` generates `.inc` in gen 0 into `build/gen0/tblgen/<tool>/`, and
  each tool's `.cpp` gets its own include dir (several produce `Opts.inc`).
  A new drop-in tool: add its directory to `llvm_paths` in
  `scripts/gen0/build.sh`, its files (from `llvm_src`) to `luna_backend_objs`, register it in `src/backend/tools.cpp` and in the
  help in `src/cmd/cmd.lua`'s TOOLS (tests/compiler/tools.sh checks both agree).
- `objdump` is intentionally missing: `LLVMDebuginfod` in Alpine's LLVM
  requires curl.
- Sanitizers that need the dynamic loader (ASan, TSan, MSan, LSan, …) are
  rejected by the driver at link time: luna only makes static binaries.
- libc++abi is merged into `libc++.a` in each target bundle (the driver only
  passes `-lc++`); done with `llvm-ar`, which handles every architecture.
- Updating LLVM/Alpine: edit `scripts/alpine.lock` (branch, `llvm-tag`,
  versions): gen 0 clones the new tag and compiles Clang's and the LLVM
  tools' sources from it. gen 0 and
  bundles regenerate automatically; other-arch bundles need
  `xmake bundle <arch>` again.
- `clangd` gets flags from `compile_commands.json` written by the host build;
  backend files are compiled in the container, and their LLVM headers are
  mirrored in `vendor/backend/include`.
- `build/gen/embedded_lua.c` is rewritten only when an embedded Lua file
  (`src/cmd/`, Lua `@std` modules) changes; rewriting it unconditionally would break no-op builds and the
  self-hosting fixed point.
- `@std.embed` declarations must be literal strings on the value of a
  literal `require("@std.embed")` (a local, an upvalue or the chained
  call); a global or a module passed around is not followed, and the binary
  fails at runtime for that call. A native module with several C files
  (like `embed`) compiles every `.c` of its directory.
- A new `build.*` function: add it in `src/std/build/build.lua` (annotated, with an example), do the work
  in `src/cmd/build/{compile,tools,child}.lua` under the sandbox's rules, and record its inputs
  (`host.record`) so a change reruns the script. Every message is `t("…")` with six translations.
- Debug binaries are linked with `-gdwarf-4` for main.c: DWARF 5's line table has an MD5 of main.c, whose
  `#embed` lines name files in luna's cache (build.lua's files), so it would differ between directories.
- `LUNA_REACH=<dir>` (internals/specs/test-selection.md) makes luna record what a process used: files loaded
  from disk, the embedded modules `require` was asked for (and by whom: the `e` lines), the natives opened,
  appended to `<dir>/reach` at exit, one `write`. Unlike `LUNA_TRACE` it stays set: `@std.process` adds it to
  a child's environment even with `clear_env`, `luna test` gives each file's process `<dir>/<path with / as
  %>`, and the suites' `env -i` goes through `tests/lib/env.sh` (a shell function that keeps it and
  `LUNA_TEST_JOBS`). Only luna's frontend records (a built program never reads it). What luna's command line
  loads to start is forgotten (`luna.internal.reach_reset` at the end of `src/cmd/cmd.lua`; the edges stay): a
  test reaches the command that ran, the luna modules that command requires, and every `@std` module it
  required afterwards, as a directory. A new `tests/*/` script must `. "$root/tests/lib/env.sh"` after
  `luna=` and use `tests_in`/`wanted`/`run_item` for items, or its processes record nothing; the maps in
  `build/tests/reach/` carry `reach.VERSION` (tests/lib/reach.lua): bump it when what is recorded changes.
- **The version lives in `Luna.toml`'s `[package] version`** (internals/specs/build-info.md), nowhere else:
  `build/gen/luna_build.h` is generated (gitignored) by `scripts/lib/build_info.lua`, which both paths use
  (xmake through `scripts/xmake/luna_build.lua` in the luna target's `before_build`, build.lua through
  `build.out`) and `src/cmd/main.c` includes it. The commit is read from `.git` as plain files (HEAD, loose
  refs, packed-refs, the tag `v<base>`; an annotated tag counts only when packed with its peeled line);
  no clock may reach the header. A release is `<base>`, any other build `<base>-creciente+<short sha>`.
  `luna.cmd.native.build` has the fields. The module is plain Lua with no requires and also exports its
  functions through `_ENV`, because xmake's `import` takes globals; keep both.
- `luna test` from the repo root runs every `test_*.lua`/`*_test.lua` it
  finds: fixtures that fail on purpose must not match those patterns (pass
  them to `luna test` explicitly).
- Native code that differs per system lives in files named `<part>_<system>.c` (`linux`, `darwin`, `windows`, or `posix`
  for Linux and macOS together) beside `native.c`, the portable layer that binds C to Lua (internals/specs/native-per-os.md).
  A file with a system suffix compiles only for targets of that system, every other file of the module everywhere: one rule,
  in `runtime.std_for_system` (`luna build`), `std_conf.for_system` (the luna path) and `for_system` in
  `scripts/xmake/std_build.lua` (xmake), kept equal by `tests/build/unit/repo_lib_test.lua`. The parts talk to `native.c`
  through a small header of the module (`src/std/async/poll.h`) whose functions are `luna_<module>_<what>`, and statics
  keep names unique within the module (`ld -r` joins its files). The suffix is exact and `deps/` never follows it; a few
  lines of `#if` stay inline. A new system-specific file for a module is nothing to wire.
- A new native `@std` module: `src/std/<name>/native.c` exporting
  `luaopen_std_<name>` (`luaopen_std_<name>_native` for the core of a
  mixed module, registered as `@std.<name>.native`), declared in
  `src/std/std.h` and listed in `src/std/std.c`. xmake compiles it into
  luna and installs it in `lib/luna/std/` for `luna build`; nothing else to
  wire. Keep every other symbol `static`: binaries link several modules
  side by side (that is why `src/std/errors.h` is header-only).
- A `---@meta` first line is what makes `<name>.lua` a stub: without it, a
  module with a `native.c` is mixed and its Lua is embedded and run.
- Every `tests/std/*_test.lua` also runs as a built binary
  (`tests/std/binaries.sh`, which passes `LUNA` and `LUNA_TARGET`): use only
  `@std` and the Lua stdlib there, never `luna.*`. A file that can only run
  under `luna run` starts with `-- binaries.sh: skip (<reason>)`.
- `@std.process` tests spawn luna itself (`$LUNA` or `env.executable()`)
  and nothing from the host; what Lua cannot express (a program that
  ignores SIGTERM) is compiled on the spot with `luna cc`.
- `fs.watch` events come from snapshots: anything that changes what is
  watched (`add`, `remove`) must keep the recorded state of the paths
  still covered, or pending changes are lost.
- A watcher reads the load trace on an interval: a traced file whose mtime
  is later than the run's start counts as changed (it changed between
  being loaded and being watched).
- `luna_runtime_main` puts the first argument in `arg[0]` and the rest in
  `...`: main.c gives it the whole argv, and the app reads `{...}`.
- `luna run <file>` never reaches the Lua command line (main.c runs the
  script when the argument after `run` does not start with `-`): loading
  @std.cli costs about 18 ms. Everything else of `luna run` (flags, the
  project's entry, `--watch`) goes through `luna.cmd.run`, which runs the
  script with `luna.cmd.native.run_script` in a Lua state of its own.
- Usage errors of luna's commands are @std.cli's: code 2 and
  `Run 'luna <command> --help' for usage.`; user errors of a pipeline are
  `luna <command>: <message>` with code 1 (`luna.cmd.lib.ui`).
- `LUNA_REACH` (internals/specs/test-selection.md) is luna's own test infrastructure: `@std.process` puts it into
  a child's environment even with `clear_env` (and only when the parent has it), so the tests, which start luna from an
  empty environment, still record what they use. A program's own code must not depend on it; the runner's
  record is kept apart from the items' (`reach.runner_lines`: a runner's `@std` is never an item's).
- `luna task smoke -- --why` lists every reason of each chosen test (`--why=short`: the first two); a run of an item
  that skipped tests saves a partial map (the suite rules choose it too).
- `tests/watch/` drives real watchers with deadlines on every read
  (`child:read(n, timeout)`): never assert after a fixed sleep.
- `pkill -f <pattern>` also matches the shell running it; find leftover
  test processes with `ps -eo pid,args | grep "[p]attern"`.
- Atomic writes and `f:sync()` call `fsync`: on a disk-backed `/tmp`
  `tests/std/fs_test.lua` takes seconds instead of milliseconds.
- `scripts/add_header.sh` treats a leading `/* … */` as the old header and
  replaces it, together with everything up to its end: never give it a file
  that starts with a one-line placeholder comment. Add the header to a file
  without a leading comment.
- `.gitignore`'s `build` pattern matches any directory named `build`;
  `src/cmd/build/` and `tests/build/` are re-included explicitly.
- `src/core/compiler.c` reads Lua 5.1.5 internals (`Proto`, opcodes). It
  needs `lstate.h` for `svalue` even though clangd reports it as unused.
- Never write through a pointer from `lua_tostring`: Lua strings are
  interned and shared. Copy first (see `mkdir_p`).
- The runtime cache key includes luna's own size and mtime: after rebuilding
  luna, the first `luna build` per (target, mode) recompiles the runtime.
- Test fixtures that are projects (`tests/project/fixtures/`) have their own
  `Luna.toml`: a command run inside them finds that root, not the repo's.
  The repo root has a `Luna.toml` now (internals/specs/repo-build.md), so a
  test that needs "a directory without a project" uses a temporary directory
  (resolve_test, lint_test, run.sh copy their fixtures there); `luna test` skips
  directories that have their own `Luna.toml`, which the fixtures that are projects need.
- `tests/project/build.sh` checks reproducibility by building two copies
  at different paths, from different cwds and with separate caches: any new
  input to a binary (a flag, a generated file) must keep them identical.
- Every `luna test` job runs in its own process group so the timeout also
  kills what a test spawned; keep that if the way jobs start changes.
- A native module that returns int64 values includes `std/int64.h` and
  its Lua part requires `@std.int64` (so `luna build` links it). Lua 5.1
  never compares a userdata with a number: `x < 10` raises for an int64;
  use `x:lt(10)` or `x < int64(10)`.
- `src/std/utf8/deps/unicode/tables.h` is generated by the `deps` target
  from `build/unicode/ucd/` (UCD in deps.lock); a stamp with the UCD's and
  the generator's sha256 skips it on no-op builds.
  `tests/std/utf8_test.lua` reads `build/unicode/ucd/NormalizationTest.txt`:
  std tests run from the repository root.
- A third-party source that another one #includes by name and that does
  not compile alone (expat's `xcsinc.c`) goes to `deps/<lib>/included/`
  (`"lib/x.c => included/x.c"` in scripts/deps.lock): an include path,
  never compiled, in xmake, `xmake bootstrap` and `luna build` alike.
- Third-party C (`src/std/*/deps/`) is compiled with `-w` in xmake and
  `xmake bootstrap`, as `luna build` compiles everything: its warnings
  are not ours to fix, and luna's own C keeps every warning.
- A native module whose library needs defines, an include directory
  inside its tree or a source list says so in `src/std/<name>/build.conf`
  (`define`, `include`, `source`; internals/specs/std-conventions.md). xmake
  (scripts/xmake/std_build.lua), the bootstrap (the target's file
  configuration) and `luna build` (`runtime.std_build_conf`) read it: never
  special-case a library in one of them. With `source` lines only those
  files compile (PCRE2's tree also holds programs).
- scripts/deps.lock's stamps (`build/deps/<name>.stamp`) hold the whole
  install spec (sha256, root, dest, files): changing which files a
  dependency installs reinstalls it.
- TF-PSA-Crypto's configuration is `src/std/crypto/crypto_config.h`
  (copied over the library's by the lock's `overlay`): `PSA_WANT_*` must
  be defined as `1`, as the library defines the ones it enables itself.
  Randomness is `getrandom` through `mbedtls_psa_external_get_random()`.
- xmake's build cache replays a file's old diagnostics when its
  preprocessed source did not change (a `#define X` that became
  `#define X 1`): check a warning by compiling the file by hand.
- Regenerating `tests/std/crypto_data/` (OpenSSL, `make.sh`) changes
  every key: the tests read the files, so they keep passing, but commit
  the whole directory at once.
- Upstream conformance suites (html5lib, the YAML test suite, the W3C
  xmltest, CommonMark/md4c examples, JSONTestSuite, toml-test,
  csv-spectrum) are pinned in scripts/deps.lock with a `build/testdata/`
  dest and read from the repository root. A case a library deviates on
  is excluded by name in the test, with the reason: never loosen the
  comparison instead.
- Templates (`@std.template`) cannot `require`: `luna build` cannot see
  inside a template string, so modules come in through `opts.helpers`.
- `@std.markdown` links `@std.yaml` and `@std.toml` (front matter): a
  Markdown binary is about 755 KB.
- `json` and `toml` are mixed now: the build's pure-native example is
  `tests/build/fixtures/stdnative/` (`@std.int64`).
- `@std.datetime`'s zones (`src/std/datetime/deps/tzdata/tzdata.h`) are
  generated in the luna target's `before_build` by scripts/xmake/tzdata.lua:
  zic is compiled with gen 0 (never the host's compiler) and run on the
  fetched tzdata; `deps.prepare` only creates the directory. Updating
  tzdata: change both `tzcode` and `tzdata` in scripts/deps.lock.
- The tests share one build cache, `build/tests/cache/`
  (`LUNA_TEST_CACHE`): safe because its keys hold luna and every source.
  A test that checks the cache or reproducibility uses its own empty
  cache; ordinary builds in a test use the shared one. A new suite or
  test directory goes into `tests/lib/suites.lua` and `tests/run.lua` (the suite and its
  `--changed` patterns) and tests/README.md.
- `@std.signal` runs Lua handlers from a hook set on the **main thread**
  (Lua 5.1 hooks are per thread): a signal received inside a coroutine
  is handled when the main thread runs again, or by `signal.dispatch()`.
  The C handler saves and restores the program's own hook.
- `@std.process` forwards INT/TERM/HUP/QUIT to child process groups and
  restores the previous disposition only if its handler is still
  installed: keep that check, @std.signal and @std.tty change them too.
- Terminal tests run on a real pseudo-terminal:
  `tests/std/tty_data/pty_helper.c` (compiled with `luna cc` by the test)
  runs a command on a pty, writes its input once the command prints
  `\1`, and reports the exit status and whether termios was restored.
  A script must enter raw mode before printing `\1`, or the terminal
  echoes the input.
- `@std.test` brings fs, serialize, text and time into a binary
  (snapshots, fake time); the build's dependency-free Lua example is
  `@std.tablex` (`tests/build/fixtures/stdlua/`).
- `test.raises(fn, text)` searches `text` literally, not as a pattern;
  `test.each(cases, fn)` passes one case table (`case.name` names it).
- A binary that uses `@std.regex` is about 940 KB (PCRE2, its Unicode
  tables and the JIT).
- `@std.tty` paints through `@std.color` (palette, downsampling, SGR
  codes live there), and `@std.color` requires `@std.tty` only inside the
  functions that need the terminal (depth, background): keep it that
  way, or the two modules require each other at load.
- @std.async: Lua 5.1 calls a generic `for`'s iterator and metamethods
  through a C call, so a wait there cannot yield: in a task it is the
  error "cannot wait inside a for iterator…" (native `yieldable()`, which
  reads `nCcalls`). Iterators that wait are called by hand; in the main
  code a `for` works (it pumps the loop).
- Modules wait through @std.async only when the program loaded it
  (`package.loaded["@std.async"]`), never requiring it (a binary without
  tasks links nothing more): `time.sleep`, `@std.process` (each blocking
  method of its core has a step mode that answers the descriptors it
  would wait for), `fs.watch` (`notify:fd()`), tty's reads. A new
  blocking API does the same.
- @std.async requires @std.signal (the SIGQUIT dump, `async.signal`).
  Signal handlers run at the next instruction of the main thread, maybe
  inside the scheduler: async's only mark the signal and write to an
  eventfd; the loop delivers between turns. Never touch the scheduler from
  a hook.
- `async.thread`'s function travels as bytecode (`string.dump`): it must
  not use upvalues (it requires its modules). Values are copied in C by
  the thread that owns both states at that moment; a thread's state cannot
  handle signals (@std.signal checks `registry["luna.thread"]`).
- @std.sandbox: a box stops a call by raising `registry["luna.cancel"]` of its own state, the value
  luna's `pcall`, `xpcall` and `coroutine.resume` let through (as an `async.thread`'s cancellation), so
  Lua code in the box cannot keep a limit; the hook raises it again at every tick until the call ends.
  The person's code runs with its own globals table (`E` in `internal/boot.lua`), never the state's real
  ones, which @std's modules keep using (they need `debug`, `string.dump`, the real `require`): a new
  function in the box's globals is a copy or a wrapper made there. @std.async's loop asks
  `registry["luna.yield"].bound` (set by the box) before it sleeps, which is how waits inside a call
  see the limits, the interrupt and the program's signal handlers (the box runs them itself: the
  program's hook cannot run while the program sits in a call).
- The REPL's editor (`luna.cmd.repl.editor`): `Editor:render()` redraws everything on every key by going back up to
  its first row (`\27[nA`), erasing to the end of the screen and writing the rows; only relative moves are used, so
  a scroll never confuses it. It never writes a character in the last column without a `\r\n` after it, and a
  cursor at the end of a full row is on the next one. Wrapping is the editor's (`tty.width` per character, a wide
  one never splits). While it waits for a key it calls `box:wait_readable(0)`, so the box's tasks run; the agent wraps
  `print` and `io.write` of the person's code: after `api.arm(rows_up)` the first output erases the editor, so what a
  task prints lands where the editor was and the loop draws it again below (`api.status()`: printed, the last byte, how
  many tasks are alive; with some alive the wait is a 0.1 s tick). `io.stdout:write` and @std modules that write to the
  terminal are not wrapped: their output stays until the next key redraws.
- `tty.raw` only wraps the reading of one entry: an entry runs in the terminal's normal mode, where Ctrl-C is SIGINT and
  `signal.on("INT")` calls `box:interrupt()`. Handlers run on the box's ticks, so a call stuck in one C function (a
  catastrophic `string.find`) cannot be interrupted by it: for that, `run_entry` arms `@std.signal.native`'s
  `escalate("INT", 1, 130)` and the Lua handler calls `settle()`; a second SIGINT within a second while the first's
  handler has not run ends the process from the C handler with 130. Keep both when the signal code changes.
- The box's `package.loaded` is a view that cannot be listed: the agent wraps `require` to know which module a table
  came from (`api.qualify`: documented names, completion summaries, `:doc fs.read`). The box's preload is the program's
  at start, so a project's generated modules go in through `api.modules`; the project's path and root are set
  (`luna.cmd.repl.project`) before the box is made, since a box copies them.
- The REPL's documentation (summaries, signatures, hints) is an index in a file written by a `luna -e` child
  (`names.child`), polled on the editor's tick: the prompt never waits for LuaLS. The banner takes the date from
  `banner.today` (`LUNA_REPL_DATE`, `LUNA_REPL_BANNER=line` for tests: the pty tests start with the one-line banner so
  their rows stay).
- Tests of the editor on a terminal: `tests/repl/pty_test.lua` over `tests/repl/pty_session.c` (a pty relay compiled with
  `luna cc`; ESC ] R cols ; rows BEL on its input resizes the terminal) and `tests/repl/lib/screen.lua` (a small terminal
  that applies what the REPL wrote, so tests assert on rows and the cursor). Never assert after a fixed sleep: the
  helpers wait for a row, the cursor or some bytes with a deadline. The screen trims trailing spaces of a row.
- `luna repl` and bare `luna` on a terminal are decided at the top of `src/cmd/cmd.lua` from `arg`, before the other
  commands' modules load (the full command line is ~50 ms, the REPL ~20 ms): keep that check above the requires.
- The REPL's code runs in a box (`luna.cmd.repl.session`): the agent (`agent.source`, a Lua text loaded into the box)
  runs each entry with an environment whose `__index`/`__newindex` send the names of the session's top-level
  `local`s (`complete.locals` removes the `local` on the tokens, depth 0) to a table of locals, any other name to
  the box's globals. An expression runs as `return (...)(<input>\n)` so its calls are not tail calls and the
  traceback keeps their frames; the REPL's own frames (`repl.agent:`) are cut by `show.failure`. Results are inspected
  inside the box (`@std.fmt`): a function or userdata cannot cross. A new message of the REPL goes through `t()` with
  six translations as every message does.
- A native module that keeps process-wide state (a table built once, a
  registry) must be safe with `async.thread`: `pthread_once`, a mutex.
  Signal handlers run only on the program's main thread (threads start
  with every signal blocked). TF-PSA-Crypto is built with
  `MBEDTLS_THREADING_C` (internals/specs/std-async.md, decision 27).
- A test that reads a child's output line by line uses `child:lines()`:
  with `setvbuf("no")`, `print` writes the text and the newline apart, so
  a `read` may return half a line.
- @std.net's tests use loopback only: no test needs the internet or a DNS
  server (`localhost` and literal addresses only), and what a system may
  lack (IPv6, multicast routes) is probed when the tests are declared and
  skipped with a reason.
- A connection's read buffer is a list of chunks: never append to one
  growing string what a peer sends (quadratic time, a DoS); every limit
  (`read_line` 64 KiB, `read_all` 64 MiB, datagrams 64 KiB) is enforced
  before anything grows.
- A socket is closed while a task waits on it by shutting it down first:
  epoll forgets a closed descriptor without waking its waiter.
- `@std.url` follows the web-platform-tests' URL cases as pinned
  (`url_tests` in scripts/deps.lock, through rust-url): a change of the
  standard comes with new data. Its IDNA is the table-free part of UTS
  #46: a host NFKC would change is refused, never guessed (the one WPT
  case that maps one is excluded by name in tests/std/url_test.lua).
- A part of a core (`@std.<x>.native.<part>`, `luaopen_std_<x>_native_<part>`)
  is linked from the module's one object: `luna build` links each module's
  object once, and a binary that does not require the part has none of
  its code (Mbed TLS stays out of a program that only hashes; brotli and
  zstd out of one that only gunzips). The module's files are joined with
  `ld -r`, which merges sections of the same name: static functions with
  the same name in two files (`step` in zlib.c and zstd.c) become one
  section, and one part pulls the other in. Give a part's statics names
  unique in its module, and check a binary's size with `-O size`
  (`-O debug` keeps everything).
- A submodule of @std is `src/std/<name>/<sub>.lua`: embedded as
  `@std.<name>.<sub>` with its `std.` alias (`---@meta` stubs excepted),
  like @std.compress.gzip.
- An internal submodule, `src/std/<name>/internal/<sub>.lua`, is
  `@std.<name>.internal.<sub>`: only @std code may require it (as a
  core) and it has no `std.` alias (@std.http's parts).
- `#embed` searches the including file's directory and `--embed-dir`, not
  `-I`: embed a fetched file by its path from the C file
  (`"deps/cacert/cacert.pem"` in src/std/crypto/tls.c), which holds in
  xmake, the bootstrap and `luna build` alike.
- Mbed TLS's config is `src/std/crypto/mbedtls_config.h` (an overlay);
  X.509 dates are checked only with `MBEDTLS_HAVE_TIME_DATE` in
  crypto_config.h. TF-PSA-Crypto's `mbedtls_pk_check_pair` cannot compare
  RSA keys (a private RSA key keeps no public part): tls.c checks a key
  against its certificate with a signature.
- @std.tls checks names itself in its verify callback (dNSName or
  iPAddress entries only; Mbed TLS would also take the subject's CN or a
  URI entry). A TLS 1.3 server's ticket that reaches a client that already
  closed resets the connection: tests that write and leave end with
  `shutdown("write")` and a read to the end.
- luna links one zlib and one zstd: @std.compress's
  (`src/std/compress/deps/`). The host bundle's `libz.a` and `libzstd.a`
  are not linked into luna (only into gen 0, which has no @std): LLVM's
  compressed debug sections use the module's copies, so their versions
  must stay the ones LLVM was built against (scripts/alpine.lock's
  zlib-static and zstd-static); update them together.
- zlib's `gz*.c` (its file API) are not installed: compression works in
  memory, and their CVEs do not reach luna. Each call into the
  compression core takes at most 1 GiB of input (zlib counts in 32 bits).
- Regenerating `tests/std/tls_data/` (OpenSSL in an Alpine container,
  `make.sh`) changes every certificate and pin: commit the whole
  directory at once.
- @std.http's HTTP/2 server runs one task per stream and at most 100
  handlers per connection; a stream reset before its response cancels
  its handler (rapid reset). Its idle deadline is set when the last
  stream ends and frames that open none never move it: keep both if
  the loop in `internal/h2.lua` changes.
- `mw.proxy` writes the forwarding headers itself and drops the
  client's (any case): headers it builds are keyed in lower case, so a
  client's `x-forwarded-for` can never travel next to the proxy's.
- @std.tls's `alpn_certs` choose a certificate in Mbed TLS's
  certificate callback (after the ClientHello, ALPN known); the SNI
  callback only checks the name. Mbed TLS's own client refuses a
  TLS-ALPN-01 certificate (an unknown critical extension), so tests
  check such a certificate with `tls.certificate_info`, never over a
  handshake.
- @std.http.acme runs in one process (`listen` refuses `workers ~= 1`
  with it) and its tests use a CA written in `tests/std/http_acme_test.lua`
  over @std.http itself; Pebble is tried by hand.
- Context setters are `c:set_header`/`c:append_header`; `c:header(name)`
  reads the request.
- @std.archive's extraction (`internal/extract.lua`) is the module's
  attack surface: names normalized before `strip`; files written to an
  exclusive temporary (`fs.temp_file`) then renamed over their name, so a
  link there is replaced, never written through; symlinks made last and
  refused when absolute, textually outside, or with a `..` after a
  component that is a link (of the archive, in any order, or on disk);
  hard links only to regular files of the run; modes `& 0755`. Keep all
  of that if the loop changes; `tests/std/archive_test.lua` has the
  attacks (an adversarial review found the `..`-after-a-link escape).
- @std.archive drives decompressors through `stream:_step` (one call into
  the core, at most 64 KiB out), never `write`: a 64 KiB zstd piece may
  expand to gigabytes at once.
- `tests/std/archive_data/` (make.sh: GNU tar, bsdtar, Info-ZIP, Python in
  Alpine) holds a `manifest.json` of each archive as Python reads it;
  regenerating changes every file (Info-ZIP stores access times): commit
  the directory at once. `stdin.zip` is zip 3.0's own broken output
  (`-fz` to a pipe), read by no tool: an error case.
- @std.sqlite's SQL functions written in Lua run under `lua_pcall` in the
  Lua state that is stepping the statement (`step_begin`/`step_end` in
  `native.c` put the connection's functions table on that stack): never
  call into Lua from a SQLite callback any other way, and never raise
  (`luaL_error`) while SQLite is mid-step. Functions live in the
  connection's environment table, not the registry, so a function that
  refers to its connection lets it be collected.
- @std.sqlite's `transaction` gives `fn` a proxy whose calls raise on a
  failure (caught by `transaction`, which rolls back): a failed call can
  never be committed by a function that ignores its result. Whether a
  transaction is open comes from `sqlite3_get_autocommit`, never a counter.
- `VACUUM INTO` attaches its target: in untrusted mode the program's own
  `backup` raises the ATTACH limit while it runs (`conn:trusted`).
- @std.sql writes through one writer's turn per database file and Lua
  state (`internal/pool.lua`), reentrant for the task that holds it; a
  task holding it through one `db` that writes through another `db` of
  the same file raises (it would wait for itself). Reading connections
  run with `query_only`; a memory database is one connection.
- @std.sql's row types: LuaLS 3.15 does not substitute a generic class's
  parameter in its methods, so `std.sql.Table<Row>`/`Query<Row>` carry
  it in a field (`{ __row: Row }`) and each method takes `self` as
  `{__row: Row}`; a table's query methods are functions of
  `internal/schema.lua` for that reason. Check a change with
  `sh tests/std/sql_data/luals.sh`.
- @std.sql's logs name each value by its column through
  `compile.tags[values]` (weak keys): code that binds a value of a
  column passes the table and the column (`compile.bind(st, v, t, name)`,
  `compile.tag`), or a hidden column's value reaches the log.
- `sync`'s rebuild re-creates the views and triggers that name the table
  and checks each view with `SELECT * FROM view LIMIT 0` (SQLite takes a
  broken view at CREATE); indexes named `<table>_…_index` belong to the
  schema and an undeclared one is dropped.
- Function migrations run with an environment that has no `require`
  (`luna build` cannot see inside a migration's text): helpers come
  through `migrate`'s `env`.
- Every message luna prints about itself is `t("…")`
  (`luna.cmd.lib.i18n`) with the English in the code; a new or changed
  message needs its six translations in `src/i18n/` or
  tests/build/unit/i18n_test.lua fails (`i18n.check`: missing, stale,
  wider than the English + 25 %, a help with more lines). The check finds
  texts that are literals (joined with `..` or not): a message built at
  run time is not translatable.
- @std.cli's own text follows the running app's language (`cli.app`'s
  `i18n`, else the app's environment); its catalogs are
  `src/std/cli/internal/locales.lua`. Tests that compare English output
  run with an empty environment, or unset `LC_ALL`, `LC_MESSAGES` and
  `LANG` (tests/std/cli_test.lua).
- @std.i18n's plural rules are generated into
  `src/std/i18n/internal/plural.lua` (gitignored) by
  scripts/xmake/cldr.lua; tests/std/i18n_test.lua checks them against
  build/cldr/plurals.xml's samples.
- LuaLS (internals/specs/luals.md) is luna's only companion program: compiled
  by `./luna cc`/`c++ --target` from `deps/luals-<version>/`
  (scripts/xmake/luals.lua holds luamake's source lists, per OS) and
  installed as a mirror in `lib/luna/tools/luals/` with `@std` as
  `luna/library/@std/` and `src/luals/plugin.lua`. Luna runs it only
  through `luna.cmd.lib.luals` (never one on the host's PATH), with its
  logs and meta in luna's cache. Never edit LuaLS's files: what luna adds
  is files of its own next to them.
- LuaLS's objects are rebuilt when their source, their command or gen
  0's backend changes, not when `./luna` relinks (its frontend compiles
  nothing differently): a full LuaLS build is about 2–3 minutes.
- LuaLS's `--check` spawns workers of itself: under qemu it needs binfmt,
  so cross tests run scripts inside the binary instead. Given a script
  as its first argument, the binary runs it with bee.lua, lpeglabel and
  `code_format` (`luals.run_script`). EmmyLuaCodeStyle needs RTTI; the
  rest is compiled without it, as luamake does.
- LuaLS writes `<install>/log/middleScript.lua` whatever `--logpath`
  says (its script/library.lua); harmless, and the mirror removes it on
  the next `xmake`.
- Every error, warning and lint luna prints has a code in the registry
  (`src/cmd/diagnostics/codes/<range>.lua`: name, summary, explanation
  with an example and its fix); a name is unique across kinds
  (`luna --explain` takes names). `ui.fail(command, message, code)`;
  tests/build/unit/codes_test.lua refuses a `fail(` without a code and
  `internals/errors.md` out of date (regenerate it, never edit it).
- luna's own lints are LuaLS diagnostics in `src/luals/diagnostics/`,
  listed in the plugin's LINTS and in the registry (codes xx50+), with a
  fixture in `tests/lint/codes/`. They run inside LuaLS (Lua 5.5,
  `table.unpack`, no `unpack`). LuaLS validates
  `diagnostics.neededFileStatus` against the names it knew before the
  plugin ran: the engine passes only LuaLS's names there.
- `luna lint <file>` checks a copy of the file and the modules it
  requires (literal requires, as luna run finds them), never its whole
  directory: LuaLS diagnoses every file of its workspace.
- Linting luna's own `src/std`, the plugin resolves `@std.x` to the
  sources (`--std-source` in its arguments) and no library is given: with
  the installed copy too, LuaLS sees every module twice.
- `luna build` lints the program first and refuses error-level lints: an
  @std annotation LuaLS misreads refuses correct programs. Keep
  `---@class` and `---@param` blocks right above their table or
  function (code or a blank line in between moves them to the next
  thing), give functions a `---@field` each rather than an inline
  `{a: fun(): x, b: fun(): y}` (the comma after a return is ambiguous),
  and wrap a tail call or `setmetatable` that returns one value in
  parentheses when LuaLS counts more. `luna lint src/std` must stay at
  no errors.
- Tests that build programs holding wrong code on purpose (@std's
  binaries, `embed_global`) build with `--no-lint`.
- luna fmt passes its style to `code_format` with `set_default_config`
  (`format`'s third argument takes only the indentation), and formats a
  file until it stops changing: one pass of EmmyLuaCodeStyle is not
  idempotent. Its options read in odd ways: `fixed(N)` counts line
  breaks (one blank line is `fixed(2)`),
  `line_space_after_function_statement` covers `function x()` but not
  `local function`, `space_around_table_append_operator = true` writes
  `t[#t+1]`, and `space_after_comment_dash = true` rewrites `---@` as
  `--- @`. At 80 columns it breaks expressions at odd places: 120 is the
  default.
- Generated Lua that is committed (luna's catalogs in `src/i18n/`) is
  formatted after it is generated: `luna fmt src/i18n`.
- `luna fmt` writes a result only when it is the same program as the
  file (`luna.cmd.fmt.same`: the bytecode, line numbers aside):
  EmmyLuaCodeStyle drops spaces at a line's end inside a long string, and
  `space_around_math_operator = false` turns `a - -b` into a comment.
  A file that does not parse is left as it is (E0901). Requires are
  sorted after that check: keep `luna.cmd.fmt.requires` to exact
  `local x = require("lit")` lines with distinct names.
- `codestyle-check` (L6007) is luna fmt run by `luna lint`'s engine, not
  LuaLS's own (kept off): LuaLS's reads a project's `.editorconfig`.
- `luna lsp` sits between the editor and LuaLS (`src/cmd/lsp/`): one
  @std.async task per direction, stdin read with `luna.cmd.native.read`
  (one `read(2)` after `async.readable(0)`: stdio's buffer would hide
  data from the poller). Its writes to the editor block: the test
  client (`tests/lsp/lib/client.lua`) keeps reading while it waits for
  the server to end, as an editor does.
- What LuaLS gets wrong is corrected from inside it by `src/luals/fixes.lua`, applied by luna's plugin to the modules
  LuaLS loaded (internals/specs/luals.md, decision 18): never edit LuaLS's files. Its first fix: the `clear` a
  diagnosis calls closes only diagnoses that were waiting before it started, else a change sent while the previous one is
  still checked is never diagnosed (the macOS flake, luna-lsp.md decision 18; tests/lsp/stale_diagnosis_test.lua
  makes the race inside LuaLS with its timers held and checks that LuaLS alone still loses the change). LuaLS's log
  says `luna: fix <name> applied`. To see what a session did: `LUNA_LSP_TRACE=<file>` (a line per message luna lsp
  moves) and `LUNA_LUALS_LOG=<level>` (LuaLS's log level and its rpclog); the tests' client prints both on a timeout.
- `luna lsp` answers formatting itself (luna fmt's pipeline) and turns
  every diagnostic into luna's (`engine.classify`); code actions get
  LuaLS's names back (it offers its actions by name). Settings are
  luna lint's (`engine.luals_options`), in a file LuaLS watches
  (`--configpath`): a change of `Luna.toml` rewrites it.
- Templates in luna lsp: LuaLS's `OnSetText` in luna's plugin gives the
  chunk of `@std.template.internal.translate` as edits of the template
  (the code inside tags untouched). The translator runs in luna's Lua
  5.1 and in LuaLS's 5.5: plain string handling, its own quoting (never
  `%q`), checked by tests/lsp (`the translator gives the same chunk`).
- `luna fmt` refuses a file Lua 5.1 does not compile (E0901), even when
  EmmyLuaCodeStyle formats it: it drops what follows an unclosed string.
  Lua for xmake (5.4) that luna fmt checks is written for 5.1 too.
- `luna doc`'s model comes from LuaLS's `--doc` with luna's export script
  (`src/luals/doc.lua`, `Lua.docScriptPath`), cached by content like the
  lints; comments are read from the files by luna (`luna.cmd.doc.comments`).
  A module's class named like it (`---@class std.fs`) is its table, not a
  type; items are unique by path.
- A file's doctests are one @std.test program with the file's lines
  (`luna.cmd.doc.doctest`): code on its own lines, the test on the
  fences, so errors carry the comment's `file:line`. luna test runs it
  with `--doc` under the file's chunkname, in an empty temporary
  directory (an example never writes into the project). `# ` lines run
  but are not shown; `print(x) -->` compares what print writes; an
  ellipsis (…) after `-->` is not checked.
- In luna's tree @std's model comes from `src/std` (`model.std_source`),
  so `luna doc` inside `src/std` (or `luna doc @std`) shows the docs being
  edited without a rebuild, in the terminal. `luna doc @std` writes no
  site; for the whole site see `luna --tour` (next to the arguments below).
- Every example of @std is a passing doctest (`luna doc @std --check`,
  tests/doc): a new one that needs a context gets `# ` lines that make
  it, and one that needs the network, a terminal, a host program, a
  project's files or a server is ```` ```lua no-run ````.
- The doc lints are two kinds: luna's LuaLS diagnostics (L8050+, run
  whatever their level, dropped by luna at `allow`) and the model's
  (L80xx, `model = true` in the registry: never passed to LuaLS as a
  status). A fix may add lines above a line (`fix_insert`), in lint
  --fix, `--annotate` and the editor alike.
- The site's assets (`src/cmd/doc/site/`, fonts from deps.lock) are
  mirrored by xmake into `lib/luna/doc/`; the search index and the
  inventory are JavaScript loaded by `<script>`, so a site works from
  `file://`. The Lua colours are Lite XL's default theme.
  The interface is luna's eight greys (`#0d0d0d` to `#f3f3f3`) with one
  colour for links; a project changes them in `[doc.theme]` and
  `[doc.theme.dark]` of Luna.toml (`luna.cmd.doc.theme`), never in CSS.
  Every link of a site is relative, so it works under any path (`/docs`).
- @std's docs follow internals/writing.md. A native object's method,
  declared only as `---@field name fun(self: …)`, gets its docs and
  examples in the `---` prose right above that `---@field` line. An
  options table is a `---@class <module>.<function>_options` with a
  `---@field` per option and its default, never an inline `{a?: T}`;
  its callbacks count as options, not as functions that need examples.
  `luna doc @std --coverage` stays at 100 % docs and 100 % examples.
- Guides link each other by relative `.md` paths (`../start/hello.md`):
  luna doc turns them into the site's pages, and they work on GitHub.
  User docs are `docs/`, developer docs `internals/`.
- `luna doc`'s translated guides (decision 39 of luna-doc.md) are
  `name.<lang>.md` beside `name.md`, found by `luna.cmd.doc.guides` (the
  one reading of a guides directory: the site, `luna test` and `--check`
  share it). `site.build` builds the whole site once per language
  (`build_language`) and prefixes the others' paths with `<lang>/`:
  every page link is relative to the language's directory, every asset
  (CSS, script, logo, fonts) is reached with `top` (`../` more in a
  translation), and `site.js` finds its language in `data-lang`. A new
  page needs its path given to `page(path, …)`, which builds the switcher
  from it. A new message of the site goes in `labels` and in the six
  catalogs; a page that is not in every language breaks the switcher.
- The luna path (internals/specs/repo-build.md): `build.lua` never writes the
  tree and fetches nothing (`luna task prepare` and `gen0` do); it returns at
  once in `debug` mode, so `luna run`/`luna test` at the root do not build
  luna. `build.cc` keys an object by the compiler's backend (Clang's version
  line), the target's files and the preprocessed text with the prefix and
  the root made neutral, not by luna's own file: a luna rebuilt from the
  same backend keeps the cache. A source the script wrote in `build.out`
  can be compiled; `build.executable` takes `libdirs` (project
  directories, read-checked) and names like `libstdc++.a` (`-l:`);
  `build.install` takes project files (a read, an input) and `luna build`
  writes only what differs, removing what an earlier run of the same
  project installed in the same directory and this one does not
  (`luna.cmd.build.installs`). Bootstrap generations use their own
  `LUNA_CACHE_DIR` (else gen 3 would be gen 2's objects) and keep only
  their `luna` (a `lib/luna` beside it shadows the real one).
- `luna task` (internals/specs/luna-task.md) runs each task as a child of
  luna itself (`luna run <script> args` or `luna <args>`) with the root as
  cwd and `LUNA_TASK` set; it never runs a shell or a host program. `[tasks]`
  is validated by `luna.cmd.lib.config` outside the fixed `SCHEMA` (task names
  are the user's keys), on every load of `Luna.toml` by any command: a bad
  `depends` or a cycle breaks `luna build` too. A missing `script` file is
  only `luna task`'s error (E1004: an earlier task may create it). Ctrl-C
  reaches the task's process group through @std.process, which then lets luna
  die by the same signal: `luna task` ends *by the signal* (shell: 130) with
  no failure message; a task killed while luna lives exits `128 + n` (E1007).
- Dependencies (internals/specs/dependencies.md): one version per package; `Luna.lock` pins **trees**
  (`h1:` dirhash), never archive bytes; luna runs no git, and fetching runs no program (dependencies are
  git only). `LUNA_DEPS_TEST_HOSTS` (`host=base,…`, loopback `http://` bases only) points the
  fetcher at the tests' local servers (tests/deps/unit/hosts.lua plays github.com;
  `fetch.inject` in unit tests): tests never use the internet. `luna_runtime_use_root` (C) appends
  `.luna/deps/path` to `package.path`, so run, test children, threads and build agree; `luna run <file>`
  leaves the fast path when the file's project has a `Luna.lock` whose mirror luna did not seal. A fetched archive is extracted by @std.archive into a temporary
  under `<cache>/deps/tmp` and renamed into `<cache>/deps/<tree>/`, read-only; `fetch.discard` makes a tree
  writable to remove it. A dependency's `build.lua` (C modules included) runs
  through `script.run`'s `dependency` option (prompts name it; the root's `[build] allow` grants it nothing).
  Never write `.luna/deps` through a link; `luna add`, `tidy` and any fetch rewrite it from the lock.
- Symbiosis (internals/specs/luna-bridge.md): the SDK (`src/cmd/bridge/sdk/init.lua`) holds a copy of
  `src/std/bridge/internal/wire.lua`'s encoder and decoder (core Lua, no `require`): change them together;
  `tests/bridge/wire_test.lua` checks they agree. The SDK never `load`s what luna sends and uses no bit operators,
  `goto` or `//` (Lua 5.1 to 5.4, LuaJIT).
- `sandbox.new{internal = {...}}` lists the internal parts a box may require (every `.internal.` module is refused
  otherwise): a client's box gets `@std.bridge.internal.server` that way. A bundled binary is built from @std alone,
  so the bridge's wire, host and server live in `src/std/bridge/`, not in `src/cmd/bridge/`.
- The bridge's tests use a stand-in engine: plain Lua 5.1 compiled by the test from `deps/lua-5.1.5` with `luna cc`
  (core Lua only, no luna inside); luna names no engine and has no adapters. A bridge package's engine side is `<module>/engine.lua`, loaded by `luna.use`; the real engines are tested in each package's own repository.
  `LUNA_BRIDGE_GRACE` (seconds, default 10) is how long a host waits after its last client: the tests use 1.
  Never `pkill -f` the hosts they leave: find them with `ps -eo pid,args | grep "[b]ridge serve"`.
- A bridge host's directory is `<runtime dir>/luna-bridge-<hash of the root>` (0700, a `token` 0600, a `connect` FIFO,
  `c<id>.req`/`.res`/`.ready` per client); the hash is two 32-bit polynomial hashes in doubles, the same in the SDK
  and the host. A client that dies without `bye` stays counted until the host ends (Linux only: liveness is `/proc`).
- `luna fmt` and `luna lint` without paths work on the project only:
  they need a `Luna.toml` here or above, and outside one they fail at
  once with E0904 and E0612, before LuaLS starts (`luna lint --list` and
  `luna fmt -` need none). A test that wants "no project" runs them in a
  temporary tree without a `Luna.toml` (not in the repository, whose root
  has one) and passes explicit paths (`.`, files). `luna lsp` is not
  affected. In luna's own repository `luna lint src/std/...` keeps the
  `@std` tree as the workspace (not the whole root).
- `luna doc`'s arguments: `@std` is the terminal's alone (its modules,
  then `luna doc @std.fs.read`): `-o dir` and `--serve` with it are E0718
  (pointing to `luna --tour`), `--format` goes to stdout, `--check`,
  `--fix` and `--coverage` work; `@luna` does not exist. @std's names
  are written `@std.fs.read` everywhere (a bare `fs.read` is only a
  convenience inside a project). A name, `luna doc` alone, `--serve`,
  `--format`, `--coverage` and `--annotate` need a `Luna.toml`: E0715 at
  once, before LuaLS (`--check`/`--fix` keep E0712). Files, `@std` and
  `@std.<name>` work anywhere. A project's site links @std's names only
  through `[doc] std_url`; without it they are plain code.
- `luna --tour` serves `<prefix>/lib/luna/docs/` as it is (localhost, port
  4242 and up to 20 more; `serve.static`). That directory is made by
  `xmake tour` (not part of `xmake`'s default build; scripts/xmake/tour.lua runs
  `luna run scripts/tour.lua lib/luna/docs` after LuaLS, written to a
  temporary and renamed; the stamp `build/tour.stamp` holds the sha256 of
  src/std/**.lua, docs/**, src/cmd/doc/**, src/cmd/tour/**, src/luals/doc.lua
  and the fonts; `luna task tour` keeps `build/luna-tour.stamp`, the same inputs with its own script): editing any of them makes the
  site stale until the next `xmake tour` (a few minutes: brotli 11), and a missing directory is
  E0719. Tests that need the site ask `scripts/lib/tour.lua` (`tour.current()`) and are skipped when it is not. `luna run` has no `luna.cmd.native` (the app's): the build script
  asks `luna version` for the version.
- The tour's site is stored compressed and shared (luna-doc.md, decision
  47): every text file is `<path>.br`, except the root's `*.md` and
  `llms*.txt` (`luna --llms` points agents at them: keep them plain);
  translations have no `source/`, `_luna/links.js` or reference `.md`
  (`site.build`'s `share`, tour build only: a project's site is
  unchanged). `serve.static` sends the stored bytes with
  `Content-Encoding` and `Vary` when `Accept-Encoding` takes them, else
  decompresses on the fly; anything that reads `lib/luna/docs` as files
  must decompress `.br` (tests/doc/build_test.lua's `stored_tree`). For
  a static host (GitHub Pages, `file://`) build the same site plain:
  `luna run scripts/tour.lua <dir> --plain` (no `.br`, same relative links).
- The tour's deploy profile (`luna run scripts/tour.lua <dir> --deploy`, internals/specs/tour-deploy.md; `site.build`'s
  `deploy`, which implies `share`): the reference and the sources exist once, in English, with `data-i18n` keys
  (`K`/`KA` in `build_language`, the views' `k`/`ka` helpers: they write nothing unless the page is the default
  language's in a deploy site) translated by `_luna/i18n.js` from `_luna/i18n/<lang>.js`; `<lang>/` holds only the
  guides and the home, and reaches the reference at the root (`ref_up`). A new interface text goes in `labels` (or
  `extras`) with its six translations and a key in the view. The assets carry `?v=<hash>` (`LUNAV` in the pages is
  replaced at the end of `site.build`), so `_luna/` is cached for a year: a new asset path must go through the
  same. Its size is a budget (`RECORDED` in tests/doc/deploy_test.lua, +10 %). Lua 5.1 has no `goto`.
- `luna doc a.lua b.lua` (an existing file or a name ending in `.lua`;
  E0716 when missing, E0717 for files and a name together) is the whole
  project's model cut to those files (`model.build{files}`,
  `model.restrict`), so links to other modules still resolve; without a
  project the workspace is the files' common directory, and LuaLS reads
  all of it. Their `--check` is the hidden `luna test --doc-files`.
  `luna doc @std --check` still runs `luna test --doc-std` (@std's and
  docs/'s examples); in luna's tree (a `docs/` next to the binary) it
  also checks the guides' translations and no-run blocks.
- i18n's width check ignores `{placeholders}` and reports one catalog
  line per run; the build suite reads the catalogs embedded in luna, so
  rebuild before running it again.
- `luna build`'s output (internals/specs/build-output.md): the live line exists only when stdout is a terminal
  with colors and the build is not `-v`; everything printed meanwhile (errors, warnings, a script's output, the
  link) must wipe it first (`progress.interrupt()`, `report:suspend()`), and a text from build.lua reaches the
  terminal only through `luna.cmd.build.summary.clean`. The tests read a pipe: plain lines
  (`☾ luna build …`, `  ✓ step  detail`, `● built …`); the terminal is tested on a pty
  (tests/build/script/output_pty_test.lua).
- `luna --llms` (`src/cmd/llms/llms.lua`) prints a primer for AI agents:
  English only and outside `t()` on purpose (luna-cli.md, decision 7);
  only its `--help` line is translated. The primer must stay true: when
  you add, rename or remove a command, a flag, a `Luna.toml` table or a
  convention it states (Lua 5.1 gotchas, the error convention,
  `@std.test`'s API), edit its text. `tests/build/unit/llms_test.lua`
  fails if it names a command, flag or `@std` module that does not exist
  or leaves a module out. Its module list is generated from the module
  sources' first comment (no LuaLS, ~0.1 s), never typed in.
- A Lua finalizer (`__gc`) runs with the debug hooks off (Lua 5.1 sets `allowhook = 0` in `GCTM`): nothing can
  stop one that loops, and it runs in collections, `box:close()` and the host's own GC. A `@std.sandbox` box
  therefore has no `newproxy` and no way to a userdata's metatable (`getmetatable` of one is nil; the files'
  metatable was its own `__index`, so `boot.lua` gives it a table of methods). A native @std type whose
  metatable is also its `__index` table would reopen that. The host side of a failed call never calls
  `tostring` (or anything of the box's) outside the call's limits. A single long C call (a catastrophic Lua
  pattern) is not interruptible by the hook: the REPL's second Ctrl-C is the answer (std-sandbox.md, 14-16).
- `luna repl`'s text for the terminal is escaped where it is shown: `show.failure` writes control characters
  of a message as `\xNN`, completion offers identifiers only, and the editor draws a history entry's control
  bytes as `\xNN`. A new place that prints text the person's code produced does the same.
- `@std.tty`'s `read_key` waits up to 30 ms for the rest of an escape sequence that ends a read; tests that
  type at a pty send whole chunks (`tests/repl/pty_session.c`), and `PTY_PAUSE_MS`/`PTY_SIGNAL` of the two
  helpers cut a sequence or end a program on purpose.
- A test that runs `luna` with `env -i` must pass `LUNA_CACHE_DIR` as a real path in that same command (a
  shell variable that was set by an earlier command is empty): without a cache `build.lua` does not run in a
  debug `luna repl`/`run`, and the project tests fail with "module not found".
- LuaLS on Windows: bee.lua finds its channels' socket pairs through `<TEMP>\bee1.tmp`, so two LuaLS that start at the same moment
  collide ("Duplicate channel 'task:N'" or a hang). Every LuaLS luna starts gets `TEMP`/`TMP` of its own (`own_temp` in
  `luna.cmd.lib.luals`): a new place that spawns LuaLS uses it. The lsp suite's client drops its answer to a server request once
  `exit` was sent (the server ends with 0 then, correctly); `cycles` and `together` in tests/lsp/lsp_test.lua are the stress tests.
- A luna doc site's head script gives a slash only to an `index.html` page and leaves a URL once (hosts with pretty URLs serve
  `all.html` at `/all`); search parts are `search/words-<hex of the first letter's code point>.js` (ASCII file names). See
  internals/specs/luna-doc.md, decision 49.
- `luna bridge` (internals/specs/luna-bridge.md, decisions 12 to 18): a host is alive by pid **and start time**
  (`/proc/<pid>/stat` field 22), never by pid alone; its directory is built complete and renamed into place.
  The SDK opens the pipes `r+b` (a write must never meet a closed pipe: SIGPIPE kills the engine) and polls
  with `sleep`, never a busy loop. Control values are `{__luna = tag}` tables and data with a `__luna` key is
  wrapped. @std code loaded by a box runs with the real globals: anything that must run in the box (`luna.run`'s
  chunk) is compiled with the box's own `loadstring`, which the host passes in.
- The backend built from packages (`scripts/lib/backend.lua`, `luna task backend`): C++ goes against **libstdc++**'s
  headers (`-nostdinc++ -isystem`, from `libstdc++-dev`), objects are keyed by the sha256 of their source, and
  downloads stream over HTTP/1.1 (the client's HTTP/2 connection window is 64 KiB: 400 KB/s, and widening it
  breaks `http_h2_test`). `luna` takes `build/backend/<triple>.stamp` where it took gen 0's stamp.
- `luna cc`'s default target is the machine luna runs on (`kDefaultTarget` in `src/backend/driver.cpp`): tests
  that compile a helper must not assume x86_64; assembly, `readelf` machines and x86 flags follow
  `luna version --verbose`'s `target`. `tests/run.lua` runs `std` for the machine's own architecture.
- CI jobs `backend`, `dist`, `quick-arm64`, `quick-rv64`, `std-arm64`: a luna made by `luna task dist` is copied
  into the tree to be tested there (its `src/` and `lib/` are found by the prefix); under qemu `fmt project` take 20 minutes.
- **luna on Windows** (internals/specs/release-pipeline.md, phase 5b stage 2): the backend is `backend_src.lua` for `x86_64-unknown-windows-gnu` (MinGW
  config, `Atomic.cpp`), libc++ with libunwind in `lib/libc++.a` of the Windows bundle, `src/runtime/runtime.c` carries a UTF-8 `activeCodePage`
  manifest as a hand-written `.rsrc$01` section (never use wide APIs for paths), `src/std/{process,signal,tty}/{spawn,signal,tty}_windows.c` are the Windows cores
  (`<part>_posix.c` are the others; each module's `native.c` is its entry), the poller watches handles (`src/std/async/poll_windows.c`), `src/std/os.h` has the notifier and
  executable path. `InitLLVM` rebuilds `argv` from the command line on Windows: keep a copy of `argc` for it (`src/backend/*.cpp`). The
  `.exe` suffix is added by Clang's MinGW driver to an output with no extension (`build.executable` knows). LuaLS's Windows headers are
  lower-case wrappers in `build.out`. macOS LuaLS: `src/luals/macos/` has the CoreServices stand-in and `filewatch_stub.cpp`/`version_stub.cpp`.
  Windows gap that remains: pty tests (ConPTY is not wired in); CI names what else Windows cannot do in `tests/std/skips.txt`.
- **Winsock and what came with it** (internals/specs/release-pipeline.md, phase 5b stage 4): a `SOCKET` is kept in an `int` and every
  call has a `w_*` wrapper in `src/std/net/native.c`; **never read `errno` after a Winsock call** (`WSAGetLastError` is the
  error: `src/std/crypto/tls.c` has `socket_errno()`; a stale errno made a TLS reset look like "would block"). Sockets are
  polled with `WSAPoll` on the poller's tick (`src/std/async/poll_windows.c`). `reuse_address` is a no-op and `reuse_port` is
  `EOPNOTSUPP` on Windows; `WSAEMSGSIZE` is a truncated datagram; DNS runs on pthread workers. A closed handle's number is reused
  at once: a server or a datagram socket closed with a task waiting on it is closed immediately and `async._forget(fd)` wakes
  the waiter (never the shutdown-then-close of POSIX: Windows' shutdown does nothing to a listener, and a connection that a TLS
  context sits on is closed only after its waiters have left). AF_UNIX works for streams only (no datagrams, no abstract
  namespace: `unsupported`); `fs.stat` names its file `socket`.
- **A Windows pipe is not a file** (bridge): the bridge's FIFO paths are named pipes registered by `fs.mkfifo` until `fs.remove`
  of the path (`luna_fs_fifo_unpin`); a named pipe serves one client at a time (a test that keeps its end of the `connect`
  pipe open locks out every engine); the host notices a dead client by its request pipe (`fifo:gone()`), never by a pid.
  Core Lua cannot sleep on Windows: the SDK takes the engine's own `luna.config{sleep = fn}` (docs/guides/bridge.md); without
  one it reads the clock until the time is gone. `os.clock` is the wall time on Windows, so tests measure a program's CPU time
  with `process.run`'s `cpu` (`wait4`, `GetProcessTimes`).
- **Windows file semantics that `@std.fs` smooths**: `fs.remove` clears the read-only bit first; `fs.touch` accepts a directory; a
  lock taken with `LockFileEx` is mandatory (the guard locks a byte far past its pid text so the text stays readable); the
  cache's owner and mode checks do not exist there (`src/cmd/deps/fetch.lua`); a Windows program is linked with
  `--no-insert-timestamp` (reproducible builds). A test that needs a symbolic link, a POSIX mode or a file name Windows cannot
  hold is skipped by name (`posix(name, reason, fn)`); a binary test file whose only test cannot pass is skipped by its header
  (`-- binaries.sh: skip-on macos,windows (reason)`), because a file with all tests skipped has no passing test.
- **`luna lsp` dies without a word** on the Windows runner about once in six runs at the start of a test (`child:write:
  stdin: broken pipe`): `luna lsp` writes which task ended it first when it ends on its own, and the test client says how the
  server ended when a write to it fails; read that line before anything else if it comes back.
