# Luna — Agent Guide

**Luna** is a Lua 5.1 runtime and toolchain shipped as **one static binary**.
`luna run` executes Lua scripts; `luna build` turns a Lua program into a
standalone static executable for any supported target. The binary embeds
everything it needs — Lua VM, standard library and a full C/C++ compiler
(Clang + LLVM + LLD) — and never calls tools installed on the host.

Status: **pre-alpha**. The compiler backend, `luna run` and self-hosting
work; most of the product surface below is specified but not implemented.

Deep dive on the compiler: [`docs/compiler.md`](docs/compiler.md). Read it
before touching `src/backend/`, `scripts/` or the build.

---

## Current state vs. spec

| Area | State |
|---|---|
| `luna cc` / `luna c++` (full Clang driver, embedded LLD) | ✅ done |
| Target bundles: `x86_64`/`aarch64`/`riscv64`-linux-musl | ✅ done |
| Self-hosting (`xmake bootstrap`, gen 2 == gen 3) | ✅ done |
| `luna run <script.lua>` | ✅ minimal (no cache, no `--watch`) |
| `@std.cc` | ✅ `cc.run(argv)` |
| `luna build` | ❌ spec below |
| `luna test`, `doc`, `fmt`, `lint`, `lsp`, `init`, `add`, `tidy`, `task` | ❌ spec below |
| Rest of the standard library (~30 modules) | ❌ spec below |
| Windows / macOS / Wasm targets | ❌ planned |
| CI | ❌ intentionally none before a stable V1 |

---

## Build & commands

Host requirements: **xmake** and **docker**. Nothing else — no system
compiler is used for Luna itself.

| Command | Action |
|---|---|
| `xmake` | Build `./luna` (builds gen 0 in docker if missing) |
| `xmake smoke` | Tests: `tests/compiler/smoke.sh` + `tests/lua/run.sh` |
| `xmake bootstrap` | Rebuild luna with itself: gen 1 → 2 → 3, assert gen 2 == gen 3 |
| `xmake bundle <arch>` | Install target bundle `<arch>-unknown-linux-musl` |
| `LUNA_JOBS=N xmake` | Parallelism inside the container (default 2) |

Always run `xmake smoke` after changes, and `xmake bootstrap` after touching
the backend, the build or anything linked into luna.

Tests run with an **empty environment** (`env -i`, no `PATH`) on purpose:
they prove luna uses nothing from the host. Keep it that way.

---

## Repository layout

```
src/main.c              CLI entry: backend dispatch first, then subcommands (argparse)
src/cmd/cmd_<name>.c    one file per subcommand (cmd_run.c exists)
src/std/                @std.* native modules + registry (std.c: package.preload)
src/backend/            C++ compiler backend behind the C API luna_backend.h
  driver.cpp            Clang driver (`luna cc`) + -cc1/-cc1as entry
  lld.cpp               embedded LLD (`luna ld.lld`)
  dispatch.cpp          luna_backend_main(): subcommands, internal jobs, argv[0] multicall
  gen0_main.c           compiler-only main for the gen 0 bootstrap compiler
  (LLVM clone)          cc1_main.cpp, cc1as_main.cpp, compiled unchanged in gen 0
scripts/alpine.lock     pinned Alpine branch + package versions (single source of truth)
scripts/deps.lock       pinned third-party C sources (URL + sha256), fetched by xmake
scripts/gen0/           Alpine container: builds LLD, host bundle, gen 0 compiler
scripts/target.sh       builds a target bundle from Alpine packages
scripts/xmake/gen0.lua  docker helpers used by xmake.lua
scripts/add_header.sh   adds the project file header to C sources
tests/compiler/         compiler smoke tests (C, C++, multi-file, asm, cross + qemu)
tests/lua/              `luna run` and @std.cc tests
deps/                   Lua 5.1.5 and argparse, fetched (scripts/deps.lock) — do not modify
docs/compiler.md        compiler architecture, decisions and rationale
```

Generated, gitignored, all reproducible with `xmake`: `luna`, `deps/` and
`src/std/*/deps/` (fetched from `scripts/deps.lock`), `lib/`
(target/host bundles, Clang resource headers), `vendor/` (LLD + LLVM
headers), `build/`, `.downloads/` (source + `.apk` cache).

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
  ABI changes.
- `luna_backend_main()` must run **first** in `main()`: luna re-executes
  itself as `luna -cc1 …`, `luna -cc1as …` and `luna ld.lld …`, and acts as
  clang when invoked as `clang`/`clang++`/`cc`/`c++` (symlink).

### Compiler invariants (see docs/compiler.md)

- Luna never executes another program. The Clang driver builds jobs; each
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

- **gen 0** (docker, Alpine): static LLVM/Clang from Alpine + LLD built from
  source → **host bundle** `lib/luna/host/<triple>/` (`libluna_backend.a`,
  a single `ld -r` object with only the LLVM members used, plus
  libstdc++/zlib/zstd) → compiler-only `build/gen0/luna`.
- **gen 1**: xmake compiles the full luna with the gen 0 compiler (xmake
  toolchain `luna`) and links it against the host bundle → `./luna`.
- **gen 2, 3**: `xmake bootstrap`. Must be byte-identical.

