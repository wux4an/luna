---
title: Run code before the build
order: 120
---

# Run code before the build

A project can have a `build.lua` at its root. `luna build` runs it before it builds the program, as Cargo runs `build.rs`. The script generates Lua modules and files, compiles C with luna's own compiler, downloads sources, runs tools and says what to link. Then the build goes on with what the script made.

The script uses [`@std.build`], which exists only in `build.lua`. The examples below are shown as they are written in that file, so their blocks do not run in the tests.

## When the script runs

`luna build`, `luna run` and `luna test` run `build.lua` first, in project mode. `luna run app.lua` and `luna build app.lua` never run it, and `luna lint`, `luna doc` and `luna lsp` read what the last run generated.

`luna build` runs the script once for each target. `luna run` and `luna test` run it for this machine, in `debug` mode.

The script runs again only when something it read has changed: a file it read, the files a C source includes, an environment variable, a permission it was given or refused, `build.lua` itself, luna, the target, the mode, `SOURCE_DATE_EPOCH` or `[build]`. Otherwise luna reuses the results. A file that only a tool reads, such as a schema, needs `build.input("schema.sql")`.

To use another file, or none, set `script` in `Luna.toml`:

```toml
[build]
script = "tools/build.lua"
```

`script = false` runs no script.

## Generate a module and a file

`build.module` adds a Lua module to the program. `build.file` adds a file that [`embed.file`] reads as `@build/<path>`:

```lua ignore
local build = require("@std.build")

build.module("version", ("return %q"):format(build.package.version))
build.file("banner.txt", "built by luna\n")

if build.target.os == "linux" then
  build.module("platform", 'return "linux"')
end
```

The program calls `require("version")` and `embed.file("@build/banner.txt")`. They work the same in `luna run`, `luna test` and a built binary. The module cannot have the name of a module in your sources: that is the error `E1104`.

`build.target` is what the program is for, and `build.host` is the machine that runs the build. To shape the program, use `build.target`.

## Compile C into a native module

`build.cc` compiles C and C++ with luna's compiler, for the target or, with `host = true`, for this machine. `build.native` links the objects into the program as a module:

```lua ignore
local build = require("@std.build")

local objects = build.cc({ sources = { "c/fast.c" }, defines = { "FAST=1" } })
build.native("fast", objects)
```

The C file exports `luaopen_fast`, and the program calls `require("fast")`. A program that does not require the module does not contain it. Objects are cached by what the compiler reads, so a second run compiles nothing.

The compiler follows the rules of the script. It writes only in luna's cache, and a file it reads (a header, an `#embed` file, a source) outside the project needs `read:<path>` (`E1102`). `flags` takes only flags that cannot name a file: warnings (`-W<name>`), optimization (`-O`), code-generation options of `-f` (`-fPIC`, `-fvisibility=hidden`, `-fno-strict-aliasing`…), `-m`, `-g`, `-D`, `-U` and `-std`. Any other flag (`-o`, `-MF`, `-include`, `-I`, `@file`, `-fproc-stat-report=…`) is refused (`E1103`): use `includes`, `defines` and `std`. A source can ask with `__has_include` whether a file outside the project exists; it learns nothing more. A source is C or C++ (`.c`, `.cc`, `.cpp`, `.cxx`): assembly files, and inline assembly with `.incbin`, `.include`, `.macro` or `.rept` (the assembler reads files that the dependency list does not show), are refused (`E1103`).

luna is a static binary and loads no shared objects, so a native module is linked into a program. `luna build` links it. `luna run` builds the project for this machine in `debug` mode, and runs that program. `luna test` does the same for each test file that requires a native module (directly or through a module of `src/`): it builds that file into a program for this machine in `debug` mode, and runs it with the same report, filter, timeout and snapshots. Files that require none run inside luna as always. Only benchmarks (`--bench`) and doctests cannot load a native module (`E1108`). A test file's `require`s are found when the program is built, as `luna build` finds them: a name written as a string. A `package.path` the file changes, or a name it computes, is not followed. These programs are linked one at a time, even with `-j`.

## Run tools and download sources

`build.run` runs luna itself, a program the script built, or a program of the host. Each needs the `run` permission, below. It uses no shell. `build.executable` links a tool, and `inputs` names the files only the tool reads:

```lua ignore
local build = require("@std.build")

local objects = build.cc({ sources = { "tools/gen.c" }, host = true })
local gen = build.executable({ name = "gen", objects = objects, host = true })
local result = assert(build.run(gen, { "--table" }, { inputs = { "data.csv" } }))
build.module("table", "return " .. ("%q"):format(result.stdout))
```

`build.fetch` downloads a file once. You give the SHA-256 of the file, and luna checks it before anything uses the bytes. A file with another hash stops the build (`E1109`). The file is kept by its hash, so a second build does not download it again. A script reads only what it fetched, not what other projects fetched:

```lua ignore
local build = require("@std.build")

local dir = assert(build.fetch({
  url = "https://example.org/lib-1.2.tar.gz",
  sha256 = "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
  extract = { strip = 1 },
}))
build.native("lib", build.cc({ sources = { "c/glue.c" }, includes = { "c" } }))
```

