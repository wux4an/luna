<div align="center">
  <img src="assets/logo.png" alt="Luna" width="180" />
  <h1>Luna</h1>
  <p><strong>Write Lua. Ship a binary.</strong></p>
  <p>
    <img src="https://img.shields.io/badge/Lua-5.1-2C2D72?logo=lua" alt="Lua 5.1">
    <img src="https://img.shields.io/badge/status-pre--alpha-orange" alt="Status: pre-alpha">
    <img src="https://img.shields.io/badge/targets-linux%20amd64%20%C2%B7%20arm64%20%C2%B7%20rv64-informational" alt="Targets: Linux amd64, arm64, rv64">
    <img src="https://img.shields.io/badge/license-MPL--2.0-brightgreen" alt="License: MPL-2.0">
  </p>
  <p>
    <a href="#quick-start">Quick start</a> ·
    <a href="docs/index.md">Docs</a> ·
    <a href="#a-quick-tour">Tour</a> ·
    <a href="#status">Status</a> ·
    <a href="#building-from-source">Build from source</a> ·
    <a href="#how-it-works">How it works</a>
  </p>
</div>

---

Luna is a Lua 5.1 runtime and toolchain in **one static executable**. `luna run`
runs your script right away; `luna build` turns it into a small, standalone
binary with no VM, no shared libraries and nothing to install. You get the same
code, the same behavior and one file you can `scp` anywhere.

Everything Luna needs is inside it: the Lua VM, the standard library and a full
C/C++ compiler (Clang, LLVM and LLD). It never calls a tool installed on your
machine.

```console
$ luna init hello
created project "hello" in hello
  Luna.toml
  README.md
  .gitignore
  .luarc.json
  src/main.lua
  src/greet.lua
  tests/greet_test.lua
  .git/  (an empty git repository)

$ cd hello && luna run
Hello, world!

$ luna test
tests/greet_test.lua (0.02 s)
  ✓ greets by name

1 test(s) in 1 file(s): 1 passed, 0 failed (0.0 s)

$ luna build
built dist/hello (linux/amd64, speed) 257 KB in 4.5 s
  lua: src/main.lua + 1 module

$ ./dist/hello Luna
Hello, Luna!
```

## Highlights

- **One binary, zero dependencies.** The interpreter, the compiler, the
  standard library and the cross toolchains all ship as a single `luna`.
  There's no system compiler, no `sudo` and no version manager.
- **Tiny static executables.** A hello world is about 256 KB (220 KB with
  `-O size`). It's statically linked against musl and runs on any Linux.
- **Cross-compile from one machine.** Build for `linux/amd64`, `linux/arm64`
  and `linux/rv64` in one command.
- **Reproducible builds.** The same sources give a byte-identical binary,
  whatever path the project lives in or which directory you build from, in
  every mode.
- **Batteries included, pay for what you use.** `require("@std.json")` just
  works. A binary only contains the standard modules it actually requires.
- **Files inside the binary, Go style.** `embed.file("schema.sql")` reads
  from disk under `luna run` and from the executable after `luna build`.
- **Built-in tooling.** Projects (`Luna.toml`), a parallel test runner with
  timeouts, a linter with Clippy's groups, and `luna cc` / `luna c++` as
  drop-in C and C++ compilers.
- **A build script.** A project's `build.lua` runs before the build, like
  Cargo's `build.rs`: it generates modules, compiles C with luna's own
  compiler, downloads checked sources and runs tools, in a sandbox with
  Deno-style permissions.
- **Errors that explain themselves.** Every error has a code and rustc's
  layout; `luna --explain E0204` tells what it means and how to fix it.
- **Self-hosting.** Luna compiles itself, and the second and third
  generations are byte-for-byte identical.

## Quick start

