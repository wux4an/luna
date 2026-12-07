-- E04xx: `luna build` (targets, compiling, linking) and E05xx: @std.embed.
return {
  {
    code = "E0401",
    name = "invalid-target",
    summary = "a `--target` luna does not know",
    explain = [===[
A target is `os/arch` (`linux/amd64`, `linux/arm64`, `linux/rv64`), an
architecture alone (`arm64`), or a triple
(`aarch64-unknown-linux-musl`). Linux targets use musl.

```lua
-- luna build -t linux/x64 app.lua
```

Use a known name (`amd64` is `x86_64`):

```lua
-- luna build -t linux/amd64 app.lua
```
]===],
  },
  {
    code = "E0402",
    name = "target-not-installed",
    summary = "the target's bundle (its libc and libc++) is not installed",
    explain = [===[
Building for a target needs its bundle in `lib/luna/targets/<triple>/`:
the C library, libc++ and Clang's settings for it. A luna built from
source installs the host's; others are installed on request.

```lua
-- luna build -t linux/rv64 app.lua
```

Install it (in a luna checkout), then build again:

```lua
-- xmake bundle riscv64
```
]===],
  },
  {
    code = "E0403",
    name = "unsupported-target",
    summary = "a target luna knows but cannot build for yet",
    explain = [===[
FreeBSD and WebAssembly are planned (Linux, Windows and macOS are built).
Targets whose Lua bytecode format differs from the host's (32-bit,
big-endian) cannot take the bytecode luna compiles on the host.

```lua
-- luna build -t freebsd/amd64 app.lua
```

Build for a target luna has:

```lua
-- luna build -t linux/amd64 app.lua
```
]===],
  },
  {
    code = "E0404",
    name = "compile-failed",
    summary = "compiling the runtime or a native @std module failed",
    explain = [===[
luna compiles its runtime and the native `@std` modules a program uses
per target, and caches them. A failure here is luna's own (a broken
install, a damaged cache), not the program's: the compiler's message is
printed above.

```lua
-- luna build app.lua   (with a damaged lib/luna/std/)
```

Clear the cache and build again; if it persists, reinstall luna:

```lua
-- rm -rf ~/.cache/luna && luna build app.lua
```
]===],
  },
  {
    code = "E0405",
    name = "link-failed",
    summary = "linking the binary failed",
    explain = [===[
The last step, linking the program with its runtime and modules, failed;
the linker's message is printed above. A missing target bundle or a
damaged cache are the usual causes.

```lua
-- luna build app.lua
```

Clear the cache and build again:

```lua
-- rm -rf ~/.cache/luna && luna build app.lua
```
]===],
  },
  {
    code = "E0406",
    name = "no-cache-dir",
    summary = "no directory for luna's build cache",
    explain = [===[
`luna build` keeps compiled objects in `$LUNA_CACHE_DIR`, else
`$XDG_CACHE_HOME/luna`, else `~/.cache/luna`; none of them is set (an
empty environment).

```lua
-- env -i luna build app.lua
```

Set one of them:

```lua
-- LUNA_CACHE_DIR=/tmp/luna-cache luna build app.lua
```
]===],
  },
  {
    code = "E0407",
    name = "output-over-input",
    summary = "the binary would overwrite the program's source",
    explain = [===[
The output path is the input file itself, usually `-o app.lua`.

```lua
-- luna build app.lua -o app.lua
```

Choose another output:

```lua
-- luna build app.lua -o app
```
]===],
  },
  {
    code = "E0408",
    name = "one-output-many-targets",
    summary = "`-o` with more than one target",
    explain = [===[
`-o` names one file; with several targets each binary is
`<name>-<os>-<arch>` next to the default output.

```lua
-- luna build -t linux/amd64 -t linux/arm64 -o app main.lua
```

Leave out `-o`, or build one target at a time:

```lua
-- luna build -t linux/amd64 -t linux/arm64 main.lua
```
]===],
  },
  {
    code = "E0409",
    name = "native-module-missing",
    summary = "a native @std module's sources are not installed",
    explain = [===[
`luna build` compiles the native `@std` modules from
`lib/luna/std/<name>/`; that directory is missing: a broken or partial
install.

```lua
-- luna build app.lua   (lib/luna/std/json/ removed)
```

Rebuild or reinstall luna (in a checkout: `xmake`):

```lua
-- xmake
```
]===],
  },
  {
    code = "E0410",
    name = "runtime-missing",
    summary = "the runtime's sources are not installed",
    explain = [===[
`lib/luna/runtime/` holds the Lua VM and the runtime every binary is
built with; it is missing from this install.

```lua
-- luna build app.lua   (lib/luna/runtime/ removed)
```

Rebuild or reinstall luna:

```lua
-- xmake
```
]===],
  },
  {
    code = "E0411",
    name = "bad-build-conf",
    summary = "a native module's build.conf is wrong",
    explain = [===[
A native module's `build.conf` (`define`, `include`, `source` lines)
names something wrong: an unknown directive, a bad define, a path out of
the module, a missing file. It is luna's own module: a broken install or
a module being written.

```lua
-- build.conf: sourc deps/lib/a.c
```

Fix the line:

```lua
-- build.conf: source deps/lib/a.c
```
]===],
  },
  {
    code = "E0412",
    name = "lint-errors",
    summary = "the program has error-level lints: luna build stops",
    explain = [===[
Before compiling, `luna build` lints the program (the entry and the
modules it requires). A lint at the error level (`correctness`, or one
raised to `deny`) is a bug the binary would carry: a global nobody
defines, a misspelled field, an argument of the wrong type. They are
printed above the error.

```lua
local fs = require("@std.fs")
print(fs.raed("notes.txt")) -- L1002 undefined-field
```

Fix them, or lower their level in `Luna.toml`'s `[lint.levels]`. To
build anyway: `luna build --no-lint` (or `LUNA_LINT=off`).

```lua
print(fs.read("notes.txt"))
```
]===],
  },
  {
    code = "W0401",
    name = "lint-warnings",
    summary = "the program has warning-level lints",
    explain = [===[
Before compiling, `luna build` lints the program and counts the lints at
the warning level (`suspicious`, `style`, `complexity`, `perf`…). They do
not stop the build; `luna lint` lists them.

```lua
local unused = 1 -- L3001 unused-local
```

```lua
-- remove it, or name it _unused
```
]===],
  },
  {
    code = "E0501",
    name = "embed-invalid-pattern",
    summary = "an `embed.files` pattern that is not valid",
    explain = [===[
`embed.files` takes glob patterns (`*`, `**`, `?`, `[...]`, `{a,b}`); a
set or a brace left open is not one.

```lua
local embed = require("@std.embed")
local pages = embed.files("pages/[*.html")
```

Close it:

```lua
local pages = embed.files("pages/*.html")
```
]===],
  },
  {
    code = "E0502",
    name = "embed-file-many",
    summary = "`embed.file` matched more than one file",
    explain = [===[
`embed.file` embeds one file: its pattern must match exactly one.

```lua
local schema = embed.file("schemas/*.sql")
```

Name the file, or use `embed.files` for several:

```lua
local schema = embed.file("schemas/init.sql")
local all = embed.files("schemas/*.sql")
```
]===],
  },
  {
    code = "E0503",
    name = "embed-bad-path",
    summary = "an embedded file whose path has a character luna cannot embed",
    explain = [===[
Embedded files are written into the binary's C source by path: a path
with a quote, a backslash or a newline cannot be.

```lua
local f = embed.file('data/"odd".txt')
```

Rename the file:

```lua
local f = embed.file("data/odd.txt")
```
]===],
  },
  {
    code = "E0504",
    name = "embed-failed",
    summary = "a file to embed could not be found or read",
    explain = [===[
A pattern given to `embed.file`/`embed.files` matched nothing, or a
matched file could not be read; paths are relative to the file that
declares them.

```lua
local logo = embed.file("img/logo.png") -- the file is assets/logo.png
```

Point at the file from the declaring file's directory:

```lua
local logo = embed.file("assets/logo.png")
```
]===],
  },
  {
    code = "E0505",
    name = "embed-not-literal",
    summary = "an @std.embed call `luna build` cannot read",
    explain = [===[
`luna build` reads `embed.file`/`embed.files` calls in the bytecode: their
patterns must be literal strings, on a literal `require("@std.embed")`
(a local, an upvalue or the chained call). A pattern built at run time
cannot be embedded.

```lua
local embed = require("@std.embed")
local page = embed.file("pages/" .. name .. ".html")
```

Embed the whole set with a literal pattern, then pick at run time:

```lua
local pages = embed.files("pages/*.html")
local page = pages["pages/" .. name .. ".html"]
```
]===],
  },
  {
    code = "E0413",
    name = "module-unsupported-on-target",
    summary = "the program uses an @std module its target's system cannot run yet",
    explain = [===[
Some native `@std` modules need what a system does not give them yet: the
event loop of `@std.async` is epoll's, which only Linux has until the host
ports of macOS and Windows. `luna build` refuses a program that requires one
of them for such a target, with the reason, instead of making a binary that
fails when it runs. The list is in `internals/specs/release-pipeline.md`.

```lua
-- luna build -t macos/arm64 app.lua   (app.lua requires @std.async)
```

Build for Linux, or leave that module out of the program:

```lua
-- luna build -t linux/arm64 app.lua
```
]===],
  },
}