## Give permissions

The script runs in a sandbox. Its own code reads the project and the files of luna's installation that a compiler reads (its headers and the runtime's), and writes only in `build.out`; luna writes what the script asks for (`build.module`, `build.file`, `build.install`) and the editor's copy, never through a link. Anything more is a permission, as in Deno:

| Permission | Allows | Flag |
|---|---|---|
| `net` | `build.fetch` of an `http` or `https` URL | `--allow-net` |
| `run:<name>` | `build.run` of luna (`run:luna`), of a program the script built (`run:<its name>`) or of a host program | `--allow-run=<name>` |
| `env:<NAME>` | `build.env("NAME")` | `--allow-env=<NAME>` |
| `read:<path>` | reading under that directory | `--allow-read=<path>` |

The flags of `--allow-run`, `--allow-env` and `--allow-read` take a comma-separated list, and allow everything of their kind when they have no value. `-A` allows everything. Give the permissions a project always needs in `Luna.toml`:

```toml
[build]
allow = ["net", "run:docker"]
```

When the script needs a permission that you did not give and luna runs on a terminal, luna asks. `y` allows that access for this command, `n` refuses it, and `A` allows every access of that kind for this command. Nothing is remembered. Without a terminal, or with `--no-prompt`, the access is refused, and the message names the flag and the `allow` entry that give it (`E1102`).

The sandbox confines the Lua script itself: it reads the project and the files of luna's installation that a compiler reads (its headers and the runtime's), and writing outside `build.out` is refused (`E1103`). A program that you allow to run, luna and the programs the script built included, runs with your rights, outside the sandbox: with `run:luna` the script can run any luna command, such as `luna cc -o /anywhere`. Compiling with `build.cc` needs no permission, and the compiler follows the rules of the script.

`allow` in the `Luna.toml` of a project you clone gives its permissions without asking. Read `[build]` and `build.lua` before you run a project that is not yours.

## Build with no Lua program

A project can be only its build script. Set `entry = false`, and `luna build` runs the script and installs what it made into `dist/`, or into the directory of `-o`:

```toml
[build]
entry = false
```

```lua ignore
local build = require("@std.build")

local objects = build.cc({ sources = { "c/tool.c" } })
local tool = build.executable({ name = "tool", objects = objects })
build.install(tool, "bin/tool")
```

`luna run` has no program to run in such a project (`E1110`). `build.install` and the binary itself do not write through a link: a `dist` that is a link, or a directory of the destination that is one, is refused (`E1112`).

## Say what you made

`build.summary` tells luna what the script made. luna writes it as the last line of the build, in its own style and language:

```lua ignore
build.summary({ made = "site", count = 12, unit = "pages", into = "dist", link = "dist/index.html" })
```

```text
● built site: 12 pages in dist
  dist/index.html
```

`made` is needed. `count` (a whole number), `unit`, `into` and `link` are optional text. `message` replaces luna's sentence, and the fields fill its `{braces}`:

```lua ignore
local color = require("@std.color")

build.summary({
  made = "site", count = 12, unit = "pages", into = "dist",
  message = "{made} ready: " .. color.paint("{count}", { fg = "green" }, 16) .. " {unit} in {into}",
})
```

Colors reach a terminal and are dropped in a pipe or with `NO_COLOR`. The script cannot ask the terminal for its depth, so give `color.paint` one. Every other control character is dropped. `build.summary` is data and needs no permission. Call it once: a second call, a field that does not exist or a wrong type is an error. Without it, a build with no Lua program says how many files it installed.

## Use the generated modules in the editor

The last run also copies the modules and files to `.luna/build/` in the project. `luna lint`, `luna doc` and `luna lsp` read them there, so `require("version")` has its types without running the script. `luna init` adds `.luna/` to `.gitignore`. The editor offers `@std.build` only in the build script. With several targets, it holds the last target's modules. It is not written through a link: if `.luna` is a link, luna says so (`W1102`) and leaves it alone.

## Keep the build reproducible

The same sources give the same binary, from any directory. The generated modules are named `@build/<name>.lua`, and the objects are compiled with luna's prefix maps. The script cannot read the clock or the random numbers: `os.time()` is `SOURCE_DATE_EPOCH`, or 0, and the random numbers are fixed. C sources see the same: `__DATE__`, `__TIME__` and `__TIMESTAMP__` are that date. `tostring` of a table or a function shows a number, not an address; the order of `pairs` over keys that are not strings is not fixed, so do not let it decide what the script generates. `SOURCE_DATE_EPOCH` is a whole number of seconds in digits; anything else is `E1113`.

## What can go wrong

- The script stopped with an error: the message has the line of `build.lua` (`E1101`).
- A C step failed: the compiler's messages come first (`E1106`).
- `@std.build` was required outside the build script (`E1111`).

## See also

- [Compile C with luna cc](native.md): use the compiler by hand.
- [Ship files inside the binary](embed.md): read the files the script generates.
- [Configure a project](config.md): the `[build]` table.
