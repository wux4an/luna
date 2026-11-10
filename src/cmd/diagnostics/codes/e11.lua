-- E11xx: build.lua (internals/specs/build-script.md).
return {
  {
    code = "E1101",
    name = "build-script-failed",
    summary = "build.lua stopped with an error",
    explain = [===[
`luna build`, `luna run` and `luna test` run the project's `build.lua`
before they build. The script ran, and it stopped: it raised an error,
called `build.fail`, or its process ended before it finished (for
example, it was killed). The message names the script's file and line.

```lua
-- build.lua
local build = require("@std.build")
error("the data directory is missing")
```

Fix what the message says, then run the command again. A script that
needs a file checks for it, and says what to do:

```lua
-- build.lua
local build = require("@std.build")
local fs = require("@std.fs")
if not fs.is_dir("data") then
  error("create the data directory first: mkdir data")
end
```
]===],
  },
  {
    code = "E1102",
    name = "build-permission",
    summary = "build.lua needs a permission it does not have",
    explain = [===[
`build.lua` runs in a sandbox: it reads the project's files and luna's,
writes only under `build.out`, and has no network, no programs and no
environment variables. Anything more is a permission, as in Deno. When the
script reaches for something it was not given, the operation fails with
this code, and the message says what to pass to grant it.

Running any program is the `run` permission: `run:luna` for luna itself,
`run:<name>` for a program the script built and for a host program. A
program runs with your rights, outside the sandbox. A header, an `#embed`
file or a source that the compiler reads outside the project needs
`read:<path>` too.

```lua
-- build.lua
local fs = require("@std.fs")
print(fs.read("/etc/hostname"))   -- nil, "reading /etc/hostname is not allowed…", "permission"
```

Give the permission for the command (`--allow-read=/etc`), or for the
project in `Luna.toml`:

```lua
-- Luna.toml
-- [build]
-- allow = ["read:/etc"]
```
]===],
  },
  {
    code = "E1103",
    name = "build-sandbox",
    summary = "build.lua tried something its sandbox never allows",
    explain = [===[
`build.lua` runs in a sandbox. Some things are not a permission to give:
loading bytecode, `debug`, `package.loadlib`, `io.popen`, `os.execute`,
`getfenv`, `setfenv`, `dofile`, `loadfile`, the clock and randomness
(they are fixed, so the same inputs give the same outputs), the `@std`
modules that reach the system (`process`, `net`, `env`, `time`…), luna's
own modules, writing anywhere but `build.out`, and the compiler flags that
could read or write a file (`-o`, `-MF`, `-I`, `-include`, `@file`,
`-Xclang`, `-Wl,-Map=`…: use `includes`, `defines` and `std`). The sources
of `build.cc` are C and C++ (`.c`, `.cc`, `.cpp`, `.cxx`): assembly
(`.s`, `.S`) and headers are not, and neither is inline assembly that
reads a file (`.incbin`, `.include`) or builds other directives from
pieces (`.macro`, `.rept`, `.irp`): the assembler reads files that
the compiler's dependency list does not show. The script stops with this
code and the name of what it reached for.

```lua
-- build.lua
io.popen("date")
```

Use what the build offers instead: `build.env` for a variable,
`build.run` for a program it may run, `build.file` and `build.module` for
what the script generates.

```lua
-- build.lua
local build = require("@std.build")
build.file("stamp.txt", "built")
```
]===],
  },
  {
    code = "E1104",
    name = "build-module-clash",
    summary = "build.lua generates a module that a source file has the name of",
    explain = [===[
`build.module(name, source)` adds a Lua module to the program. If the
project's sources already have a file for that name (next to the entry,
or in its `lib/`), `require` would find one of them first, and the
other would never be used. luna refuses the build instead of choosing.

```lua
-- build.lua generates "version", and src/version.lua exists
-- build.module("version", "return 1")
```

Rename the generated module, or remove the source file.

```lua
-- build.module("generated_version", "return 1")
```
]===],
  },
  {
    code = "E1105",
    name = "build-script-missing",
    summary = "`[build] script` names a file that does not exist",
    explain = [===[
`[build] script` of `Luna.toml` gives the build script's path, relative
to the project's root. Without it, `build.lua` is used when it exists.
A script that is named and missing is an error, not a project without
a script.

```lua
-- Luna.toml
-- [build]
-- script = "tools/build.lua"   (there is no tools/build.lua)
```

Create the file, correct the path, or write `script = false` to run no
script.

```lua
-- Luna.toml
-- [build]
-- script = false
```
]===],
  },
  {
    code = "E1106",
    name = "build-c-failed",
    summary = "a C or C++ step of build.lua failed",
    explain = [===[
`build.cc`, `build.archive` and `build.executable` run luna's own
compiler, archiver and linker. When one of them fails, the build stops;
the messages above are the compiler's own, and this error names the step.

```lua
-- build.lua
local build = require("@std.build")
build.cc({ sources = { "c/fast.c" } })   -- c/fast.c has a syntax error
```

Fix what the compiler says, then run the command again. A step that
fails only for one target can be told apart with `build.target`:

```lua
-- build.lua
local build = require("@std.build")
if build.target.arch == "x86_64" then
  build.cc({ sources = { "c/fast_x86.c" } })
end
```
]===],
  },
  {
    code = "E1107",
    name = "build-name-twice",
    summary = "build.lua uses a module name twice",
    explain = [===[
A native module declared with `build.native` is required by its name, as
a Lua module is. Two native modules, or a native module and a generated
Lua module, cannot have the same name: `require` could return only one.
Names that make the same `luaopen_` symbol (`a.b` and `a_b`) and the names
of Lua's own libraries (`os`, `string`, `io`…) clash too.

```lua
-- build.lua
local build = require("@std.build")
build.native("fast", build.cc({ sources = { "c/a.c" } }))
build.native("fast", build.cc({ sources = { "c/b.c" } }))   -- E1107
```

Give each one its own name:

```lua
-- build.lua
local build = require("@std.build")
build.native("fast_a", build.cc({ sources = { "c/a.c" } }))
build.native("fast_b", build.cc({ sources = { "c/b.c" } }))
```
]===],
  },
  {
    code = "E1108",
    name = "build-native-not-loadable",
    summary = "a native module of build.lua cannot be loaded in a benchmark or a doctest",
    explain = [===[
A native module made by `build.native` is linked into a program: luna is
a static binary and loads no shared objects. `luna build` links it into
the binary, `luna run` of a project builds that program (for the host,
in debug) and runs it, and `luna test` does the same for each test file
that requires one. Benchmarks (`luna test --bench`) and doctests run
inside luna itself, so one of them that requires a native module gets
this error.

```lua
-- bench/fast_bench.lua
local bench = require("@std.bench")
bench("fast", function()
  require("fast")   -- E1108 in luna test --bench
end)
```

Measure the native module through a program: `luna run` one, or build
it and run it. A test file may require it (`luna test`), and what a
benchmark or an example needs to load can be Lua:

```lua
-- bench/fast_bench.lua
local bench = require("@std.bench")
bench("the wrapper", function()
  local fast = require("fast_wrapper")   -- Lua, made by build.module
end)
```
]===],
  },
  {
    code = "E1109",
    name = "build-hash-mismatch",
    summary = "a file that build.fetch downloaded has another hash",
    explain = [===[
`build.fetch` takes the SHA-256 of the file it downloads. The bytes it got
do not have that hash, so nothing was kept or used: the build stops. The
message has both hashes.

```lua
-- build.lua
local build = require("@std.build")
build.fetch({ url = "https://example.org/lib-1.2.tar.gz", sha256 = "0000000000000000000000000000000000000000000000000000000000000000" })
```

If you trust the new file, take the hash from the message (or from the
project that publishes it) and put it in `sha256`. If you did not expect
it, do not: the file changed behind the URL.

```lua
-- build.lua
local build = require("@std.build")
build.fetch({ url = "https://example.org/lib-1.2.tar.gz", sha256 = "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08" })
```
]===],
  },
  {
    code = "E1110",
    name = "build-no-entry",
    summary = "the project has no Lua entry",
    explain = [===[
`[build] entry = false` says the project has no Lua program: only its
build script runs, and it installs what it made. `luna run` needs a
program, so it stops. `luna build` with no entry also needs a build script.

```lua
-- Luna.toml
-- [build]
-- entry = false
```

Run the program it builds some other way, or give the project an entry:

```lua
-- Luna.toml
-- [build]
-- entry = "src/main.lua"
```
]===],
  },
  {
    code = "E1111",
    name = "build-module-outside",
    summary = "@std.build is required outside build.lua",
    explain = [===[
`@std.build` is the build script's: it exists only in `build.lua` (and in
the modules that script requires, while the script runs). A program that
requires it would fail as it loads it, so `luna build` refuses it, and
`luna run` and `luna test` raise the same message.

```lua
-- src/main.lua
local build = require("@std.build")   -- E1111 in luna build
print(build.mode)
```

Do the work in `build.lua` and hand the result to the program as a
module (`build.module`), or a file (`build.file`):

```lua
-- build.lua
local build = require("@std.build")
build.module("mode", ("return %q"):format(build.mode))
```
]===],
  },
  {
    code = "E1112",
    name = "build-install-link",
    summary = "luna build would write through a link",
    explain = [===[
`luna build` writes the binary, and `build.install(path, dest)` copies a
file the script made (under `dest`), into the project's output directory
(`[build] output`, `dist` by default). If the output directory, or a
directory of `dest` below it, is a link, the write would land wherever the
link leads, which may be outside the project: a repository can commit a
link named `dist` that points at `$HOME`. luna refuses, and writes nothing. (A directory given with `-o` is
the user's choice and may be a link; only what is under it is checked.)

```lua
-- dist is a link to ~/elsewhere (ln -s ~/elsewhere dist)
local build = require("@std.build")
build.install(build.out .. "/tool", "bin/tool")   -- E1112 in luna build
```

Remove the link and let luna make `dist` (`rm dist`), or choose a directory
of the project that is a real one in `[build] output`:

```lua
-- Luna.toml
-- [build]
-- output = "out"
```
]===],
  },
  {
    code = "E1113",
    name = "build-source-date-epoch",
    summary = "SOURCE_DATE_EPOCH is not a whole number of seconds",
    explain = [===[
`SOURCE_DATE_EPOCH` fixes the date a build sees: `os.time()` in `build.lua`
and `__DATE__`, `__TIME__` and `__TIMESTAMP__` in the C it compiles. It
must be a whole number of seconds since 1970, in plain digits, between 0
and 253402300799 (the end of the year 9999): no sign, fraction, exponent,
hexadecimal or spaces (`nan`, `1e9`, `0x10`, `-1`). An empty one is the
same as none. A project with a build script fails with this code at the
start, before the script runs.

```lua
-- SOURCE_DATE_EPOCH=1e9 luna build
local build = require("@std.build")   -- E1113
```

Write the seconds in digits:

```lua
-- SOURCE_DATE_EPOCH=1000000000 luna build
local build = require("@std.build")
print(os.time())   -- 1000000000
```
]===],
  },
  {
    code = "W1101",
    name = "build-script-warning",
    summary = "build.lua reported a problem and went on",
    explain = [===[
The script called `build.warn(message)`. The build goes on; the message
shows where the script said it.

```lua
-- build.lua
local build = require("@std.build")
build.warn("the table is empty")
```

Fix what the message says, or remove the call if it is not a problem.
]===],
  },
  {
    code = "W1102",
    name = "build-editor-copy-skipped",
    summary = "the editor's copy of what build.lua made was not written",
    explain = [===[
luna keeps a copy of the modules and files `build.lua` made in
`.luna/build/`, so the editor, `luna lint` and `luna doc` can read them.
When `.luna`, or `.luna/build`, is a link (or a file), luna does not empty
or write it: the link could lead anywhere, and a project you cloned may have
committed it. The build itself is not affected.

```lua
-- .luna is a link to ~/elsewhere (ln -s ~/elsewhere .luna): the copy is
-- not written, and `require("version")` in the editor has no types
local build = require("@std.build")
build.module("version", "return 1")
```

Remove the link (`rm .luna`) if you want the editor's copy; the next
command writes it.
]===],
  },
}
