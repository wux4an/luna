# Spec: `build.lua`

Status: **approved** (2026-11-09), not implemented. Roadmap: after `luna task` (item 4).

## Objective

A project puts a `build.lua` at its root and `luna build` runs it first,
as Cargo runs `build.rs`: it generates Lua modules and files, compiles C
and C++ with luna's own compiler, downloads pinned sources, runs tools
and says what to link. Then the normal build goes on with what it made.

It must be able to build luna itself (what `xmake.lua` does today) once
luna's repository becomes a luna project, while xmake keeps working.

Safe by default: the script runs sandboxed, and anything more (network,
a host program, an environment variable) is a permission, asked on the terminal as Deno does (`-A` gives them all) or given ahead in `Luna.toml`.

## The model (Cargo's)

- `<root>/build.lua` (or `[build] script = "path"`; `script = false`
  turns it off). Only in project mode; `luna run <file>` and
  `luna build <file>` never run it.
- `luna build`, `luna run` and `luna test` run it before they build,
  for the target and mode being built. `luna build` builds for its
  `--target`s and `-O` (once per target); `run` and `test` execute on
  this machine, so they always build for the host in `debug` mode (they
  take no `--target`/`-O`). `lint`, `doc` and `lsp` never run it: they read what the last
  run generated (below).
- It is a plain script, run top to bottom in a child luna (its own Lua
  state and process: an error or `os.exit` cannot reach the driver). A
  failure stops the command with its message and `build.lua:line`.
- **When it reruns:** luna records what the script read (every file
  through `@std.fs`, every glob's listing, every environment variable,
  every module it required, `build.lua` itself) and its results. The
  next command reruns the script only when one of those, luna itself,
  the target, the mode, `SOURCE_DATE_EPOCH` or `[build]` changed; otherwise
  it reuses the results. No `rerun-if-changed` lines to forget; `build.input(path)`
  declares what only a tool reads.
- Expensive work inside it (`build.cc`, `build.fetch`) is cached by
  content on its own, so a rerun is cheap.

## `@std.build`

Only inside `build.lua`:

- `require("@std.build")` anywhere else raises
  (``@std.build exists only in build.lua``), in `luna run`, `luna test`
  and the script's own requires alike; `luna build` refuses a program
  that requires it; `luna lint` reports it.
- The editor never offers it elsewhere: `luna lsp` (and `lint`, `doc`)
  give LuaLS `@std.build`'s annotations only for the project's build
  script, so completion, hover and `require` suggestions show it there
  and nowhere else. (How: kept out of the `@std` library LuaLS reads, and
  resolved by luna's LuaLS plugin only for that file; checked by a spike
  first.)

### What the script knows

