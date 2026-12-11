-- `luna --llms` (internals/specs/luna-cli.md, decision 7): a primer for LLM coding agents, printed on
-- stdout: what luna is, how a project is made and run, where the documentation is and how to read it from
-- a terminal, @std's conventions, and the list of @std's modules. It is plain text for a model, in English
-- only (not passed through `t()`: the i18n check reads only the messages luna prints about itself). The
-- list of modules is not written here: it is read when the primer is printed, from the same sources and
-- with the same functions as `luna doc @std` (luna.cmd.doc.comments), so it cannot go stale. A flag of the
-- app (src/cmd/cmd.lua), handled before @std.cli asks for a command. tests/build/unit/llms_test.lua checks
-- that every command, flag and module the primer names exists.
local fs = require("@std.fs")

local llms = {}

-- The static text up to the documentation's files on this machine.
local HEAD = [==[
# luna: a primer for AI coding agents

## What luna is

- A Lua **5.1** runtime and toolchain in ONE static binary (`luna`). It embeds the Lua VM, a standard
  library (`@std`, about 60 modules) and a C/C++ compiler (Clang + LLD). It never calls tools installed on
  the host (no gcc, no make).
- `luna run` runs Lua; `luna build` turns a Lua program into a standalone static executable (linux/amd64,
  linux/arm64, linux/rv64, windows/amd64, macos/arm64, macos/amd64); `luna test`, `luna lint`, `luna fmt`, `luna lsp` and `luna doc` are the rest of
  the toolchain; `luna add` and `luna tidy` manage dependencies. `luna cc` / `luna c++` are a full C/C++
  compiler.
- It is NOT LuaJIT, Lua 5.2+ or 5.4: the language is exactly Lua 5.1 (see Gotchas). There is no package
  manager of its own to install: dependencies are named with `luna add` (below); the batteries are `@std`.
- Output follows the locale (en, es, pt, fr, it, ro, ca). Set `LUNA_LANG=en` to get English.
- Exit codes: 0 ok, 1 the command failed (a test failed, a lint was denied, a user error), 2 a usage error.

## Projects

`luna init [dir] [--name n] [--no-git]` creates a project and never overwrites a file:

```
Luna.toml             the project marker and its settings
src/main.lua          the entry: luna run and luna build start here
src/greet.lua         a module the entry requires (with a documented example)
tests/greet_test.lua  a test written with @std.test
README.md  .gitignore  .editorconfig  .luarc.json
```

`Luna.toml` has the tables `[package]` (required: `name`, `version`; optional `description`), `[build]`
(`entry` = "src/main.lua" or false for no Lua program, `output` = "dist", `optimize` = speed | size | debug,
`targets` = ["linux/amd64"], `script` = "build.lua" or false, `allow` = permissions of the build script),
`[test]` (`paths` = ["tests", "src"], `timeout` = 60 seconds, `jobs` = 0 meaning one per core), `[tasks.<name>]`
(`desc`, `script` = a Lua file, `luna` = luna's own arguments, `depends` = tasks to run first, `env`), `[dependencies]` (name = requirement, written by `luna add`), `[lint]`
(`enabled`, `exclude`, `globals`, `levels`), `[bridge]` (`std`, `modules`: `luna bridge`), `[fmt]` (any option of the formatter, `exclude`,
`sort_requires`) and `[doc]`. Unknown tables and keys are errors. Reference: `guide.reference.toml.md`
among the guides (see below).

A project's `build.lua` (Cargo's `build.rs`) runs before `luna build`, `luna run` and `luna test`: with
`require("@std.build")`, which exists only there (it is listed below like any module, but a program or a test that requires it fails), it generates Lua modules and files (`build.module`,
`build.file`), compiles C with luna's compiler (`build.cc`, `build.native`, `build.executable`), runs tools
(`build.run`), downloads sources checked by sha256 (`build.fetch`), installs files (`build.install`) and says what it made (`build.summary`). It runs
in a sandbox and reruns only when what it read changed; network, any program to run (luna and the ones the
script built too: they run with your rights), environment variables and reads outside the project are permissions (`--allow-net`, `--allow-run`, `--allow-env`, `--allow-read`, `-A`,
`--no-prompt`, or `allow` in `[build]`). `luna test` builds each test file that requires a native module of `build.lua` into a program (benchmarks and doctests cannot load one). Guide:
`guide.guides.build-script.md`.

The root of a project is the nearest directory with a `Luna.toml` at or above the entry's directory. Inside
a project `require("greet")` finds `src/greet.lua`: modules are found from the entry's directory and its
`lib/` directory, nothing else is on `package.path`.

| Command | What it does | Needs a Luna.toml? |
|---|---|---|
| `luna run [file] [args]` | runs a script; without a file, the project's entry. `--watch` restarts it when a file it loaded changes. `luna run -- args` passes arguments to the entry. The script sees `arg` and `...` | only without a file |
| `luna -e <code> [args]`, `luna - [args]` (also `luna run -`) | runs the code on the command line, or the program on standard input (`echo 'print(1)' \| luna -`), as `luna run <file>` runs a file: same runtime, exit code and `@std`; `arg[0]` is `-e` or `-`, the chunks are named `(command line)` and `stdin`, modules come from the current directory (a project's root and dependencies too, `build.lua` never runs) | no |
| `luna test [paths]` | runs `test_*.lua` and `*_test.lua` files (one process per file, in parallel) and the project's doctests. `--filter 'group > name'` (a Lua pattern), `-j N`, `--timeout S`, `--watch`, `--update-snapshots`, `--bench` | no (`[test] paths`, else `.`) |
| `luna build [file] [-t os/arch]... [-O speed\|size\|debug] [-o out] [-q]` | a static executable; with no file, the project's `[build]`. `-t` repeats (several targets give `<output>/<name>-<os>-<arch>`). Reproducible. Lints the program first and REFUSES error-level lints (`--no-lint` skips that) | only without a file |
| `luna graph [file] [--format tree\|grouped\|dot\|json\|svg\|treemap] [--layout down\|right\|radial] [--style box\|dot] [-o out] [--std] [--deps] [--sizes] [--focus module] [--depth N]` | how the program's modules fit, from the literal `require`s `luna build` finds (nothing is run): a tree (the default, with `↑` for a repeat and `↺` for a cycle), a grouped view, DOT, JSON (`version`, `nodes` (with `truncated`, `generated` or `missing` when they hold), `edges` with lines, `cycles`; the format for agents), an SVG or a treemap of what each module adds to a binary. `--sizes` adds what each module weighs and what removing it saves, `--focus` shows what a module depends on and what uses it, `--deps` the packages of `Luna.lock`, `--depth N` what is N requires from the entry; it never fetches (a dependency that is not on disk is `not fetched`). Without a file, the project's entry | only without a file |
| `luna lint [paths] [-W/-A/-D x] [--fix] [--format pretty\|short\|json] [--list]` | LuaLS's checks plus luna's own, grouped like Clippy (correctness, suspicious, style, complexity, perf, pedantic, annotations, doc). `-D warnings` turns warnings into errors. Silence one place with `---@diagnostic disable-next-line: <name>` | without paths, yes |
| `luna fmt [paths] [--check]`, `luna fmt -` | formats Lua in luna's style (2 spaces, 120 columns, double quotes; `[fmt]` overrides it). `-` filters stdin to stdout. `--check` exits 1 if a file would change | without paths, yes |
| `luna repl` | the REPL. On a pipe it reads entries line by line (an entry ends when Lua can compile it; blank lines inside an open block are kept), prints each expression's values as the terminal would (lists of records as tables, `_` and `_1`… hold the last result), shows errors with their code and the entry's traceback, keeps top-level `local`s for the next entries, waits a top-level `@std.async` task, and exits 0, or 1 when the last entry failed: `printf 'local x = 2\nx * 21\n' \| luna repl`. Bare `luna` starts it on a terminal, with its own editor (colours as you type, several lines, Emacs keys, history, Ctrl-R, Tab completes names, `require` strings and fields with a menu and signature hints from luna doc's model); `-q` skips its welcome and goodbye; `--timeout <seconds>` stops an entry that takes longer (a waited task that never ends would hold a pipe session for ever). Commands, on a terminal or a pipe, are one line starting with `:`: `:help`, `:doc <name>`, `:load <file>`, `:reload [module]`, `:reset`, `:clear`, `:quit`. In a project the modules are found as `luna run` finds them (entry directory, `lib/`, dependencies, the modules `build.lua` generates; the entry is not run). The code runs in a `@std.sandbox` box | no |
| `luna bridge init [dir]`, `serve [--dev] [--detach]`, `add <libs>`, `bundle [-t os/arch]` | symbiosis with engines that embed Lua (any program with `os` and `io`: a game engine, a server): the engine's scripts `require("luna")` (an SDK of core Lua that `init` writes into `luna/init.lua`) and reach `@std` through a luna host running beside the engine: `luna.std.json.encode(x)`, `luna.setup()` then `require("@std.json")`, handles for what cannot be copied (`luna.std.sqlite.open(path)` gives a connection whose methods are calls), `luna.call("mod.fn", …)` into the modules of `bridge/`, `luna.run(code)`, `luna.async` + `luna.update()`, `luna.expose(name, fn)` for luna-side code to call the engine with `@std.bridge`'s `bridge.engine.name(…)`, `luna.use("<package>/<module>")` for the engine-side file of a bridge package added with `luna bridge add` (its `<module>/engine.lua`; the package's luna side is an ordinary module). The host is a process per app, a box per engine instance; the SDK starts it by itself (`luna.config{server = "auto"}`). `--dev` reloads the luna-side modules and logs calls; `bundle` builds the host as a binary with only the @std modules the scripts use | yes |
| `luna task [names] [--dry-run] [-- args]` | runs the `[tasks]` of `Luna.toml` one at a time, each after its `depends` and once; without names it lists them. A task runs a Lua file (`script`) or luna itself (`luna = ["test"]`), never a shell. A new project has `luna task check` (fmt --check, lint, test) | yes |
| `luna lsp` | language server on stdio for editors (LuaLS with luna's lints, style and `@std`); the editor starts it | no |
| `luna doc ...` | documentation from the annotations, see the next section | for the project's own names |
| `luna cc`, `luna c++`, `luna ar`, `luna ranlib`, `luna objcopy`, `luna strip`, `luna nm`, `luna readelf` | the C/C++ compiler and LLVM's tools, with their usual arguments | no |

`luna completion bash|zsh|fish` prints a shell completion script; `luna version` the version.

## Dependencies

- `luna add github.com/rxi/json.lua` (a git repository, Go style, no scheme; dependencies are git only).
  `@version`, `@commit` and `@latest` follow a name. It writes `[dependencies]` in `Luna.toml`, pins exact files in `Luna.lock` (commit both) and
  mirrors the modules into `.luna/deps/` (gitignored). `require("json")` then works in `luna run`, `test`,
  `build`, `lint` and `lsp`.
- `luna tidy` makes both files true to the code: it resolves what the lock lacks, removes dependencies nothing
  requires and fetches missing files; `luna tidy --check` changes nothing and exits 1 if anything would.
  A required module that no dependency gives is E1202: name its source with `luna add`; luna never guesses.
- No git program, no network beyond HTTPS downloads; `--offline` or `LUNA_OFFLINE=1` forbids it (E1207).
  A dependency's `build.lua` (C modules included) runs in the build sandbox when the project builds, runs or
  tests, with `--allow-*` or `-A` for what it asks. Exit code 1 and an error code (E12xx, `luna --explain`)
  say what failed.

## Reading the documentation (do this instead of guessing an API)

Everything is documented from the Lua annotations (`---@param`, `---@return`, `---@class` and the `---`
comments above a definition). From a terminal, as Markdown:

```
luna doc @std                     the modules of @std, one line each (the list is at the end of this primer)
luna doc @std.fs                  one module: summary, topics, every function with signature and examples
luna doc @std.fs.read             one name: signature, returns, errors, examples
luna doc @std.compress.gzip       a submodule is written the same way (@std.http.server, @std.archive.zip)
luna doc greet.hello              a name of the project's own code (needs a Luna.toml)
luna doc src/greet.lua            the documentation of a file (with or without a project)
luna --explain E0719              what an error (E), warning (W) or lint (L) code means, with an example and its fix
luna --explain undefined-global   the same, by name; `luna lint --list` lists every lint with its code
luna <command> --help             flags and examples of one command; `luna --help` lists the commands
luna --tour                       for humans: serves luna's guides and @std's reference as a site on localhost
```

Every error luna prints has a code (`E0701`, `L1001`): run `luna --explain <code>`. Read
`luna doc @std.<module>` before using a module: signatures, option tables and error codes are exact, and
its examples are tested.
]==]

-- The static text from the files of the documentation to the list of modules.
local MIDDLE = [==[

## @std essentials

- Import with `local fs = require("@std.fs")`; `std.fs` is an accepted alias. Submodules: `@std.http.server`.
  Never require `luna.*` modules: they are luna's internals and are not available in built programs.
  `luna build` finds `require`s by their literal string only: `require(name)` is not followed.
- **Error convention**: a function that can fail returns `nil, message, code`, with `code` a stable string
  (`not_found`, `exists`, `permission`, `invalid`, `timeout`...). Check it or wrap it: `local data = assert(fs.read(path))`.
  Programming errors (wrong argument types, unknown options) raise instead. Iterators yield their errors as items.
- Use `@std.fs` instead of `io` for files (`io` still works, but `fs` has the codes, directories, temp files,
  atomic writes, glob and watch). Also `@std.path`, `@std.env`, `@std.process` (spawn and run programs),
  `@std.time`.
- **Async**: `@std.async` has tasks, groups, channels, `select`, timeouts and threads. There is no loop to
  start: the main code is a task, and a wait (`async.sleep`, a socket read, a process wait) in main code runs
  the others until it ends. `async.spawn(fn)` starts a task; `async.all(f, g)` runs and waits;
  `async.timeout(seconds, fn)` returns `nil, message, "timeout"` when time passes. Modules wait through
  async only when the program has required `@std.async`. A wait inside a `for` iterator of a task is an error.
- **Tests**: `local test = require("@std.test")`. `test("name", function() ... end)`, `test.describe(name, fn)`,
  `test.each(cases, fn)` (each case is a table, `case.name` names it), assertions `test.eq(got, expected)`
  (deep), `test.neq`, `test.ok(value)`, `test.fail`, `test.raises(fn, "text")` (the text is searched
  literally), `test.skip`, `test.todo`, `test.only`, hooks `before_each` / `after_each` / `before_all` /
  `after_all`, and `test.snapshot`, `test.spy`, `test.mock`, `test.fake_time`. A test runs where it is
  declared and the file needs no runner call. Each file is its own process: files share no state.
- **Embedding files** in a binary: `local embed = require("@std.embed")`; `embed.file("schema.sql")` or
  `embed.files("static", "templates/*.html")`. The arguments must be literal strings, relative to the calling
  file, on the value of a literal `require("@std.embed")`. A `luna build` binary reads only embedded files.
- **Templates** (`@std.template`, `<% %>` tags) cannot `require`: pass modules in through `opts.helpers`.
- **Documentation and doctests**: a `---` comment above a function is its documentation (Markdown). A
  ```` ```lua ```` block in it is an example that `luna test` RUNS (`-->` compares a value or what `print`
  writes; `lua no-run` skips it). Annotate public functions with `---@param name type description` and
  `---@return type name description`, and tables with `---@class`/`---@field`; keep an annotation block
  directly above its function. These annotations are also what `luna lint` and the editor check.

## The modules of @std

Generated from the sources when this primer is printed. Ask for one with `luna doc @std.<module>`.

]==]

-- The static text after the list of modules.
local TAIL = [==[

## Gotchas

- **Lua 5.1 only.** No `goto`, no integer type, no `//`, no bitwise operators (`& | ~ << >>`), no `<const>`
  or `<close>`, no `table.unpack` / `table.pack` / `table.move`, no `utf8` library, no integer division
  (use `math.floor(a / b)`). Use `unpack(t)`, `loadstring(code)` (`load` takes a function), `setfenv` /
  `getfenv`, `#t`, `%` and `^`. For bits use `@std.bit` (LuaJIT's API), for UTF-8 `@std.utf8`.
- Numbers are doubles, exact up to 2^53. For IDs, offsets, nanoseconds or 64-bit hashes use `@std.int64`:
  its values are **userdata**, not numbers, so `x < 10` raises: write `x < int64(10)` or `x:lt(10)`.
- `luna build` lints first and refuses error-level lints (undefined globals, wrong types, ...); fix them,
  or lower a lint in `[lint.levels]`, or pass `--no-lint`. `luna run` and `luna test` explain a failing
  run with the lint that matches (`--no-lint` turns it off).
- `luna fmt` and `luna lint` without paths, and `luna doc <name>`, fail with a code when there is no
  `Luna.toml` here or above; pass paths (`luna fmt .`) or run `luna init`.
- `luna test` starts one process per file: global state is not shared, a crash or a timeout fails the
  file, and the output is printed per file in discovery order. Fixtures that fail on purpose must not be
  named `*_test.lua` or `test_*.lua`.
- A program built with `luna build` has `@std` linked in, only for the modules it requires, and loads
  nothing from disk: `require` of a file that is not found by a literal string at build time fails when the
  binary runs.
- `luna run` runs the script in a state of its own; the project's `src/` is on `package.path` through the
  entry's directory. Do not rely on the current directory for `require`.
- luna itself runs on Linux, macOS and Windows. A target is `os/arch`: `linux/amd64`, `linux/arm64`,
  `linux/rv64`, `windows/amd64`, `macos/arm64`, `macos/amd64` (Wasm is not available yet), and any host can
  build for any of them. Linux binaries are static musl ones; every `@std` module is available for every
  target (`luna build` refuses a module a target lacks with E0413, and none is refused today). What differs
  per system is small: Windows has no symbolic links or POSIX modes, no `USR1`/`USR2`, no descriptor passing
  (`@std.http` servers with `workers` do not run) and its Unix sockets are streams only; macOS has a polling
  `fs.watch` and only compiler-rt's builtins (no sanitizer, coverage or profile runtimes); C++ is not available
  for the Windows and macOS targets. A hello world is about 260 KB.
- Never guess a function's name or an option: `luna doc @std.<module>` first. A wrong option name raises.

## Workflow

```
luna init hello && cd hello       # a project that already runs, tests and builds
luna doc @std.json                # look up what you need before writing code
# edit src/*.lua; write the doc comment and an example with each public function
luna run                          # or: luna run --watch
luna test                         # tests/*_test.lua and the doctests; luna test --filter 'greet > name'
luna task check                   # what a new project defines to run before a commit; luna task lists the tasks
luna lint                         # fix what it reports; luna lint --fix applies the safe fixes
luna fmt                          # luna's style; luna fmt --check in a script
luna build -O size                # dist/hello, a static binary; add -t linux/arm64 to cross-build
luna --explain <code>             # whenever an error or lint has a code
```
]==]

---The `@std` module name of a file under the library's `@std/` directory (`fs.lua` is `@std.fs`,
---`archive/tar.lua` `@std.archive.tar`), or nil for an internal part. `rel` is the path relative to it.
---@param rel string
---@return string?
local function library_name(rel)
  local rest = rel:match("^(.+)%.lua$")
  if not rest or ("/" .. rest .. "/"):find("/internal/", 1, true) or rest:match("_env$") then return nil end
  return "@std." .. rest:gsub("/", ".")
end

---Every `.lua` file under `dir` as paths relative to it, sorted; fetched dependencies and hidden
---directories are skipped.
---@param dir string
---@param prefix? string
---@param out? string[]
---@return string[]
local function lua_files(dir, prefix, out)
  out = out or {}
  prefix = prefix or ""
  for _, name in ipairs(fs.list(dir) or {}) do
    local path = dir .. "/" .. name
    if fs.is_dir(path) then
      if name ~= "deps" and not name:match("^%.") then lua_files(path, prefix .. name .. "/", out) end
    elseif name:match("%.lua$") then
      out[#out + 1] = prefix .. name
    end
  end
  return out
end

---The first sentence of a module's top comment, as `luna doc @std` shows it (the model's own functions
---read it), or "".
---@param file string
---@return string
local function summary_of(file)
  local comments = require("luna.cmd.doc.comments")
  local text = fs.read(file) or ""
  local lines = {}
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do lines[#lines + 1] = line end
  local block = comments.leading(lines)
  return block and comments.summary(comments.parse(block).prose) or ""
end

---The modules of @std, sorted by name, each `{name = "@std.fs", summary = "..."}`: from luna's own
---sources when it runs inside its repository (`src/std`), else from the library installed beside it
---(the same two sources as `luna doc @std`). A directory listing and one small read per module: no
---LuaLS, so it takes milliseconds and works on a cold cache. `@std.build` is in the installed library as
---`@luna/build.lua` (the editor gives it to the build script alone), so it is added from there.
---@param library? string a LuaLS library directory (`@std/` and `@luna/` in it) to read instead of the installed one
---@return {name: string, summary: string}[]
function llms.modules(library)
  local model = require("luna.cmd.doc.model")
  local source = not library and model.std_source()
  local root, name_of, build_file
  if source then
    root, name_of = source, model.std_source_name
  else
    library = library
      or (function()
        local home = require("luna.cmd.lib.luals").home()
        return home and home .. "/luna/library"
      end)()
    root = library and library .. "/@std"
    name_of = library_name
    build_file = library and library .. "/@luna/build.lua"
  end
  local list = {}
  for _, rel in ipairs(root and lua_files(root) or {}) do
    -- The source tree names a module's own file `fs/fs.lua`; the library `fs.lua`.
    local name = name_of(rel)
    if name then list[#list + 1] = { name = name, summary = summary_of(root .. "/" .. rel) } end
  end
  if build_file and fs.is_file(build_file) then
    list[#list + 1] = { name = "@std.build", summary = summary_of(build_file) }
  end
  table.sort(list, function(a, b) return a.name < b.name end)
  return list
end

---The documentation's files on this machine, as Markdown lines (the site luna's build wrote in
---`<prefix>/lib/luna/docs/`), or "" when it is not installed.
---@return string
local function doc_files()
  local dir = require("luna.internal").prefix() .. "/lib/luna/docs"
  if not fs.is_file(dir .. "/llms.txt") then return "" end
  local lines = {
    "",
    "Luna's whole documentation is also on disk as Markdown, in " .. dir .. "/ :",
    "",
    "- `" .. dir .. "/llms.txt`: the index (every guide and module with its one-line summary and a link to",
    "  its `.md` file in the same directory: `guide.start.hello.md`, `std.fs.md`, `std.fs.read.md`).",
  }
  if fs.is_file(dir .. "/llms-full.txt") then
    lines[#lines + 1] = "- `" ..
      dir .. "/llms-full.txt`: all of it in one very large file; search it with grep, do not read it whole."
  end
  lines[#lines + 1] = "- A project's own `luna doc` site (`dist/doc/` by default) has the same `llms.txt` for its code."
  return table.concat(lines, "\n") .. "\n"
end

---The primer.
---@return string
function llms.text()
  local out = { HEAD, doc_files(), MIDDLE }
  for _, m in ipairs(llms.modules()) do
    out[#out + 1] = "- `" .. m.name .. "`" .. (m.summary ~= "" and " - " .. m.summary or "") .. "\n"
  end
  out[#out + 1] = TAIL
  return table.concat(out)
end

---Prints the primer on `out` (stdout).
---@param out file*
---@return integer exit code
function llms.run(out)
  out:write(llms.text())
  out:flush()
  return 0
end

return llms
