<div align="center">
  <img src="assets/logo.png" alt="Luna" width="180" />
  <h1>Luna</h1>
  <p><strong>Write Lua. Ship a binary.</strong></p>
  <p>
    <img src="https://img.shields.io/badge/Lua-5.1-2C2D72?logo=lua" alt="Lua 5.1">
    <img src="https://img.shields.io/badge/release-Lucero%200.2.0-informational" alt="Release: Lucero 0.2.0">
    <img src="https://img.shields.io/badge/status-beta-yellow" alt="Status: beta">
    <img src="https://img.shields.io/badge/license-MPL--2.0-brightgreen" alt="License: MPL-2.0">
  </p>
  <p>
    <a href="#install">Install</a> ·
    <a href="#a-short-tour">Tour</a> ·
    <a href="#the-standard-library">@std</a> ·
    <a href="#targets">Targets</a> ·
    <a href="#building-from-source">Build from source</a> ·
    <a href="docs/index.md">Docs</a>
  </p>
</div>

---

Luna is a Lua 5.1 runtime and toolchain in **one static executable**. `luna run`
runs a script right away. `luna build` turns a program into a standalone static
executable, for the machine you are on or for another system, with no VM, no
shared library and nothing to install on the target.

Everything Luna needs is inside it: the Lua VM, the standard library (`@std`)
and a full C/C++ compiler (Clang, LLVM and LLD). It never calls a tool that is
installed on your machine.

Luna is in **beta**. The current release is **Lucero** (0.2.0), the first beta,
and the release where luna itself runs on macOS and Windows. What works is
tested, but commands and `@std` can still change before 1.0. Its notes are in
[`docs/releases/0.2.0.md`](docs/releases/0.2.0.md).

## Install

luna 0.2.0 runs on Linux (amd64, arm64, riscv64), macOS (Apple silicon and Intel)
and Windows (amd64, Windows 10 version 1903 or later).

### The installer

On Linux and macOS:

```sh
curl -fsSL https://lunabox.org/install.sh | sh
```

On Windows, in PowerShell:

```powershell
irm https://lunabox.org/install.ps1 | iex
```

It downloads the release, checks it against the release's `SHA256SUMS`, unpacks it
into `$HOME/.luna` (`%USERPROFILE%\.luna` on Windows) and changes nothing else: it
prints the line to add to your `PATH`. `LUNA_HOME` (or `--prefix DIR`, `-Prefix DIR`
on Windows) chooses another directory, and `LUNA_VERSION` (or `--version V`,
`-Version V`) another release than the latest:

```sh
curl -fsSL https://lunabox.org/install.sh | sh -s -- --prefix ~/tools/luna --version 0.2.0
```

```sh
luna --version
```

```text
luna 0.2.0 Lucero (<commit>)
```

### An archive, by hand