The host is musl + **libstdc++** (Alpine's LLVM is built with it); programs
built by luna use **libc++** from their target bundle.

### Runtime

- Lua **5.1.5** (not 5.2+), vendored, built with `LUA_USE_POSIX`.
- `luna run <script> [args]`: `arg` table like `lua.c`, errors print a
  traceback and exit non-zero, `@std.*` preloaded.
- `@std.<name>` modules are registered in `package.preload` and compiled into
  the binary. Code that drives the compiler from Lua spawns luna as a child
  process (LLVM global state must not live inside the interpreter).

---

## Product spec (target behavior)

Derived from the previous prototype. Implement against this, not against
the old code.

### CLI

| Command | Behavior |
|---|---|
| `luna run <file> [--watch]` | Run a script instantly; `--watch` re-runs on change |
| `luna build <file> [--target os/arch] [-O size\|speed\|debug] [-o out]` | Standalone static binary |
| `luna test [files…] [--watch]` | Discover and run tests via the interpreter (no full build) |
| `luna doc [file] [--html] [--serve] [--out]` | Docs from LuaLS annotations (`---@class`, `---@param`…) |
| `luna fmt [files…] [--write\|--check]` | Format Lua sources |
| `luna lint [paths…]` | Lint Lua sources |
| `luna lsp` | Language server for editors, with @std type stubs |
| `luna init [name]` | Create a project |
| `luna add <dep>`, `luna tidy` | Dependency management |
| `luna task [name]` | Run project tasks from `Luna.toml` |
| `luna cc`, `luna c++` | C/C++ compiler (done) |

### `luna build` pipeline

1. Resolve `require()`s recursively. Order: `@std.<name>` / `std.<name>` →
   `lib/<module>.lua` → path relative to the requiring file.
2. Compile the entry script and its Lua dependencies to Lua 5.1 bytecode
   inside luna (no external `luac`).
3. Generate a C `main` that embeds each module's bytecode as a byte array and
   registers a loader per module in `package.preload`; native `@std` modules
   are registered by their `luaopen_*`.
4. Embed the project's `embed/` directory as a file table, read at runtime
   through `@std.embed`.
5. Compile the generated C, the Lua VM and **only the native `@std` modules
   actually used** for the chosen target with the embedded compiler, and link
   one static executable. Target size: small (the prototype produced ~200 KB).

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
- Layout per module: `std/<name>/` with Lua source, optional `native.c`, and
  fetched C deps in `deps/`. The Lua file doubles as the LuaLS annotation
  source.
- Planned modules. Native (C): `base64`, `crypto` (hashes, HMAC, UUID,
  random bytes, timing-safe compare), `embed`, `json`, `net`, `sqlite`,
  `time`, `http` (client/server). Pure Lua: `bytes`, `collections`, `csv`,
  `dotenv`, `env`, `fmt`, `fs`, `html`, `ini`, `log`, `mimetypes`, `path`,
  `pattern`, `random`, `semver`, `sql`, `tablex`, `template`, `test`,
  `toml`, `tty`, `unicode`, `xml`, `yaml`. Existing: `cc`.
- Every public function carries LuaLS annotations and an example.

### Projects

- `luna init` creates `Luna.toml`, `Luna.lock`, `README.md`,
  `src/main.lua`, `tasks/`, `embed/`.
- `Luna.toml` (TOML): `[package]` `name`, `version`; `[tasks.<name>]`
  `script`, `desc`, `depends`; `[dependencies]`.
- `Luna.lock`: resolved dependency versions.
- Tests: `tests/test_<name>.lua` or `*_test.lua`, using `@std.test`
  (`test()`, `describe()`, `eq()`, `ok()`, `fail()`).

---

## Conventions

- C sources: gnu11; the backend is C++17. Own C/C++ files start with the
  project header generated by `scripts/add_header.sh <file> "<description>"`
  (it rewrites an existing leading `/* … */` block — do not run it on a file
  whose first line opens a normal comment).
- Third-party code is never committed: C sources are pinned in
  `scripts/deps.lock` and fetched by `xmake`; Clang's `cc1_main`/`cc1as_main`
  are compiled unchanged from gen 0's LLVM clone (`llvm-tag`).
- Nothing built by the system compiler or against glibc may be linked into
  luna. New C dependencies are pinned in `scripts/deps.lock` (fetched, never
  committed) and compiled as part of a luna target.
- Commits: Conventional Commits, `type(scope): description`
  (`feat`, `fix`, `docs`, `build`, `chore`, `refactor`, `test`).
- Everything in the repository is written in English: code, comments, CLI messages and help, test names and output, docs, specs, plans and commit messages.
- License: MPL-2.0.

---

## Gotchas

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
- libc++abi is merged into `libc++.a` in each target bundle (the driver only
  passes `-lc++`); done with `llvm-ar`, which handles every architecture.
- Updating LLVM/Alpine: edit `scripts/alpine.lock` (branch, `llvm-tag`,
  versions): gen 0 clones the new tag and compiles Clang's sources from it.
  gen 0 and
  bundles regenerate automatically; other-arch bundles need
  `xmake bundle <arch>` again.
- `clangd` gets flags from `compile_commands.json` written by the host build;
  backend files are compiled in the container, and their LLVM headers are
  mirrored in `vendor/backend/include`.