There are no prebuilt releases yet, so [build Luna from source](#building-from-source)
first. Then:

```sh
luna init myapp      # a project that runs, tests and builds right away
cd myapp
luna run             # run src/main.lua
luna test            # run the tests in tests/ and src/
luna build           # dist/myapp: a static executable
```

A single file works too, with no project needed:

```sh
luna run script.lua
luna build script.lua -o script
```

`luna help <command>` explains each command (in color on a terminal), and
`luna completion bash|zsh|fish` prints a completion script for your shell:

```sh
luna completion bash > ~/.local/share/bash-completion/completions/luna
luna completion fish > ~/.config/fish/completions/luna.fish
```

The documentation is in [`docs/`](docs/index.md): a start in five steps
([`docs/start/`](docs/start/index.md)), a tour of Lua, three projects to
build, how-to guides, the standard library by area, a cookbook and the
reference. `luna --tour` shows it as a site, with the API of
every `@std` module next to it. Developer documentation (specs, the
compiler's design, the error codes) is in [`internals/`](internals/).

## A quick tour

### Projects

`luna init` writes a small, validated `Luna.toml`. Every command finds it from
any subdirectory, and flags override it:

```toml
[package]
name = "hello"
version = "0.1.0"

[build]
entry = "src/main.lua"
output = "dist"
optimize = "speed"                        # speed | size | debug
targets = ["linux/amd64", "linux/arm64"]  # empty = this machine

[test]
paths = ["tests", "src"]
timeout = 60                              # seconds per file
jobs = 0                                  # 0 = one per core
```

The configuration is strict: a typo is an error that names the key
(`Luna.toml: build.targe: unknown key`), never a silent default.

Jobs a project repeats are tasks: `luna task check` runs `fmt`, `lint` and
`test` in order, with no shell and no Makefile (`luna init` writes it).

```toml
[tasks.check]
desc = "What to run before a commit"
depends = ["fmt", "lint", "test"]

[tasks.fmt]
luna = ["fmt", "--check"]
```

A `build.lua` at the root of a project runs first (`luna build`, `luna run`
and `luna test`), and is the only place that can require `@std.build`:

```lua
local build = require("@std.build")

build.module("version", ("return %q"):format(build.package.version))
build.native("fast", build.cc({ sources = { "c/fast.c" } }))
```

### Standard library

Standard modules are imported with `require("@std.<name>")`. `std.<name>` is
accepted too.

```lua
local embed = require("@std.embed")
local json = require("@std.json")
local toml = require("@std.toml")

-- config.toml is read from disk by `luna run`
-- and embedded in the executable by `luna build`
local config = assert(toml.decode(embed.file("config.toml")))

print(json.encode(config.server, {pretty = true}))
```

```console
$ luna build main.lua
built main (linux/amd64, speed) 332 KB in 8.0 s
  lua: main.lua + 0 modules · @std: embed, json, toml · embedded: 1 file, 60 B
```

| Module | What it does |
|---|---|
| `@std.fs` | Files and directories: read/write (atomic), open files and std streams, stat, list, walk, glob (`**`), copy, remove, links, temp files. Replaces `io` |
| `@std.process` | Run programs without a shell: run/output/spawn/exec, pipes without deadlocks, timeouts that stop the whole tree, Ctrl-C forwarded |
| `@std.path` | Lexical paths: join, normalize, dirname, basename, ext, relative |
| `@std.env` | Variables (`expand`), cwd, platform, home and XDG directories |
| `@std.time` | Wall and monotonic clocks, sleep, durations (`"1h30m"`), RFC 3339 and strftime |
| `@std.json` | JSON: `null`, `[]` vs `{}`, exact 64-bit integers, JSONC (comments, trailing commas), JSON Lines, errors with line and column |
| `@std.toml` | TOML 1.1: decoding (tomlc17), deterministic encoding, dates, 64-bit integers |
| `@std.yaml` | YAML with the 1.2 Core Schema (no `no` → false surprises): anchors that share tables, merges, tags, several documents; block-style encoding |
| `@std.xml` | XML (expat): trees, a streaming parser, small XPath queries, writing; safe against entity attacks |
| `@std.csv` | RFC 4180 CSV: records and headers, streaming rows, dialects, encoding |
| `@std.ini` | INI files: sections, comments, duplicate keys; edits that keep every other line as written |
| `@std.dotenv` | `.env` files: quotes, escapes, `${VAR}` expansion, loading into the environment |
| `@std.html` | HTML as browsers parse it (lexbor): CSS selectors, changes, serialization, escaping |
| `@std.markdown` | CommonMark + GitHub's extensions (md4c) to a tree and to HTML, safe by default; front matter |
| `@std.template` | Templates in Lua with `<% %>` tags: escaped by default, includes and layouts, inputs typed for LuaLS |
| `@std.text` | Strings: split, trim, pad, wrap, dedent, slug, case conversion, Levenshtein, diff |
| `@std.fmt` | Formatting: `format` with any value, `inspect`, sizes, numbers, ordinals, plurals, text tables |
| `@std.semver` | Semantic versions and npm-style ranges |
| `@std.mime` | MIME types from mime-db: by extension, by type, charsets |
| `@std.shlex` | Shell-style splitting and quoting |
| `@std.embed` | Files embedded at build time: `embed.file(path)`, `embed.files(patterns…)` |
| `@std.crypto` | Hashes, HMAC, HKDF/PBKDF2/Argon2id, authenticated encryption (XChaCha20-Poly1305, ChaCha20-Poly1305, AES-GCM), Ed25519, X25519, ECDSA and RSA keys in PEM/DER |
| `@std.password` | Argon2id password hashes with OWASP's parameters, bcrypt verification, `needs_rehash` |
| `@std.random` | Reproducible generators (the same sequence on every target), the system's CSPRNG, choice, shuffle, sample, weighted |
| `@std.uuid` | UUID v4 and v7 (RFC 9562), ULIDs, parse and validate |
| `@std.encoding` | hex, base64, base32, base58, ascii85, varint, quoted-printable, percent; strict decoders that say where input is wrong |
| `@std.hash` | CRC-32/32C/64, Adler-32, FNV-1a, MurmurHash3, xxHash (XXH3), one-shot and streaming |
| `@std.utf8` | Lua 5.3's `utf8` plus terminal width, truncate, case mapping and folding, NFC/NFD (Unicode 17) |
| `@std.bytes` | Binary data: Lua 5.3's `pack`/`unpack`, buffers, readers |
| `@std.int64` | Exact 64-bit integers, signed and unsigned |
| `@std.bit` | Bitwise operations (LuaJIT's `bit`) |
| `@std.tablex` | Tables: map/filter/reduce, deep copy and equality, merge, slice, group, sort by key (stable), get/set paths |
| `@std.iter` | Lazy iterators that chain: map, filter, take, zip, chunk, enumerate… |
| `@std.collections` | Set, OrderedMap, Deque, Heap, LRU cache, Counter, DefaultTable |
| `@std.class` | Classes: inheritance, `super`, metamethods that subclasses inherit, properties; typed for LuaLS |
| `@std.schema` | Validate and coerce data (configuration, JSON): types, defaults, unions, messages with paths |
| `@std.math` | Rounding, clamp, statistics (mean, median, percentiles, stddev), exact sums, gcd/lcm |
| `@std.pattern` | Glob matching (`**`, braces, classes), the same matcher as `fs.glob` and `@std.embed` |
| `@std.serialize` | Lua values to Lua source and back, safely (no code runs while loading) |
| `@std.datetime` | Dates, local times and zoned times with IANA's tzdata embedded: arithmetic, gaps and folds, ISO weeks, format and parse |
| `@std.peg` | LPeg and its `re` module: grammars that parse anything |
| `@std.regex` | Perl-compatible regular expressions (PCRE2 with its JIT): named groups, Unicode, replacements, limits instead of hangs |
| `@std.signal` | Unix signals handled from Lua, safely (at the next safe point of the program) |
| `@std.url` | URLs as browsers parse them (the WHATWG URL Standard): parse, resolve, build, query strings, percent-encoding |
| `@std.net` | TCP, Unix and UDP sockets (multicast), DNS, IP addresses and networks, interfaces; buffered lines with limits, timeouts, happy eyeballs; with `async` other tasks run while it waits |
| `@std.compress` | `@std.compress.gzip`, `.zlib`, `.deflate`, `.brotli`, `.zstd`: in one call or a piece at a time (flush for streaming responses), a binary carries only the formats it uses; decompression stops at a limit (64 MiB by default), so a "bomb" cannot eat the memory |
| `@std.tls` | TLS 1.2 and 1.3 clients and servers (Mbed TLS), verified against the system's roots by default: SNI, ALPN, mTLS, pinning, resumption, STARTTLS; reads and writes exactly as a `net` connection |
| `@std.http` | HTTP for both sides, a module per side: `@std.http.server` (routing, a context per request, HTTP/1.1 and 2, WebSocket, SSE, files and ranges, uploads, workers and reloads without dropping connections), `@std.http.client` (pooled, HTTP/2, cookies, redirects, retries, proxies, streaming), `@std.http.middleware` (logging, CORS, CSRF, sessions, JWT, rate limits, caching, compression, static files, a reverse proxy…), `@std.http.acme` (certificates from Let's Encrypt, renewed while serving) |
| `@std.archive` | tar (plain, gzip, zstd) and zip: extract, create, list, or entry by entry over a file, a string or a stream; extraction refuses what would leave the destination (`..`, links out, setuid) and stops at limits |
| `@std.sqlite` | SQLite 3.54 in one call: rows as tables, values bound by rule (never pasted), transactions that roll back whole and never stay open, savepoints, SQL functions in Lua, backups while in use; foreign keys, WAL and a busy timeout by default, and an `untrusted` mode for SQL or files from elsewhere |
| `@std.sql` | Databases without writing SQL: tables declared in Lua, chained queries, relations loaded in batches, transactions that roll back on any failure, migrations inside the binary, `sync`/`diff` for schema changes (destructive ones only when asked), a ready `db` command for your CLI; SQLite included, other databases through drivers |
| `@std.async` | Tasks without function colors: groups, timeouts and cancellation by scopes, channels and `select`, threads; `time.sleep`, processes, `fs.watch` and keys wait without stopping the other tasks |
| `@std.color` | Colors: hex/RGB/HSL, mixing and contrast, styles made once, themes, colors that adapt to a light or dark terminal, gradients |
| `@std.tty` | Terminals: size, colors that respect `NO_COLOR`, styles, raw mode that is always restored, keys, cursor, hyperlinks |
| `@std.log` | Structured logging: levels, named loggers, text or JSON Lines, configured from `LUNA_LOG` |
| `@std.i18n` | Programs in the user's language: catalogs by locale, placeholders, plurals for every CLDR language, and a check that keeps translations complete and about as wide as their English |
| `@std.cli` | Command-line programs: flags typed for LuaLS, commands as values, help, suggestions, config files, shell completions and man pages; prompts, spinners, progress bars |
| `@std.test` | Tests: `test`, `describe`, `each`, deep `eq`, `raises`; skip/todo/only, hooks, snapshots, spies, mocks, fake time |
| `@std.bench` | Benchmarks with warmup and statistics, run with `luna test --bench` |
| `@std.cc` | Drive the C compiler from Lua (`luna run` only) |

Every function that can fail returns `nil, message, code`, Go style: use
`assert(...)`, or branch on a stable code (`if code == "not_found" then`).

Planned: a GUI and more, for the beta ([roadmap](#status)).

### HTTP

```lua
local server = require("@std.http.server")
local mw = require("@std.http.middleware")

local app = server.app()
app:use(mw.logger(), mw.recover())
app:get("/hello/:name", function(c) return c:json({hello = c:param("name")}) end)
app:websocket("/echo", function(ws)
    for data in ws:messages() do ws:send(data) end
end)
assert(app:listen(":8080"))
```

```lua
local client = require("@std.http.client")
local res = assert(client.fetch("https://example.com/api", {timeout = 10}))
print(res.status, res:json().name)
```

### Databases

```lua
local sql = require("@std.sql")

local users = sql.table("users", {
    id = sql.id(),
    email = sql.text{unique = true},
    role = sql.enum({"reader", "admin"}, {default = "reader"}),
    password_hash = sql.text{hidden = true, null = true},   -- never selected or logged
})
local posts = sql.table("posts", {id = sql.id(), author_id = sql.ref("users"), title = sql.text()})
users:has_many("posts", posts, "author_id")

local db = assert(sql.open("sqlite:app.db", {schema = {users, posts}}))
assert(db:sync())                     -- or db:migrate(files) in production
local ana = assert(db:insert(users, {email = "ana@x.org"}))
assert(db:insert(posts, {author_id = ana.id, title = "Hello"}))
for _, u in ipairs(assert(db:all(users:where{role = "reader"}:with("posts")))) do
    print(u.email, #u.posts)
end
```

### Concurrency

`@std.async` runs tasks while the program waits, with code that reads top
to bottom: a function that waits has the same signature in a task and out
of one, and waits pass through `pcall` and coroutines.

```lua
local async = require("@std.async")
local process = require("@std.process")

-- Three programs at once; one that fails cancels the others.
local results = async.group(function(g)
    for _, dir in ipairs({"a", "b", "c"}) do
        g:spawn(function() return assert(process.run({"make"}, {cwd = dir})).code end)
    end
end)
print(async.timeout(5, async.signal, "TERM") or "no TERM in 5 s")
```

### Tests

Files named `*_test.lua` or `test_*.lua` are discovered automatically. Each
file runs in its own process, several at once, and a file that hangs is
stopped at its timeout. The output does not depend on `-j`, and every
failure is listed again at the end:

```lua
local test = require("@std.test")
local greet = require("greet")

test.describe("greet", function()
    test("by name", function()
        test.eq(greet.hello("Luna"), "Hello, Luna!")
    end)
end)
```

```sh
luna test                       # the project's tests
luna test tests/api_test.lua    # one file
luna test -j 8 --timeout 10     # 8 files at a time, 10 s each
luna test --filter "greet"      # tests whose name matches a Lua pattern
luna test --update-snapshots    # accept the new values of test.snapshot
luna test --bench               # run the benchmarks (*_bench.lua) instead
```

### Lint and error codes

`luna lint` runs LuaLS (compiled by luna, never one from the host) with
luna's own lints on top, in Clippy's groups: `correctness` fails,
`suspicious`, `style`, `complexity`, `perf` and `annotations` warn,
`pedantic` is off. It knows `@std`'s types, so a misspelled function of a
module or an argument of the wrong type is found before the program runs:

```console
$ luna lint
error[L1002]: Undefined field `raed`.
  --> src/main.lua:3:10
   |
 3 | print(fs.raed("notes.txt"))
   |          ^^^^
   |
   = note: `undefined-field` (correctness): `luna --explain L1002`

luna lint: 1 error(s), 0 warning(s) in 1 file(s)
```

```sh
luna lint -D warnings src       # every warning an error (CI)
luna lint -A style --format short
luna lint --fix                 # the fixes marked safe, then what is left
luna --explain L2050            # what a code means, with an example and its fix
```

The linter also runs where it costs nothing to a working program:
`luna build` refuses a program with error-level lints (`--no-lint` builds
anyway), and a failing `luna run` or `luna test` adds what the linter
finds on the failing line. Levels go in `Luna.toml`'s `[lint]`;
`LUNA_LINT=off` turns it off. Every code is listed in
[`internals/errors.md`](internals/errors.md).

### Formatting

`luna fmt` writes Lua in one style (2 spaces, 120 columns, double
quotes, parentheses on every call), strict as gofmt: the same code always
comes out the same way. The formatter is EmmyLuaCodeStyle, inside the
LuaLS luna compiles; a project changes any option in `Luna.toml`, and
luna writes `.editorconfig` so editors agree.

```sh
luna fmt                 # rewrite the project (needs a Luna.toml)
luna fmt src/ a.lua      # anywhere: only what is named
luna fmt --check         # CI: list what would change, exit 1
luna fmt - < a.lua       # stdin to stdout, for editors
```

```toml
[fmt]
indent_size = 4
max_line_length = 100
exclude = ["vendor"]
```

### In the editor

`luna lsp` is a language server for any editor: LuaLS with luna's
settings, so the editor shows `luna lint`'s diagnostics as you type (its
codes, levels and `[lint]`), formats with `luna fmt`, offers `--fix`'s
fixes as quick fixes, and knows `@std` and the project's modules. Inside
`@std.template` files (`.lt`) it works on the Lua of the tags, at the
template's own lines and columns. Nothing is configured in the editor
but the command, and nothing is written into the project; a change of
`Luna.toml` applies at once. Helix, Neovim and VS Code:
[`docs/start/editors.md`](docs/start/editors.md).

### Documentation

`luna doc` turns the project's annotated Lua (LuaLS's `---@param`,
`---@return`, `---@class`… and the prose above them) into a static site
in `dist/doc/`: a page per module and type, guides from `docs/`, the
sources, an index and a search by name, text or signature
(`string -> integer`) that works opened from the disk. Every page has
its Markdown beside it, and `llms.txt` indexes them. `luna doc <name>`
answers in the terminal (`luna doc greet.hello`, `luna doc @std.fs.read`),
`luna doc ./hello.lua` documents a file, in a project or not,
`--serve` rebuilds and reloads the pages as you write, and
`--format md|json` writes Markdown or the model. A name needs a project;
files and `@std` work anywhere.

The examples in the docs are tests: `luna test` runs every
```` ```lua ```` block, checks each `-->`, and a failure points at the
comment's line:

```lua
--- Greets someone by name.
---
--- ```lua
--- greet.hello("Ada") --> "Hello, Ada!"
--- ```
---@param name string
---@return string
function greet.hello(name) return "Hello, " .. name .. "!" end
```

`luna doc --fix` writes the values the code gives, `--annotate` the
types LuaLS infers, and the `doc` lints (broken links, missing docs or
examples) run in `luna lint` and the editor. `luna doc @std` lists the
standard library in the terminal (its 416 examples all pass), and
`luna --tour` serves luna's whole documentation as a site: its guides
and that reference. `luna --llms` prints a primer for AI coding agents.

### Watch mode

`luna run --watch` restarts the program when a file **it loaded** changes:
its modules, the files it read with `@std.embed`, `Luna.toml`. Nothing
else triggers it, not `dist/` nor `.git`, and servers that never exit
work too. `luna test --watch` re-runs only the test files that depend on
the change:

```console
$ luna test --watch
tests/greet_test.lua (0.02 s)
  ✓ greets by name

1 test(s) in 1 file(s): 1 passed, 0 failed (0.0 s)
── watching 3 files ──
── src/greet.lua changed: 1 test file ──
tests/greet_test.lua (0.02 s)
  ✓ greets by name

1 test(s) in 1 file(s): 1 passed, 0 failed (0.0 s)
── watching 3 files ──
```

The same watcher is a library: `fs.watch` (inotify, or polling as a
fallback) reports one event per file, so an editor's atomic save is one
`modify`.

### Cross-compilation

```console
$ luna build -t linux/amd64 -t linux/arm64 -t linux/rv64
built dist/hello-linux-amd64 (linux/amd64, speed) 257 KB in 0.1 s
  lua: src/main.lua + 1 module
built dist/hello-linux-arm64 (linux/arm64, speed) 261 KB in 4.7 s
  lua: src/main.lua + 1 module
built dist/hello-linux-rv64 (linux/rv64, speed) 213 KB in 4.6 s
  lua: src/main.lua + 1 module
```

The first build for each target compiles the Lua runtime once and caches it,
so later builds take a fraction of a second.

### C and C++, too

Luna is also a complete Clang, like `zig cc`. It builds static executables for
every supported target, with no system compiler:

```sh
luna cc hello.c -o hello
luna c++ -O2 --target=aarch64-linux-musl app.cpp -o app
```

`ar`, `ranlib`, `objcopy`, `strip`, `nm` and `readelf` are built in as well.
With a symlink named `cc`, `ar`, etc. pointing to `luna`, Luna answers to
that name.

## Status

Luna is **pre-alpha**. What is listed as done works and is tested, but
expect breaking changes.

| | |
|---|---|
| ✅ Done | `luna run` and `luna test` (with `--watch`, snapshots, `--bench`), `luna build` (projects, several targets, reproducible), `luna init`, `luna task`, `luna lint` (LuaLS with luna's lints, `--fix`, error codes, `luna --explain`), `luna fmt`, `luna lsp` (templates too), `luna doc` (a static site, the terminal, doctests, `--serve`), `luna cc`/`c++` and LLVM tools, luna and `@std.cli` in Spanish, Portuguese, French, Italian, Romanian and Catalan (`LUNA_LANG`), 60 `@std` modules (system, data, crypto, text and formats, the toolbox: `regex`, `peg`, `datetime`, `tty`, `cli`, `log`…, `async`, `net`, `url`, `tls`, `compress`, `http`, `archive`, `sqlite`, `sql` and `i18n`), Linux amd64/arm64/rv64, self-hosting |
| 🚧 Next | `tidy` and `add` |
| 🗺️ Planned | the rest of `@std` (a GUI; the beta), Windows, macOS and WebAssembly targets |

Feature specs live in [`internals/specs/`](internals/specs/).

## Building from source

The only host requirements are **[xmake](https://xmake.io)** and **Docker**.
Luna builds its own compiler in a container (Alpine, pinned in
[`scripts/alpine.lock`](scripts/alpine.lock)) and then builds itself with it.

```sh
git clone https://github.com/wux4an/luna
cd luna
xmake                     # ./luna (the first build takes a while)
xmake smoke               # every test, in an empty environment
xmake bundle aarch64      # optional: the linux/arm64 target
xmake bundle riscv64      # optional: the linux/rv64 target
```

`xmake bootstrap` rebuilds Luna with itself and checks that generations 2
and 3 are byte-identical.

## How it works

```
luna (one static executable)
├── frontend (C)     Lua 5.1 VM · @std modules · the command line (Lua, on @std.cli)
│      │  C API, argv-style
└── backend (C++)    Clang driver + cc1 · LLVM · LLD · ar, objcopy, nm…
```

- `luna build` compiles your Lua to bytecode inside Luna and finds `require`s
  and `@std.embed` declarations **on the bytecode**, so comments and strings
  can't fool it. It then links the cached runtime with a generated,
  data-only `main.c`.
- Luna never executes another program: Clang's compile jobs re-run `luna`
  itself, and linking goes to the embedded LLD.
- Target bundles (musl, libc++, compiler-rt) are ordinary sysroots built from
  Alpine packages, so Clang works out paths and link lines itself.

The details, with the decisions behind them, are in
[`internals/compiler.md`](internals/compiler.md).

## FAQ

**Do I need a C compiler, Lua or anything else installed?**
No. Luna's own tests run with an empty environment (`env -i`, no `PATH`) to
prove it.

**Which platforms does it run on?**
Luna itself runs on x86_64 Linux. It builds for Linux amd64, arm64 and
riscv64. Windows, macOS and WebAssembly are planned.

**Which Lua?**
PUC-Rio Lua 5.1.5, unmodified.

## Acknowledgements

Luna stands on [Lua](https://www.lua.org), [LLVM, Clang and LLD](https://llvm.org),
[musl](https://musl.libc.org), [Alpine Linux](https://alpinelinux.org),
[cJSON](https://github.com/DaveGamble/cJSON), [tomlc17](https://github.com/cktan/tomlc17)
and [argparse](https://github.com/cofyc/argparse). The way it ships a compiler
owes a lot to [Zig](https://ziglang.org), and `@std.embed` to Go's `embed`.

## License

[MPL-2.0](LICENSE).

<div align="center">
  <br>
  <a href="https://ko-fi.com/R5R81YESSI"><img height="36" src="https://storage.ko-fi.com/cdn/kofi6.png?v=6" alt="Buy Me a Coffee at ko-fi.com" /></a>
  <p><strong>Write Lua. Ship a binary.</strong></p>
</div>