| Field | Meaning |
|---|---|
| `build.target` | `{ os, arch, triple }` of the target being built (`luna build -t linux/arm64` gives `linux`, `arm64`): what the program is for |
| `build.host` | `{ os, arch, triple }` of the machine running the build: what the script and its tools run on. The same as `build.target` unless cross-compiling; code that shapes the program uses `build.target` (Cargo's `cfg!(target_os)` trap) |
| `build.mode` | `"speed"`, `"size"` or `"debug"` |
| `build.root` | the project's root |
| `build.out` | its output directory (per target and mode, in luna's cache); the only place it writes |
| `build.package` | `[package]` of `Luna.toml` |
| `build.jobs` | how many jobs it may run at once |
| `build.env(name)` | an environment variable (permission `env:<NAME>`; recorded) |

### What the script does

| Call | Does |
|---|---|
| `build.module(name, source)` | a generated Lua module: `require(name)` finds it in `luna run`, `luna test` and the binary alike, chunkname `@build/<name>.lua` |
| `build.file(path, content)` | a generated file in `build.out`; `@std.embed` reaches it as `@build/<path>` |
| `build.cc(spec)` | compiles C/C++ with luna's compiler for `build.target` (or `host = true`): `{ sources, defines, includes, flags, std }` → objects, cached by content; reproducible flags added by luna |
| `build.archive(name, objects)` | a static archive in `build.out` |
| `build.native(name, objects)` | links them into the program as the native module `name` (`luaopen_<name>`), required like `@std`'s natives, only when the program requires it |
| `build.executable(spec)` | links an executable: `{ name, objects, libraries, flags }` (luna's linker, static); for tools (`host = true`) and for C programs such as luna itself |
| `build.run(program, args, opts)` | runs a program: one this script built, `luna` itself, or one granted by `run:<name>`; `opts.inputs` and `opts.cwd`; no shell |
| `build.fetch(spec)` | downloads `{ url, sha256, extract }` once into luna's cache (permission `net`); the hash is checked before anything uses it |
| `build.install(path, dest)` | copies a file it made to the command's output (`dist/` or `-o`) |
| `build.input(path)` | declares a file only a tool reads, so a change reruns the script |
| `build.warn(message)`, `build.fail(message)` | a warning, or an error that stops the build |

Example:

```lua
local build = require("@std.build")

build.module("version", ("return %q"):format(build.package.version))

local objects = build.cc({ sources = { "c/fast.c" }, defines = { "FAST=1" } })
build.native("fast", objects)

if build.target.os == "linux" then
  build.module("platform", 'return "linux"')
end
```

### A project with no Lua entry

A `build.lua` can be the whole build: `[build] entry = false` and
`luna build` runs only the script, which installs what it made
(`build.executable` + `build.install`). That is how luna's repository
builds luna.

## Generated files in the editor

What the script generates lives in luna's cache, where the editor does
not look. So the last run's modules and files are also copied to
`<root>/.luna/build/` (gitignored; `luna init`'s `.gitignore` gets
`.luna/`): `lint`, `doc` and `lsp` read them there, so
`require("version")` of a generated module has its types and no
"module not found" in the editor, without running the script.

## The sandbox

The script runs in a Lua state luna builds for it:

- Reads only under the root, `build.out`, luna's `lib/luna` and `lib/clang`
  (the headers and runtime a compiler reads: decision 35, not the rest of
  the prefix) and the fetch cache entries it fetched (by hash); its own
  code writes only under `build.out`. (luna
  writes what the script asks for through `build.module`, `build.file` and
  `build.install`, the fetch cache, and the editor's copy: never through a
  link, decision 31.)
- No network, no programs but luna and the ones it built, no environment
  variables (the child starts with an empty environment).
- No `package.loadlib`, no `debug`, no bytecode in `load`/`loadstring`
  (Lua 5.1 bytecode escapes the VM), no `io.popen`, `os.execute`.
- No clock or randomness: `os.time()` and the time functions return
  `SOURCE_DATE_EPOCH` (or 0), random seeds are fixed, `__DATE__`,
  `__TIME__` and `__TIMESTAMP__` of C are that date too, and `tostring`
  shows no address, so the same inputs give the same outputs (the order of
  `pairs` over keys that are not strings is the only thing not fixed).
- **Permissions, as Deno's.** Each kind of access beyond the default is
  a permission:

  | Permission | Allows | Flag |
  |---|---|---|
  | `net` | `build.fetch` (only fetch: no sockets) | `--allow-net` |
  | `run:<name>` | `build.run` of `luna` (`run:luna`), of a program the script built (`run:<its name>`) or of a host program found on `PATH` | `--allow-run[=name,…]` |
  | `env:<NAME>` | `build.env("NAME")` | `--allow-env[=NAME,…]` |
  | `read:<abs path>` | reading under that directory | `--allow-read[=path,…]` |

  - Given ahead in `Luna.toml` (`[build] allow = ["net", "run:docker"]`)
    or by the flags of `luna build`, `luna run` and `luna test`;
    `-A`/`--allow-all` gives every permission.
  - Otherwise, when the script first needs one and luna runs on a
    terminal, luna **asks**, as Deno does (on stderr, the script waiting):

    ```
    ┏ ⚠️  build.lua requests run access to "docker".
    ┠─ Requested by `build.run()` at build.lua:12.
    ┠─ Learn more at: luna --explain E1102
    ┠─ Run again with --allow-run to bypass this prompt.
    ┗ Allow? [y/n/A] (y = yes, allow; n = no, deny; A = allow all run permissions) >
    ```

    `y` allows that one access for this command, `n` denies it (the
    script gets the refusal), `A` allows every access of that kind for
    this command. Nothing is remembered: what should last goes in
    `[build] allow`.
  - Without a terminal (CI, a pipe), nothing is asked: an access not
    granted is refused, with the flag and the `allow` entry that would
    grant it (`--no-prompt` does the same on a terminal).
  - A denied operation fails with its code and message, which the script
    may catch (`nil, message, "permission"`, @std's convention).
- It is a sandbox of the language, not of the system: it confines the Lua
  script itself. Any program granted `run` (luna and the programs the
  script built included) runs with the user's rights, outside the
  sandbox, and the prompt says so. The guide says so too, and that
  `allow` in a cloned project's `Luna.toml` grants without asking.

## Reproducibility

Every binary stays reproducible: generated chunknames are `@build/…`,
compiled objects get luna's prefix maps, nothing absolute or timed
reaches them. tests/project/build.sh's two-copies check gets a project
with a `build.lua`.

## `Luna.toml`

```toml
[build]
script = "build.lua"   # default; false: no build script
allow = []             # permissions given ahead (net, run:<name>, env:<NAME>, read:<path>)
entry = false          # (already exists: the entry) false: only the build script
```

## Errors (E11xx, free)

build.lua failed (with its message and line); a sandbox refusal (with
the grant); a fetch whose hash does not match; a generated module that
clashes with a source module; a native module name used twice; a C
compile or link failure (luna cc's diagnostics); `@std.build` outside
`build.lua`.

## Project structure

```
src/cmd/build/script.lua   runs build.lua: the child, its results, rerun check
src/cmd/build/sandbox.lua  the state the script runs in (with checks in C where needed)
src/std/build/build.lua    @std.build (its functions talk to the driver)
tests/build/script/        fixtures and end-to-end tests (empty environment)
```

## Testing strategy

- Unit: the rerun check (each kind of input), the results' format.
- End to end: a generated module in `run`, `test` and a binary; a native
  module from C; an executable; fetch with a good and a bad hash (a local
  file URL, no network); a granted and a refused program; reruns only
  when an input changes; `.luna/build/` for the editor.
- Sandbox: each refusal (file outside, write outside, network, program,
  env, loadlib, bytecode, debug); determinism (two runs, same results).
- Reproducibility: two copies, same binary.

## Boundaries

- Always: sandbox on; content hashes; luna's own compiler only.
- Ask first: a new permission kind; running it from `lint`/`doc`/`lsp`.
- Never: a shell, writing the source tree, the host's compiler.

## Later (not in this spec)

- luna's repository as a luna project: `Luna.toml`, its `build.lua`
  (generators, @std natives, LuaLS, the tour site, bundles: all through
  `build.cc`, `build.fetch`, `build.run`), tasks for gen 0 in docker
  (`run:docker`) and the bootstrap; xmake kept working beside it.
- Dependencies' build scripts, with `luna add`.

## Decisions

1. Cargo's model, not Zig's graph (2026-11-09): one script run before
   the build, rerun when what it read changes; named steps stay `[tasks]`.
2. `.luna/build/` holds a copy of what the script generated, for the
   editor (2026-11-09).
3. `luna run` and `luna test` build for the host in `debug` (they run
   the program here); `luna build` for its targets and mode (2026-11-09).
4. Permissions and their prompt are Deno's (`--allow-*`, `-A`, the
   `[y/n/A]` prompt, nothing remembered), plus `[build] allow` in
   `Luna.toml` for what a project always needs (2026-11-09).
5. `@std.build` exists only in the build script, at run time and in the
   editor (2026-11-09).
6. The editor part is possible (spike, 2026-11-09, LuaLS 3.19.2). What does
   not work: answering `ResolveRequire` per file (LuaLS caches a name's
   answer for the whole workspace, so the first requirer decides), and
   returning a file outside the library (LuaLS never loads it, so it has no
   types). What works: the annotations live in the library under a name
   no program writes (`luna/library/@luna/build.lua`, not in `@std/`);
   `ResolveRequire` answers `@std.build` and `std.build` with nothing
   everywhere (so any other file gets "no such module", L1050 included);
   and `OnSetText`, for the build script's file only, rewrites the literal
   `"@std.build"`/`"std.build"` to `"@luna.build"` as edits (positions
   map back: errors, hover and completion are at the right place in
   `build.lua`). The plugin knows the script from a plugin argument
   (`--build-script=<path relative to the workspace>`, as `--std-source`):
   `luna lint` checks a copy of the file in a temporary workspace, so an
   absolute path would not match. Done in S8 (decision 6 is the design).
7. The script runs in a child luna started as the hidden `luna build
   --script <request>` with an empty environment (only the language and
   colour variables), the project's root as its directory and the
   terminal's streams. The driver writes a request file (the grants, the
   driver's environment, the target, the mode) and reads a results file,
   both plain Lua tables read without an environment, in luna's cache:
   `<cache>/script/<hash of the root>-<triple>-<mode>/`. `build.out` is
   `out/work/` there; the generated modules and files are `out/modules/`
   and `out/files/`, which the script cannot write (2026-11-09).
8. The sandbox is a whitelist environment, never a blacklist: its own
   `string`, `table`, `math`, `coroutine` (copies, so changing them changes
   nothing outside) and `getmetatable` (a string's metatable is the copy),
   `os` with only `time`, `date`, `clock` and `difftime`, `io` with only
   `open`, `lines`, `write`, `stdout`, `stderr` and `type`, `loadstring` and
   `load` that refuse bytecode and give the chunk the script's environment,
   no `getfenv`, `setfenv`, `dofile`, `loadfile`, `module`, `newproxy`,
   `collectgarbage`, `debug`, `package`, `arg`, `os.exit` (2026-11-09).
9. Only the `@std` modules that compute can be required: tablex, iter,
   collections, class, schema, math, pattern, regex, text, fmt, semver,
   shlex, json, toml, yaml, xml, html, markdown, bytes, encoding, hash,
   int64, bit, utf8, path and compress (and their submodules, never a core
   or an internal part). Not the ones that read a file (ini, csv, dotenv,
   serialize, template, archive), the system (process, env, net, time,
   datetime, tty, signal, async) or randomness (random, uuid, crypto).
   `@std.fs` is a script's own: `read`, `lines`, `exists`, `is_file`,
   `is_dir`, `list`, `glob` (recorded), `write`, `mkdir`, `remove` (under
   `build.out` only). Paths are resolved through links before they are
   checked (2026-11-09).
10. Two kinds of refusal. What is a permission (reading outside the
    project and luna's files, `build.env`) returns `nil, message,
    "permission"` and names the flag and the `allow` entry that grant it
    (E1102). What is never allowed (E1103: `debug`, `package`, bytecode,
    popen, execute, the system's `@std` modules, writing outside
    `build.out`) raises an error object that prints as `build.lua:12: …`;
    `pcall` catches it, otherwise the build stops with its code
    (2026-11-09).
11. Determinism: the child sets `TZ=UTC`; `os.time()` is `SOURCE_DATE_EPOCH`
    of the command's environment or 0; `os.clock()` is 0; `math.random` is a
    fixed generator (Park–Miller, seeded by `math.randomseed`)
    (2026-11-09).
12. A rerun's inputs are `file` (content hash; a missing file is an input
    too), `kind` (what a path is: `exists`, `is_file`, `is_dir`), `list`
    (names in a directory), `glob` (the paths a pattern matches) and `env`
    (a variable's value). One module, `luna.cmd.build.inputs`, computes the
    digest for both sides. The results are reused when they are of a script
    that worked, for this luna (size and mtime), target, mode, `[build]` and
    `[package]`, every generated file is still there and every input is the
    same; a failed run is never reused. Warnings are shown by the run that
    made them (2026-11-09).
13. Permission flags: `--allow-net`, `-A`/`--allow-all`, `--no-prompt`, and
    `--allow-run`, `--allow-env`, `--allow-read` that take a comma list with
    `=` (`--allow-env=HOME,PATH`) and mean all of them when bare, as Deno's
    (a pre-pass of the command line turns the bare ones into `=*`; `luna
    run` reads its own flags). They are the same for `luna build`, `luna run`
    and `luna test`, and add to `[build] allow`. The prompt is asked by the
    child on stderr and read from stdin when both are terminals and
    `--no-prompt` is not given: `y` allows that access (a kind and a value)
    for the rest of the run, `n` denies it, `A` allows every access of that
    kind; another answer is asked again (five times, then denied), end of
    input denies. Nothing is kept for the next command. `net` and `run` are
    in the flags and the prompt but have no operation yet (S7) (2026-11-09).
14. `.luna/build/modules/<name>.lua` and `.luna/build/files/<path>` are the
    editor's copy; `lint`, `lsp` and `doc` add the modules' directory to
    LuaLS's library and `?.lua` to its module paths (2026-11-09).
15. A generated module's name is dotted identifiers that do not start with
    `luna` or `std`; it cannot have the name of a module of the sources
    (E1104); a generated file is a relative path without `.` or `..`.
    `@std.embed` reaches the files with patterns that start with
    `@build/` (all of a call's patterns or none) (2026-11-09).
16. A permission decision is an input (`perm`): every access the script
    checks records `kind` or `kind:value` with what the child decided
    (`allowed`, a prompt's answer included, or `denied`); the driver
    recomputes it from `[build] allow` and the flags alone. So granting a
    refused access reruns the script, and so does an access that a prompt
    allowed (or a flag, since removed) that is no longer granted. A denied
    access that stays denied is reused (a prompt's `n` is not asked again
    until something else reruns the script) (2026-11-09).
17. C from the script (S6). `build.cc` runs `luna cc` or `luna c++` (by the
    source's extension) as child processes of the script's process, in the
    root, for the target or, with `host = true`, the host; luna adds the
    target's flags, the mode's, `-fdebug-compilation-dir=.`,
    `-ffile-prefix-map` for luna's prefix and the root, and `-I` of Lua's
    headers. Each source is first preprocessed (`-E -MD`): the cache key is
    the preprocessed text plus the command, luna and the bundle
    (`<cache>/build-cc/<key>.o`), and the source and every header the
    dependency file names under the root are inputs of the script. Objects
    are strings (paths) that only `archive`, `native` and `executable`
    accept, and only the ones this script built. `archive` is `luna ar
    rcsD`; `executable` links with luna's linker as `luna build` does,
    `c++` when an object came from C++. A C step that fails is E1106
    (`build-c-failed`), a native module name used twice (or the name of a
    generated module) is E1107 (`build-name-twice`).
18. A native module is a name and objects in the results. `luna build`
    links the objects of the ones the program requires (found by
    `resolve.program` as it finds a generated module, before the search
    path) and registers `luaopen_<name>` in main.c's natives table, as
    @std's; the others never reach the link. `luna run` of a project whose
    script made natives builds the project for the host in debug (the
    same pipeline, reusing the script's results; runtime and objects are
    cached, only the link is redone) into the script's cache directory and
    runs that program with the arguments. `luna test` does the same for
    the files that need it (decision 25; it first gave E1108 for them)
    (2026-11-09).
19. Programs and files (S7). `build.run(program, args, opts)` runs `"luna"`
    (this executable, permission `run:luna`), a program this script built
    (permission `run:<its name>`) or a host program (permission
    `run:<name>`, found on the command's `PATH`); each is Deno's `run`, with
    the prompt, `--allow-run` and `[build] allow`, because any program runs
    with the user's rights (decision 22); no shell, an
    empty environment (and `PATH` for a host program), `cwd` the root (or a
    directory of the project or `build.out`), `opts.inputs` are inputs of
    the script. It returns `{ code, stdout, stderr }`, or `nil, message,
    code` with `permission`, `not_found` or `exit` (the message has the error
    output). `build.fetch({ url, sha256, extract })` takes `http`, `https`
    (permission `net`) or `file` (inside the project free, else `read`)
    URLs; the file is kept at `<cache>/fetch/<sha256>/data` and a second
    call, with or without `net`, uses it after hashing it again; a wrong hash
    is E1109 and nothing is kept; `extract` (true or `{ strip = n }`)
    unpacks with `@std.archive` into `<cache>/fetch/<sha256>/x<strip>` and
    returns that directory (the script reads the fetch cache). `build.install(path,
    dest)` records a file the script built or wrote in `build.out`; `luna
    build` copies it, mode kept, to `dist/` (the `[build] output`) under
    `dest`, or to `-o`'s directory. `[build] entry = false` makes the
    command run only the script: installs go to `[build] output` or the
    directory given with `-o` (one directory per target when there are
    several); the command reports `installed N files in <dir>`; `luna run`
    and `luna watch` say E1110 (no entry) and the project's other tools
    skip the entry's directory (2026-11-09).
20. `@std.build` only in the script (S8). Done as decision 6 designed:
    xmake installs src/std/build/build.lua as `luna/library/@luna/build.lua`
    (never under `@std/`); the plugin's `ResolveRequire` answers `@std.build`
    and `std.build` with nothing and `@luna.build` with that file;
    `OnSetText`, for the file `--build-script=<relative path>` names
    (`engine.luals_options` gives the project's script, root-relative, and
    `luals.settings` puts it in `runtime.pluginArgs`), rewrites the literal
    `std.build`/`@std.build` to `@luna.build`. Anywhere else the require
    is L1050 (missing-std-module), at run time `@std.build exists only in
    build.lua`, and `luna build` refuses it with E1111 (`build-module-outside`,
    file and line). A require completion may offer `@luna.build` (the library
    lists it): no program can use it, it does not exist at run time
    (2026-11-09).
21. Docs and reproducibility (S9). tests/project/build.sh builds a project
    with a generated module, a generated file and a native module from C in
    two copies, at different paths, from different directories and with
    separate caches, in every mode. It found that a debug binary (`-g`)
    differed: DWARF 5's line table holds an MD5 of `main.c`, whose `#embed`
    lines name build.lua's files in luna's cache. main.c is now compiled with
    `-gdwarf-4` in debug mode (no MD5); the binaries are equal. The guide is
    docs/guides/build-script.md (and six translations); the reference has the
    `[build]` keys and the permission flags; `luna --llms` and AGENTS.md
    describe the script (2026-11-09).
22. The sandbox's reach (adversarial review, 2026-11-09). The sandbox
    confines the Lua script itself. Anything granted `run`, `luna` and the
    programs the script built included, runs with the user's rights,
    outside it (`luna run evil.lua`, `luna cc -o /anywhere`, a built
    program are all native code): so running any program is the `run`
    permission, as Deno's `--allow-run` is for any subprocess, and the
    prompt says "The program runs with your rights, outside the sandbox."
    Compiling (`build.cc`, `archive`, `native`, `executable`) needs no
    permission, because luna's compiler is run by the script's process on
    its behalf, and it stays inside the rules (decision 23). `build.run`
    passes its arguments as given once the permission is granted.
23. The compiler keeps the sandbox's rules (its `-f` rule is decision 28's). `flags` of `build.cc` and
    `build.executable` are an allowlist of flags that cannot read or write
    a file: `-W*` (not `-Wl,`, `-Wa,`, `-Wp,`), `-f*` (not the ones that name
    a file or load code: plugin, profile, coverage, crash, prefix maps,
    optimization records, time trace, modules, embed, session, pch…),
    `-O*`, `-m*` (not `-mllvm`), `-g*`, `-std=`, `-D`, `-U` and a few words
    (`-pthread`, `-static`…); at link time `-Wl,` takes only a short list
    (`--gc-sections`, `--as-needed`, `-s`, `-z,relro|now|noexecstack`…).
    Anything else, a stray word and any flag with a `/` included (`-o`,
    `-M*`, `-I`, `-L`, `-include`, `@file`, `-Xclang`, `-Xlinker`,
    `--sysroot`, `-B`), is E1103: paths come in through `includes`, `defines`,
    `std` and `libraries` (a name, no path). After preprocessing, every file
    the compiler read (the `.d` file, escapes parsed, and the source) must
    pass the read rules, as `fs.read` does, with its links resolved: a
    header, an `#embed` file or a source behind a link that leaves the
    project is E1102 with the `read:` grant that allows it. The compiler's
    assembler reads files too: decision 37 states what `build.cc` refuses
    of assembly.
24. The rest of the review (2026-11-09). The request file holds no
    environment (it is 0600 and removed after the run): the command's
    variables the child may need (those granted, `PATH`, all of them when
    everything is granted or a prompt may ask) are given as its process
    environment under `LUNA_BUILD_ENV_`, taken at start and unset, so the
    script cannot read them without `build.env` and its permission;
    `SOURCE_DATE_EPOCH` stays in the request. `require` of a project module
    is a read like `fs.read` (a link out of the project is refused). A
    write outside `build.out`, whatever the function, raises E1103 (it is
    never allowed; a read that is not granted is a permission and returns
    `nil, message, "permission"`). `build.target`, `host` and `package` are
    copies. Refusals name a path as the script wrote it, never where a link
    leads, and a grant (`--allow-read=`, `read:`) is resolved through links
    as the path it is checked against. The work directory is emptied at the
    start of each run. The results are reused only while the files the
    script installed exist. Native modules: names whose `luaopen_` symbol
    is the same (`a.b`, `a_b`) or that are a Lua library's (`os`, `string`…)
    are E1107; an object shared by two natives is linked once.
    `luna run --watch` and `luna test --watch` watch `build.lua` and the
    file, listing and glob inputs of the last run, and run the script
    again. A `file://` fetch records its source as an input; make's `\ `
    escapes in the dependency file are parsed; `math.random(m, n)` with
    `m > n` raises. luna lint, as luna build, lints the first target's
    program against the last script's copy in `.luna/build/`: the lint
    reads types, and what a target-specific module lacks, `resolve` reports
    for each target, so a lint per target would say the same twice.
    The plugin rewrites `@std.build` only in the file that is the
    workspace's build script (the exact path), not in any `build.lua`.
25. `luna test` with native modules (2026-11-09; replaces decision 18's
    E1108 gap). luna loads no shared object, so a test file that requires a
    native module of build.lua, directly or through a module it requires
    (`resolve.program` says: its `build_natives` is not empty), is built
    for the host in debug and that program runs it in place of the
    `luna test --file` child: one process per file, so `-j`, `--timeout`,
    the process group, Ctrl-C and the output order are the ones of every
    file. The program's entry is `luna.cmd.test.driver` (@std only, as any
    program: the same steps as `luna.cmd.test.child`) and the test file is
    a module of it named `@test.file` (`resolve.program`'s `modules`), so
    its chunkname is the root-relative one of `luna test`; the modules it
    sees are the child's (its directory, `lib/`, the entry's directory).
    What `--file` takes by flags the program takes by arguments (file,
    report, whether the file uses `test.only`, `--update-snapshots`,
    `--filter`), and it writes the same report: nothing in `@std.test` or in
    the environment changed. The pipeline is `luna run`'s (`build.pipeline`
    with the script's results; runtime and objects cached, only the link
    is redone, about a second per file in debug; the program is a
    temporary removed when the file ends). A file that needs no native
    module, or that does not resolve (a syntax error, a missing module:
    the child reports it as always), runs in luna itself. `--watch`: a
    binary loads nothing from disk, so the trace of such a file is the
    files it holds (the file and the modules it was built from), and the
    C sources and headers are inputs of build.lua, which reruns everything
    when they change. Benchmarks (`--bench`) and doctests still run inside
    luna: a native module required there is E1108
    (`build-native-not-loadable`, its text now says so). Not done on
    purpose: one program for all the files (a file's failure or crash
    would take the others' state with it), or building every file of a
    project that has natives (most need none).

### The second adversarial review (2026-11-10), decisions 26-33

26. The script's pure @std modules are its own copies. `require` of one of
    the modules of decision 9 loads its Lua part again in an environment
    whose `require` gives the script's copies of the others (a native
    module without Lua, `int64` and `bit`, is a copy of its table; the
    native cores stay shared, a script cannot reach one). What a script
    changes in `@std.path`, `@std.hash`… is its copies', never the tables
    luna's own code calls: it first patched `@std.path.normalize` and the
    sandbox, which called it, let a read and a write outside through, and
    the same reached `@std.archive` and `@std.http.client` under
    `build.fetch`. The sandbox's own checks also normalise paths
    themselves (`canonical` in `luna.cmd.build.sandbox`, decision 34, with
    the current directory taken before the script runs). `("").dump` was the real
    `string.dump` (the script's `string` was a copy, the strings' metatable
    was not): strings now have a private copy of `string` whose `dump`
    refuses, which the script cannot reach.
27. A path that is not a string, or has a NUL byte (the C functions would
    stop at it, the checks would not), raises E1103 in `io.open`,
    `io.lines`, and every `@std.fs` function of the script; `io.open`'s
    mode must be a string. (`io.open(12345, "w")` wrote `<root>/12345`.)
28. `flags` of `build.cc` and `build.executable` are an allow-list, not a
    list of what is forbidden (decision 23 had `-f*` except a list of
    names, and `-fproc-stat-report=Luna.toml` appended to the project's
    `Luna.toml`). `-f` takes the names of a fixed list with no value
    (`-fPIC`, `-fno-strict-aliasing`, `-fwrapv`, `-fexceptions`,
    `-ffunction-sections`, `-fstack-protector-strong`… and the `-fno-`
    of each) and a few with a word or number (`-fvisibility=`,
    `-fsanitize=`, `-ferror-limit=`…); any other `-f`, with or without a
    value, is E1103. `-D`, `-U`, `-W`, `-m`, `-g`, `-O` and `-std` are
    matched whole (`-W` takes a name and `=words`, never a comma;
    `-m` never a name that is about a file or linking); a flag with
    a space is refused. A compiler read outside the project (a header, an
    `#embed` file) raises E1102 and does not return `nil, message,
    "permission"` (decision 10): `build.cc` returns objects, and a nil
    would be taken for a result. `__has_include("/etc/shadow")` tells a
    source whether a file exists: accepted (it learns nothing of its
    content, and the existence of a path is not worth a refusal that
    breaks portable headers).
29. `__DATE__`, `__TIME__` and `__TIMESTAMP__` in C sources are
    `SOURCE_DATE_EPOCH`'s date (default: 1970-01-01 00:00:00), set with
    `-D` and `-Wno-builtin-macro-redefined` before the script's flags:
    the key of an object holds them, so the same sources give the same
    objects (they changed per run and per second). `-Werror=date-time`
    would have broken the headers that use them.
30. `SOURCE_DATE_EPOCH` is part of `config`, the hash a rerun compares
    with `[build]` and `[package]` (`os.time()` reads it and no input
    recorded it). The script's `tostring` and `print` replace the address
    of a table, function, thread or file with a counter (`table:
    0x00000001`), in the order they are shown: the same text on every run;
    a table with `__tostring` is shown as it says. The order of `pairs`
    over table or function keys is not fixed, and the guide says so.
31. Links. `.luna`, `.luna/build`, the output directory (`[build] output`,
    always under the root) and every directory of a destination of
    `build.install` must be real directories where they exist
    (`luna.cmd.lib.paths.link_in`, `lstat` by component): a link there is
    E1112 for `build.install` (nothing is written) and W1102 for the
    editor's copy (not written, not emptied). A directory given with `-o`
    is the user's: only what is below it is checked, and a link at the
    destination itself is replaced, never written through. With several
    targets `.luna/build` holds the last target's modules, as the last run
    wrote it.
32. What a message shows of the script is escaped. The prompt and the
    refusals show a name or path with control characters, quotes and
    backslashes as `\xNN`, `\"` and `\\` (`permissions.show`): an escape
    sequence could draw a prompt of its own. `build.env` and `build.run`
    refuse a name with a control character (they raise).
33. Shared state. The fetch cache is shared by every project of the user:
    a script reads the entries it fetched in this run (their hash, which
    `build.fetch` returns the path of), not the others' or the listing.
    A run writes into one of two directories of its project's cache
    (`out-a`, `out-b`), the one the results at hand are not in, and the
    results name it (`out`): a program that loads a generated module late
    finds it when another command runs the script again. A third rerun in
    a row reuses the first's directory, and two commands that rerun the
    script at the same moment write the same one: not protected (last
    writer wins). `luna test` keeps the programs of native test files in a
    directory of its own (`<cache>/test/bin-<pid>-<random>`), removed when
    the run ends or the build of one fails, and by a later run once it has
    been idle for a day (decision 44);
    those programs are linked one at a time (even with `-j`; the
    parallel part of a `luna test` is the files' runs), and the requires of
    such a file are the ones found when it is built (literal names, as
    `luna build` finds them): a `package.path` it changes or a name it
    computes is not followed, as in a binary.

### The third adversarial pass (2026-11-11), decisions 34-44

34. Paths are resolved the way the system resolves them, then checked.
    `link/..` is the parent of the link's target, not of the link, so the
    sandbox's `canonical` (`luna.cmd.build.sandbox`) takes nothing out of a
    path before its links are followed: the longest prefix of the path as
    written that exists is resolved by `realpath`, and what follows it (it
    does not exist, so it holds no link) is joined lexically, a `..` there
    popping the name before it. Every check uses it: reads, listings,
    globs (the pattern's start, and each result), writes, `require`,
    `build.input`, the `inputs` of `build.run`, a `file://` fetch, the
    `cwd` of `build.run`, and the files the compiler read. (`link/../x`
    read `<project>/x` for the check and `<target of link>/../x` for the
    system, with any link of the project.) An input is recorded under the
    resolved name when the path has a `..`.
35. What the prefix lends. The files of luna's installation that a script
    reads without asking are `<prefix>/lib/luna` and `<prefix>/lib/clang`
    (the runtime's headers, the target bundles' and Clang's): not the whole
    prefix, which in a checkout holds `.env` and the user's other files.
36. A spec is read once. Every function of `@std.build` takes a plain copy
    of its table and lists at the entrance (`luna.cmd.build.spec`) and uses
    only the copy: a table with any metatable (`debug.getmetatable`, so
    `__metatable` does not hide it) is refused, since it can answer
    differently each time it is read (`spec.name` was `safe` when checked
    and `../../victim` when used: `build.executable` wrote an ELF over a
    file outside and removed it; `build.fetch` read its hash four times and
    removed a `data` file elsewhere). The items are strings (never
    `tostring`ed), `build.warn` and `build.fail` write a string or number
    and the type of anything else, and an error object is not turned into
    text (it would run the script's `__tostring`).
37. The assembler reads files the compiler does not list. `.incbin` and
    `.include` in inline assembly (a source's `__asm__`, or a `.s`/`.S`
    source) are not in `-MD`, and the object kept the file. `build.cc`
    takes only `.c`, `.cc`, `.cpp`, `.cxx` and `.C` (E1103), and refuses a
    source whose preprocessed text has `.incbin`, `.include` or a
    directive that can spell them (`.macro`, `.altmacro`, `.rept`, `.rep`,
    `.irp`, `.irpc`) at the start of a statement. The text is searched as
    text, not as tokens (a reading of the quotes that differs from the
    compiler's would hide it): escapes are decoded (`"\056incbin"`,
    `\x2e`, `\u002e`), adjacent literals are joined (`".inc" "bin"`, also
    over line markers), the case is dropped, and the character before the
    name may be a blank, a line break, `;`, `:`, `/`, a quote, `(` or `{`;
    `x.include` and `.include = 1` (a member, an initializer) are not
    refused. Known limit: a string that holds `.include` after a blank is
    refused though harmless. Looking at `-S` output was not enough: for
    file-scope assembly the compiler has already expanded `.incbin` there.
    The decoding is of the preprocessed text, which is also what the
    object's cache key holds, so a changed file read by `.incbin` can no
    longer give a stale object (it cannot be read at all).
38. `string` is the strings' method table. The script's `string` has the
    library's functions; a name it adds (`function string.shout(s) … end`)
    is a method of every string, as in Lua. The names luna's own code calls
    on strings (`find`, `sub`, `gsub`…) are not replaced for strings: the
    script may set `string.find`, and only `string.find(…)` changes (decision
    26). `string.dump` and `("").dump` refuse.
39. `SOURCE_DATE_EPOCH` is plain digits between 0 and 253402300799 (the end
    of year 9999); unset or empty is none. Anything else (`nan`, `inf`,
    `1e30`, `0x10`, `-1`, a fraction, spaces) is E1113 before the script
    runs (it crashed `compile.lua` and gave odd dates). The number is
    written without leading zeros in `config` and in the request.
40. What a message shows of the script is escaped with UTF-8 in mind
    (`permissions.show`, extends decision 32): the C1 controls
    (U+0080-U+009F), U+061C, U+200E/F, U+202A-E and U+2066-9 are written
    `\xNN` byte by byte, and so is any byte that is not valid UTF-8 (a
    terminal in 8-bit mode obeys a lone 0x9B). A value that is not a
    string is its type. Used for every script value in a message: paths,
    sources, defines, programs.
41. `build.install` copies to a file luna creates (`fs.temp_file` next to
    the destination: a random name, made only if new), then renames it over
    the destination: `<dest>.luna-<pid>` was a name a project could plant a
    link at, and the copy wrote through it. A link at the destination
    itself is replaced (rename), never written through.
42. A source named `-x.c` is a file: it is written `./-x.c` for the compiler
    (the driver does not pass `--` to cc1). The dependency file's target is
    fixed with `-MT luna-target`, so a colon in the cache's path no longer
    splits it (the rest of the path was read as a dependency and refused).
43. `build.input` and the `inputs` of `build.run` are reads: they follow
    decision 34's rules and raise E1102 when the path is not readable
    (they hashed any file of the host).
44. `luna test`'s programs: `<cache>/test/bin-<pid>-<random>`, touched by
    each program built, removed at the end and, by any later run, when idle
    for a day. A process id is no proof of life (another process namespace,
    a reused number), so none is looked up. A program is removed when its
    file has run, so `--watch` does not accumulate them; `luna test` makes
    no `build.install` (its build is not in project mode), so nothing of
    the script is copied next to the programs.
45. A name under a pure `@std` module is never looked for on disk. The
    script's `require("@std.path.x")` passed `pure_name` (first component
    only) and fell back to the real `require`, which searched `./?.lua` and
    ran the project's own `@std/path/x.lua` with the real `io` and `os`. A
    pure module is available only when it is an embedded `@std` module of
    the list (`internal.embedded`) or `int64`/`bit` by exactly that name;
    anything else is E1103. The copies' own `require` (the module's code,
    not the script's) reaches only what luna registered (`package.loaded`
    or `package.preload`): the real `require` is never given a name that
    could be a file.
46. A write does not go through a link at the end of the path. `canonical`
    resolves the links that lead somewhere, so a link left in the resolved
    path leads nowhere: opening it for writing creates its target, wherever
    that is. `io.open` (write modes), `fs.write` and `fs.mkdir` check every
    existing component under `build.out` with `lstat`
    (`luna.cmd.lib.paths.link_below`) and refuse a link (E1103); `fs.remove`
    takes a link away and is exempt. The child's own writes (`build.file`,
    `build.module`) check the components below the run's directory the
    same way. The window between the check and the write is open only to a
    program the script was allowed to run.
47. The binary's output directory is decision 31's. `[build] output` (and
    below it) is checked with `link_in` before anything is built, and a
    link there is E1112, as for `build.install`. A file given with `-o`
    stays the user's choice (only the link at the file itself is replaced).
48. `@std.fs.write`/`append` on a dangling link fail with `loop` (ELOOP)
    instead of retrying for ever: after `O_CREAT|O_EXCL` found the name and
    a plain open found nothing, `open_for_write` asks `lstat`; a link is
    an error, a file removed in between is created again.
49. `build.lua` itself is a read: it is read through `canonical` and
    `read_check` like any file of the project, so a script that is a link
    leading out of the root is E1102 (a granted `--allow-read` lets it
    through), and its text cannot reach an error message.

### For luna's own repository (internals/specs/repo-build.md), decisions 50-54

50. `build.install` also takes a file of the project: a read with the
    sandbox's rules (links resolved, E1102 when it leaves the project) and
    an input of the script; the destination stays relative and inside.
    `luna build` writes an installed file only when its content or mode
    differs, and removes the files an earlier run of the same project
    installed in the same directory and this one does not: the list is luna's
    own, in the cache (`luna.cmd.build.installs`), so a script cannot make luna
    delete what luna did not install, and a link in the place of a stale
    file is left alone.
51. `build.cc` compiles a source the script wrote in `build.out` (the only
    absolute path a source may be; it is a read like the others and is not an
    input, since it follows from the inputs the script read). The two work
    directories alternate (decision 33): the key holds `build.out` for either
    and the compiler maps the real name to it.
52. `build.executable` takes `libdirs`, directories of the project (relative,
    read-checked) searched for `libraries`; a name with `.a` or `.so` is the
    file's (`-l:name`). Each library found there follows the read rules, a
    link out of the project included. The archives are not inputs (they can be
    500 MB): `build.input` names a stamp.
53. An object's key holds the compiler's backend (Clang's version line), not
    luna's size and mtime, and not where luna or the project are: a luna
    rebuilt from the same backend finds the objects of another.
54. The assembler check (decision 37) does not take a name that goes on as
    another word: `.replace = 1` in an initializer is not `.rep`.