Each release on the [releases page](https://github.com/wux4an/luna/releases/tag/v0.2.0)
has one archive per system and `SHA256SUMS`: `luna-0.2.0-linux-{amd64,arm64,rv64}.tar.gz`,
`luna-0.2.0-macos-{arm64,amd64}.tar.gz` and `luna-0.2.0-windows-amd64.zip`. Download
yours and the checksums, verify, unpack, and put the directory on your `PATH`:

```sh
curl -LO https://github.com/wux4an/luna/releases/download/v0.2.0/luna-0.2.0-linux-amd64.tar.gz
curl -LO https://github.com/wux4an/luna/releases/download/v0.2.0/SHA256SUMS
sha256sum --check --ignore-missing SHA256SUMS   # on macOS: shasum -a 256 --check --ignore-missing SHA256SUMS
tar -xzf luna-0.2.0-linux-amd64.tar.gz
export PATH="$PWD/luna-0.2.0-linux-amd64:$PATH"
luna version
```

The directory holds `luna` (`luna.exe` on Windows) and its `lib/`, which luna finds
next to itself: keep them together. Luna is a static program, so nothing else is
needed. [Install luna](docs/start/install.md) has the Windows commands and the
installers' options.

### From source

The only host requirement is **[xmake](https://xmake.io)**. See
[Building from source](#building-from-source).

## A short tour

`luna init` makes a project that runs, tests and builds right away. The outputs
below are what luna printed when this README was written:

```console
$ luna init hello
created project "hello" in hello
  Luna.toml
  README.md
  .gitignore
  .editorconfig
  .luarc.json
  src/main.lua
  src/greet.lua
  tests/greet_test.lua
  .git/  (an empty git repository)

$ cd hello && luna run
Hello, world!

$ luna test
tests/greet_test.lua (0.05 s)
  ✓ greets by name

src/greet.lua (0.05 s)
  ✓ doc: greet.hello (block 1)

2 test(s) in 2 file(s): 2 passed, 0 failed (0.1 s)

$ luna build
☾ luna build  hello 0.1.0 · speed · linux/amd64
  ✓ resolve     lua: src/main.lua + 1 module
  ✓ compile     1 object
  ✓ link        276 KB
● built hello 0.1.0 in 4.0 s
  dist/hello   276 KB

$ ./dist/hello Luna
Hello, Luna!
```

A single file needs no project: `luna run script.lua`, `luna build script.lua -o script`.
`luna help <command>` explains each command, and `luna --llms` prints a primer for
AI coding agents.

| Command | What it does |
|---|---|
| `luna run [file]` | Runs a script, or the project's entry. `--watch` restarts it when a file it loaded changes. `luna -e '<code>'` and `luna -` run code from the command line or stdin |
| `luna repl` | A REPL that also works on a pipe |
| `luna test [paths]` | One process per test file, in parallel, with timeouts. `--filter`, `-j`, `--watch`, `--update-snapshots`, `--bench`; the examples in the docs are tests too |
| `luna build [file]` | A static executable, from a file or from the project's `[build]`. `-t os/arch` repeats, `-O speed\|size\|debug`; reproducible: the same sources give the same bytes |
| `luna init`, `luna task` | A new project; the `[tasks]` of `Luna.toml` (`luna task check` runs `fmt`, `lint` and `test`) |
| `luna add`, `luna tidy` | Dependencies from git, pinned in `Luna.lock` |
| `luna fmt`, `luna lint`, `luna lsp` | One style; LuaLS's checks and luna's own, in Clippy's groups, with `--fix`; a language server for any editor |
| `luna doc` | Documentation from the annotations, as a site or in the terminal; examples are doctests |
| `luna graph` | The modules a program requires, as a tree, DOT, JSON or SVG |
| `luna bridge` | Code that runs inside another program that embeds Lua |
| `luna cc`, `luna c++`, `ar`, `ranlib`, `objcopy`, `strip`, `nm`, `readelf` | The C and C++ compiler and LLVM's tools, with their usual arguments |
| `luna --explain <code>`, `luna --tour` | What an error code means; luna's documentation served on localhost |

Every error and lint has a code and rustc's layout. Luna knows `@std`'s types, so a
misspelled function is found before the program runs:

```console
$ luna lint
error[L1002]: Undefined field `raed`.
  --> src/main.lua:2:10
   |
 2 | print(fs.raed("notes.txt"))
   |          ^^^^
   |
   = note: `undefined-field` (correctness): `luna --explain L1002`

luna lint: 1 error(s), 0 warning(s) in 1 file(s)
```

`luna task check` is the one command to run before a commit:

```console
$ luna task check
luna fmt: 0 of 3 file(s) would change
▸ lint
luna lint: 0 error(s), 0 warning(s) in 0 file(s)
▸ test
tests/greet_test.lua (0.05 s)
  ✓ greets by name

src/greet.lua (0.05 s)
  ✓ doc: greet.hello (block 1)

2 test(s) in 2 file(s): 2 passed, 0 failed (0.1 s)
```

### Projects

`Luna.toml` is strict: an unknown key is an error that names it, never a silent
default.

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
```

A `build.lua` at the root runs before `luna build`, `luna run` and `luna test`,
like Cargo's `build.rs`. It generates modules and files, compiles C with luna's own
compiler, downloads sources checked by sha256 and runs tools, in a sandbox with
Deno-style permissions:

```lua
local build = require("@std.build")

build.module("version", ("return %q"):format(build.package.version))
build.native("fast", build.cc({ sources = { "c/fast.c" } }))
```

### Files inside the binary

`embed.file("config.toml")` reads from disk under `luna run` and from the
executable after `luna build`. A binary holds only the `@std` modules it requires.

```lua
local embed = require("@std.embed")
local json = require("@std.json")
local toml = require("@std.toml")

local config = assert(toml.decode(embed.file("config.toml")))
print(json.encode(config.server, {pretty = true}))
```

### C and C++, too

Luna is also a complete Clang, like `zig cc`. It builds static executables for
every supported target, with no system compiler:

```sh
luna cc hello.c -o hello
luna c++ -O2 --target=aarch64-linux-musl app.cpp -o app
```

## The standard library

Modules are imported with `require("@std.<name>")`; `std.<name>` is accepted too.
Every function that can fail returns `nil, message, code`, Go style: use
`assert(...)`, or branch on a stable code (`if code == "not_found" then`). Every
public function is documented with an example that runs as a test. `luna doc @std`
lists the modules in the terminal, `luna doc @std.fs.read` shows one function, and
`luna --tour` serves the whole reference as a site. This table is the list that
`luna --llms` prints (the first sentence of each module; some have submodules, such
as `@std.http.server` and `@std.compress.zstd`):

| Module | What it does |
|---|---|
| `@std.archive` | Reads, writes, lists and extracts tar and zip archives through one API |
| `@std.async` | Runs tasks that wait for timers, sockets, channels and signals while others run |
| `@std.bench` | Measures how fast code runs: a warmup, then samples whose mean time per operation, deviation and operations per second are reported |
| `@std.bit` | Bitwise operations on 32-bit values, with the API of LuaJIT's `bit` module |
| `@std.bridge` | Code that runs in a bridge client's box can reach its engine: LÖVE, Cuberite or any program that embeds Lua and has luna's SDK (`luna bridge`) |
| `@std.build` | Tells `luna build` what a project needs before it is built: the script `build.lua` at the root of a project (Cargo's `build.rs`) generates Lua modules and files, compiles C, and runs tools, then the normal build goes on with what it made |
| `@std.bytes` | Reads and writes binary data in strings |
| `@std.cc` | Runs luna's C and C++ compilers from a script, as `luna cc` and `luna c++` do on the command line |
| `@std.class` | Makes classes with single inheritance, mixins and computed properties |
| `@std.cli` | Builds command-line programs, with typed flags, commands, help, completions and prompts |
| `@std.collections` | Data structures that Lua does not have: sets, ordered maps, double-ended queues, priority queues, LRU caches, counters and tables with defaults |
| `@std.color` | Makes and mixes colors, and paints text with them for terminal programs |
| `@std.compress` | Compresses and decompresses strings as gzip, zlib, deflate, brotli or zstd, in one call or a piece at a time with streams |
| `@std.crypto` | Hashes, message codes, key derivation, encryption, signatures and key exchange |
| `@std.csv` | Reads and writes CSV, as RFC 4180 defines it and as spreadsheets send it |
| `@std.datetime` | Calendar dates and times, computed the same way on every machine |
| `@std.dotenv` | Reads `.env` files: `NAME=value` lines, with the quoting and `${NAME}` expansion of docker compose and the dotenv packages |
| `@std.embed` | Declares the files a program needs and reads them |
| `@std.encoding` | Encodes and decodes binary data as text |
| `@std.env` | Reads and changes environment variables, directories, the platform and the process |
| `@std.fmt` | Formats values for people: a `string.format` that takes any value, a readable dump of any value, and small formatters for sizes, numbers, ordinals, plurals and tables |
| `@std.fs` | Reads, writes, lists and watches files and directories |
| `@std.hash` | Fast non-cryptographic hashes and checksums, for tables, sharding and caches |
| `@std.html` | Reads, queries and changes HTML the way a browser reads it |
| `@std.http` | HTTP clients and servers, and the parts they share: status codes, HTTP errors and headers |
| `@std.i18n` | Programs in the user's language: catalogs of translations, the locale read from the environment, placeholders, and plural forms for every language |
| `@std.ini` | Reads and writes INI files: `key = value` lines under `[section]` headers |
| `@std.int64` | Exact 64-bit integers, signed and unsigned |
| `@std.iter` | Lazy iterators that chain: map, filter and take over long or infinite sequences, without building the intermediate tables |
| `@std.json` | Encodes and decodes JSON, and JSON Lines, without losing what JSON can carry: `null`, empty arrays and exact integers |
| `@std.log` | Writes log records: levels, named loggers, fields that stay fields, text for people (colored on a terminal) or JSON Lines for machines |
| `@std.markdown` | Reads Markdown: parses it into a syntax tree, renders the tree as HTML, and reads the front matter of a page |
| `@std.math` | Arithmetic and statistics that Lua's `math` library lacks |
| `@std.mime` | Maps file names to media types, and parses and formats `Content-Type` headers |
| `@std.net` | Opens TCP, Unix and UDP sockets, and resolves names and addresses |
| `@std.password` | Stores passwords correctly, with Argon2id, and checks old bcrypt hashes too |
| `@std.path` | Joins, splits and cleans paths as strings, without touching the disk |
| `@std.pattern` | Matches strings against glob patterns, such as `*.lua` and `src/**/*.{c,h}` |
| `@std.peg` | Parses text with parsing expression grammars: LPeg 1.1's API, unchanged, and the `re` syntax, which writes a pattern as text |
| `@std.process` | Runs other programs, with their arguments as a list and never through a shell |
| `@std.random` | Random numbers: generators that repeat their sequence from a seed, the system's CSPRNG for secrets, and helpers such as [`choice`] and [`shuffle`] |
| `@std.regex` | Perl-compatible regular expressions over UTF-8 text, run by PCRE2 with its JIT |
| `@std.sandbox` | Runs Lua code in a separate Lua state, with limits, and gives the results back as data |
| `@std.schema` | Validates data against a declared shape: configuration files, JSON bodies and command-line flags |
| `@std.semver` | Parses, compares and matches versions with Semantic Versioning 2.0.0 and npm's range language |
| `@std.serialize` | Saves Lua values as Lua source and reads them back, without running code |
| `@std.shlex` | Splits command lines into words, and quotes words, as a POSIX shell reads them, without running a shell |
| `@std.signal` | Runs Lua functions when Unix signals arrive, and sends signals to this process |
| `@std.sql` | Declares tables in Lua and queries them without writing SQL: chained queries that touch the database only when a database runs them, relations loaded without one query per row, one writer at a time, and migrations inside the program |
| `@std.sqlite` | Opens SQLite databases with safe defaults |
| `@std.tablex` | Helpers for tables: keys and values, functional operations over lists and maps, deep copies and equality, merging, slicing, grouping and a stable sort, all of them pure (see below) |
| `@std.template` | Renders text and HTML templates: Lua code between `<% %>` tags, with the values of a table as its variables |
| `@std.test` | Tests in Lua: assertions, groups, hooks, spies and mocks, a fake clock and snapshots |
| `@std.text` | Everyday string work, correct for UTF-8 text and terminal columns |
| `@std.time` | Reads clocks, sleeps, measures durations, and formats and parses dates and times as text |
| `@std.tls` | TLS 1.2 and 1.3 clients and servers, with the safety of a browser by default |
| `@std.toml` | Reads and writes TOML 1.1 documents |
| `@std.tty` | Terminal programs: whether a stream is a terminal and its size, colors that follow the user's settings, raw mode, keys, the cursor and the screen, and hyperlinks |
| `@std.url` | Parses, resolves and builds URLs as browsers do (the WHATWG URL Standard), and works with query strings and percent-encoding |
| `@std.utf8` | Works with UTF-8 text by character, not by byte |
| `@std.uuid` | Creates, parses and checks unique identifiers: UUIDs and ULIDs |
| `@std.xml` | Reads, queries and writes XML documents |
| `@std.yaml` | Reads and writes YAML: the configuration files and manifests that people write by hand |

## Targets

`luna build -t <os>/<arch>` makes static executables for these targets, from any
of them, with no setup:

| Target | Status |
|---|---|
| `linux/amd64`, `linux/arm64`, `linux/rv64` | Built and tested on each target's own machine in CI (riscv64 under qemu) |
| `windows/amd64` | Built and tested on a Windows machine in CI |
| `macos/arm64`, `macos/amd64` | Built and tested on macOS machines in CI |

```console
$ luna build -t linux/arm64 -t windows/amd64 -t macos/arm64
☾ luna build  hello 0.1.0 · speed · 3 targets
  ✓ resolve linux/arm64    lua: src/main.lua + 1 module
  ✓ compile linux/arm64    1 object
  ✓ link linux/arm64       276 KB
  ✓ resolve windows/amd64  lua: src/main.lua + 1 module
  ✓ compile windows/amd64  1 object
  ✓ link windows/amd64     190 KB
  ✓ resolve macos/arm64    lua: src/main.lua + 1 module
  ✓ compile macos/arm64    1 object
  ✓ link macos/arm64       219 KB
● built hello 0.1.0 in 7.7 s
  dist/hello-linux-arm64         276 KB
  dist/hello-windows-amd64.exe   190 KB
  dist/hello-macos-arm64         219 KB
```

**Luna itself runs on Linux, macOS and Windows** (release assets of Lucero, tested on real
machines of each system): `luna run`, `build`, `test`, `lint`, `fmt`, `lsp`, `doc`, `add`, `tidy`, `cc` and the rest, with
LuaLS. A program built for Windows or macOS runs there, and `@std` is correct on both (the limits of each system are in the
[release notes](docs/releases/0.2.0.md)); a build that uses a module its target cannot run is refused with a clear
error (`E0413`), never at run time.

## Building from source

The only host requirement is **[xmake](https://xmake.io)**.

```sh
git clone https://github.com/wux4an/luna
cd luna
xmake                     # ./luna (the first build takes a long time)
xmake smoke               # the tests the changes reach (every test: xmake smoke all)
```

The first build downloads the seed (Alba, checked against the sha256 pinned in
[`scripts/seed.lock`](scripts/seed.lock)), makes luna's backend (LLVM, Clang and
LLD) from Alpine's packages and LLVM's sources, and builds luna with it. There is
also a second path with the same result, written in luna itself: `luna build` in the
repository, with `luna task prepare` and `luna task gen0` before it.

`xmake bootstrap` (or `luna task bootstrap`) rebuilds luna with itself and checks
that generations 2 and 3 are byte-identical.

**Docker** is not needed. It stays as the one way to build luna from nothing, with
no earlier luna (`xmake f --gen0=docker`), and a weekly workflow checks that it
gives the same luna as the seed.

## How it works

```
luna (one static executable)
├── frontend (C)     Lua 5.1 VM · @std modules · the command line (Lua, on @std.cli)
│      │  C API, argv-style
└── backend (C++)    Clang driver + cc1 · LLVM · LLD · ar, objcopy, nm…
```

- `luna build` compiles your Lua to bytecode inside Luna and finds `require`s
  and `@std.embed` declarations **on the bytecode**, so comments and strings
  can't fool it. It then links a cached runtime with a generated, data-only `main.c`.
- Luna never executes another program: Clang's compile jobs re-run `luna`
  itself, and linking goes to the embedded LLD.
- Target bundles (musl, libc++, compiler-rt; Zig's files for Windows and macOS) are
  ordinary sysroots, so Clang works out paths and link lines itself.

The details, with the decisions behind them, are in
[`internals/compiler.md`](internals/compiler.md); the specs of each feature are in
[`internals/specs/`](internals/specs/), and how luna is built and released is
[`internals/specs/release-pipeline.md`](internals/specs/release-pipeline.md).

## Documentation

The documentation is in [`docs/`](docs/index.md): a start in five steps
([`docs/start/`](docs/start/index.md)), a tour of Lua, projects to build, how-to
guides, the standard library by area, a cookbook and the reference. It is also
written in Spanish, Portuguese, French, Italian, Romanian and Catalan, and luna's
own command line is too (`LUNA_LANG`). `luna --tour` serves it as a site next to
the API of every `@std` module. Developer documentation (specs, the compiler's
design, the error codes) is in [`internals/`](internals/).

## FAQ

**Do I need a C compiler, Lua or anything else installed?**
No. Luna's own tests run with an empty environment (`env -i`, no `PATH`) to
prove it.

**Which Lua?**
PUC-Rio Lua 5.1.5, unmodified.

**Is it reproducible?**
`luna build` gives byte-identical binaries for the same sources, whatever path the
project lives in, and luna builds itself to a fixed point (generations 2 and 3 are
the same bytes).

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
