# Spec: `luna lint` and luna's error codes

Status: **implemented** (2026-10-20); plan in [`tasks/archive/lint/`](../../tasks/archive/lint/). Map:
[`tasks/tools-map.md`](../../tasks/tools-map.md) (ids `luna-diagnostics`,
`luna-lint`).

## Objective

The best linter Lua has, in the spirit of Rust's Clippy, and one voice
for every problem luna reports. Two parts:

1. **Every error has a code.** Whatever luna reports — a syntax error, a
   runtime error, a module `luna build` cannot find, a bad `Luna.toml`,
   a lint — carries a stable code (`E0201`, `L1003`) and a name, is
   printed the same way (rustc's layout: the source line, a caret, `help:`
   and `note:`), and is explained by `luna --explain <code>` with an example
   and its fix. Every code is documented in one registry, as rustc's
   error index is.
2. **The linter is global, like a middleware.** `luna lint` checks a
   project; `luna build` refuses a program with an error-level lint;
   when `luna run` or `luna test` fails, luna checks the files of the
   error and says what explains it. One environment variable and one flag
   turn it off.

```
$ luna run app.lua
error[E0204]: attempt to call a nil value (field 'raed')
  --> app.lua:7:13
   |
 7 |     local text = fs.raed(path)
   |                  ^^^^^^^ `fs` has no field `raed`
   |
   = help: did you mean `fs.read`?
   = note: found by the linter: L1002 undefined-field
   = note: `luna --explain E0204`
stack traceback:
        app.lua:7: in main chunk
```

## The engine

LuaLS (internals/specs/luals.md) does the analysis: its 70 diagnostics with
types, plus **luna's own lints**, written as LuaLS diagnostic modules
of our own (`src/luals/diagnostics/<name>.lua`) and registered by a
driver script that runs inside LuaLS (`proto.diagnostic.register`,
a public function; LuaLS's files are never edited). Its names are
LuaLS's (kebab-case), so `---@diagnostic disable-next-line: name` works
in the editor and in `luna lint` alike; ours register under names of
their own. Measured: a check of one file takes about 3 s (loading @std's
types dominates), `src/cmd/` about 5 s; results are cached by content.

## Codes

Every code, with its explanation: [`internals/errors.md`](../errors.md)
(generated from the registry, checked by the tests).

| Range | What |
|---|---|
| `E00xx` | General: files, processes |
| `E01xx` | Syntax (the Lua parser) |
| `E02xx` | Runtime (an error while the program runs) |
| `E03xx`, `W03xx` | Modules |
| `E04xx`, `W04xx` | `luna build` (E0412: error-level lints stop it; W0401: the warnings, counted) |
| `E05xx` | `@std.embed` |
| `E06xx` | Projects (`Luna.toml`, `luna init`) |
| `E07xx` | The command line |
| `E08xx` | `luna test` |
| `L1xxx` | Lints: correctness (deny) |
| `L2xxx` | Lints: suspicious (warn) |
| `L3xxx` | Lints: style (warn) |
| `L4xxx` | Lints: complexity (warn) |
| `L5xxx` | Lints: perf (warn): luna's own only |
| `L6xxx` | Lints: pedantic (allow) |
| `L7xxx` | Lints: annotations (`---@`, warn) |
| `L8xxx` | Lints: doc (luna doc's, internals/specs/luna-doc.md; each its own level) |

- The initial says the kind: **E** an error (luna stops), **W** a
  warning luna gives on its own (it goes on), **L** a lint (its level
  comes from its group and the configuration). Inside each, the hundreds
  say the area, the same for E and W (`03` modules, `07` the command
  line…).
- A code never changes meaning and is never reused; a retired one stays
  documented as retired. Codes `xx50`–`xx99` of each lint range are
  luna's own lints.
- One registry, `src/cmd/diagnostics/codes/<range>.lua`: per code its
  name, group, level, a one-line summary and the explanation (what it
  means, why, an example that triggers it and the fixed version). It
  feeds `luna --explain`, `luna lint --list` and the generated index
  `internals/errors.md`. The explanations are English (decision 5).
- Tests: every code has its explanation and a fixture that produces it
  (`tests/lint/codes/<code>.lua` with its expected output); no message
  luna prints about a program lacks a code.

## How a diagnostic is printed

```
warning[L2050]: the error of `fs.write` is never checked
  --> src/save.lua:12:5
   |
12 |     fs.write(path, data)
   |     ^^^^^^^^^^^^^^^^^^^^ returns `nil, message, code` when it fails
   |
   = help: `assert(fs.write(path, data))`, or check the result
   = note: `unchecked-result` is on by default (suspicious); `luna --explain L2050`
```

`--format short` (`file:line:col: level[code]: message`) and `--format
json` (one object per line) for editors and CI. Colors on a terminal,
@std.tty's rules.

## Commands

```
luna lint [paths…] [--fix] [-W x]… [-A x]… [-D x]… [--format pretty|short|json] [--list]
luna --explain <code|name>        # E0204, L2050, unchecked-result
luna build … [--no-lint]
luna run … [--no-lint]            # also luna test
```

- `-W/-A/-D` take a code, a name or a group (`-D warnings` for CI);
  inline: LuaLS's `---@diagnostic disable-next-line: <name>` with any
  name, luna's included.
- `--fix` applies the fixes marked safe: `std-alias`, `redundant-nil`,
  `flippable-negation`, `bool-comparison` (as a whole condition only) and,
  written by luna, `unused-local` → `_name` (when neither name appears
  elsewhere in the file). A fix applies only where its range still holds
  the text the lint saw, and never makes a file that compiled stop
  compiling; a link's target is what changes.
- Exit codes: `luna lint` 1 with any error-level diagnostic.

## The middleware (the debatable part)

Proposed, with the cost in mind (3 s per check):

| Command | What the linter does | Cost |
|---|---|---|
| any error luna prints | always: its code, rustc's layout, `luna --explain` | none |
| `luna lint` | the whole project, every enabled level | seconds; cached |
| `luna build` | before compiling: error-level lints (correctness) on the program's files fail the build; warnings are printed | seconds the first time; cached by content after |
| `luna run`, `luna test` | **only when they fail**: the error is printed at once, then luna checks the files in its traceback and adds what explains it (the `help:` of the example above) | none when the program works |
| built binaries | nothing (LuaLS is not in them) | none |

Not running LuaLS before every `luna run` keeps `luna run` instant (it
starts in milliseconds today; a check would add 3 s to every run).

Turning it off: `LUNA_LINT=off` in the environment (everywhere),
`--no-lint` on `build`, `run` and `test`, `[lint] enabled = false` in
`Luna.toml`. Codes and the rustc layout stay; only LuaLS is not run.

## Configuration

```toml
[lint]
enabled = true                 # LUNA_LINT=off and --no-lint override it
exclude = ["vendor/**"]
globals = ["love"]

[lint.levels]                  # code, name or group = "allow" | "warn" | "deny"
pedantic = "warn"
L3005 = "allow"
```

## Testing strategy

- `tests/lint/`: a suite. Per code, a fixture and its expected output
  (pretty and short); `--fix` cases with their fixed file; the
  middleware: a failing `luna run` gets its `help:`, a working one starts
  without LuaLS; `LUNA_LINT=off` and `--no-lint`; `luna build` refused by
  a correctness lint.
- Unit tests for the registry (every code complete, unique, in range) and
  the renderer (layout, colors off, short and JSON).
- Dogfooding: `luna lint` on this repository has no errors.

## Boundaries

- **Always:** a code for every new error; its explanation and fixture in
  the same commit.
- **Ask first:** changing a code's meaning or level; a new lint in
  correctness (it fails builds).
- **Never:** reuse a code; edit LuaLS's files; run LuaLS in a built
  binary; slow down a `luna run` that works.

## Success criteria

1. Every error luna prints about a program has a code and an
   explanation; `internals/errors.md` lists all of them.
2. The diagnostics above exist with fixtures; `luna --explain` answers
   each code and name.
3. A failing `luna run` shows the error at once and its lint `help:`
   after; a working one costs nothing more than today.
4. `LUNA_LINT=off`, `--no-lint` and `[lint] enabled = false` each turn
   the linter off.
5. `luna lint` on this repository: no errors.

## Decisions

1. The middleware runs LuaLS only where it costs nothing to a working
   program: `luna build` checks error-level lints first (cached by
   content); `luna run` and `luna test` analyse the traceback's files
   only after a failure, the error printed first. The codes and rustc's
   layout are always there (the user, 2026-10-19).
2. Codes are an initial per kind (E, W, L) and four digits by area,
   each with a name (the user, 2026-10-19).
3. `luna --explain <code|name>`, a flag of luna itself (the user asked
   for it over a command, 2026-10-19). It is luna's own flag, not a
   command's: `luna build --explain` is a usage error, and commands'
   help does not list it.
5. The explanations of the registry are English, as rustc's error
   index is; the diagnostics' messages and luna's commands are
   translated (i18n). Translating the explanations is later work.
4. LuaLS's diagnostics keep LuaLS's names, so `---@diagnostic` comments
   work in the editor and in `luna lint` alike.
6. luna's own lints are LuaLS diagnostic modules in
   `src/luals/diagnostics/<name>.lua`, registered by luna's plugin
   (`src/luals/plugin.lua`: `proto.diagnostic.register`, LuaLS's
   default severity and status tables, and the names `---@diagnostic`
   comments accept); what they share is `src/luals/lint.lua`. Their
   messages follow LuaLS's language (English, es-419, pt-br). LuaLS
   checks `diagnostics.neededFileStatus` against the names it knew
   before the plugin ran, so luna passes only LuaLS's lints there (one
   unknown name would drop the whole table).
7. A name is unique in the registry across kinds (`luna --explain`
   takes names): the lints that would share an error's name were named
   apart — L1050 `missing-std-module` (E0302 is unknown-std-module),
   L1052 `embed-unresolved` (E0505 embed-not-literal), L1054
   `int64-number-compare` (E0221 int64-compare), L2051
   `non-literal-require` (W0301 dynamic-require).
8. L1055 `wait-in-iterator` was dropped: nothing in @std is annotated
   `---@async`, so no static check can tell an iterator that waits; the
   run-time error (E0220) stays the guard.
9. Dogfooding (T10) covers luna's own Lua: `src/cmd` and `src/std` lint
   with no error. `tests/` holds wrong code on purpose, and `src/luals`
   runs inside LuaLS (its own modules and Lua 5.5). What it found in @std:
   - annotations that missed their function (a blank line or code
     between them): `std.crypto.key` had no methods, `url.build`,
     `Pool:run` and `ctx:usage_error` had no types;
   - inline table types LuaLS reads wrong (`{encode: fun(): string,
     decode: …}` lost `decode`: `encoding.base64.decode` was unknown);
   - error constructors made in a loop (`http.error.not_found`…), now
     listed as fields;
   - a session store that lost sessions silently (fixed apart);
   - internal fields declared on their classes.

   The warnings (unused locals, unchecked best-effort cleanups) stay
   warnings; `local _ = f()` marks a result dropped on purpose.
10. The adversarial review of the whole work (2026-10-20) found, now
    fixed with a test each (tests/lint/review_test.lua):
    - the workspace was the checked file's directory, so in a project
      with its entry in `src/` @std's types never reached `src/`,
      `src/lib/` or `tests/`. A project's checks now run from its root,
      and the plugin resolves `@std.x` itself;
    - LuaLS's columns (UTF-16) were taken for bytes: rendering crashed and
      `--fix` corrupted text that is not ASCII. Columns become bytes once
      (`luna.cmd.lint.columns`, LuaLS's own counting);
    - `--fix` could change a program: a fix applies only where its range
      still holds the text its lint saw, and never makes a file that
      compiled stop compiling. `unused-local` never shadows an `_name`,
      `bool-comparison` fixes whole conditions only, and
      `table-insert-append` has no fix (`table.insert` skips
      `__newindex`);
    - stale cache: `.gitignore` is no longer read (`[lint] exclude` is
      luna's), linked files and directories are followed, a cache behind
      a link works, and a malformed cached report is ignored. The cache
      keeps the 256 newest reports;
    - a failing run's explanation could hang (10 s and 512 KB at most
      now); `[lint] exclude` held in neither file mode nor `luna build`;
      `build` and `deps` are skipped only at the top; LuaLS's parser
      errors are L1000 parse-error (deny); a module that does not load
      is reported at its own line; the reporter never loses the code;
      `--fix` writes through links;
    - `luna run --no-lint` no longer sets `LUNA_LINT` in the program's
      environment (it reaches the reporter through `run_script`);
    - L5050 skips a local made inside the loop, L2052 a call that gives a
      table or a function, L2053 fields (`obj.x = obj.x` is an idiom).

    Kept as they are: the `help:` lines come after the `note:` (the error
    prints first, the linter's answer after), and a `.luarc.json`'s
    `diagnostics.disable` silences a lint whatever luna's levels say, as
    it does in an editor.
11. `string.format` with more values than its format takes runs (Lua 5.1
    drops them), so it cannot stop `luna build`: it is L2054
    `format-extra-arguments` (suspicious, warn), apart from L1053
    `format-arguments` (correctness: too few values, or a conversion Lua
    has not, which raise). The user left the choice to the implementer
    (2026-10-20).
12. luna's levels never reached LuaLS until `luna fmt`'s work found it
    (2026-10-20): `diagnostics.neededFileStatus` is checked against the
    names LuaLS knows, and one it lacks drops the whole table. Two names
    did that on every run: L4001 `unnecessary-assert` (commented out of
    LuaLS 3.19's list: the code is now retired, explained and never
    reused) and luna's own lints, registered with `proto.diagnostic.register`
    (LuaLS's `--check` writes every registered name into the table). The
    plugin no longer registers them (the default tables are enough), and
    codes_test checks that every name luna sends is LuaLS's. Visible
    effect: `allow` lints no longer run, and the `codestyle`,
    `spell-check` and `name-style-check` diagnostics run when asked.
13. The doc lints read an item's whole `---` block, as luna doc does
    (2026-11-03). LuaLS binds one block's annotations to different
    nodes: `---@see`, `---@deprecated`, `---@version`, `---@source`,
    `---@type` (and `---@class`, `---@private`…) to the statement
    (`function m.f`, `m.f = …`, a table's field), while `---@param`,
    `---@return`, `---@overload`, `---@async`, `---@nodiscard`,
    `---@generic` and the prose (the first node that takes it) go to the
    function. `lint.exports` read the statement's `bindDocs`, or, when it
    had none, the function's: a block with a `---@see` or a
    `---@deprecated` gave the statement only that tag, and L8050, L8051,
    L8052 and L8055 fired on documented functions. Every doc knows its
    block (`bindGroup`): `lint.bound_docs` returns the docs of the whole
    blocks that either node has docs of, in order. A block with only tags
    still has no prose (L8050). `---@diagnostic`, which LuaLS keeps in
    the block, never split it. Tested in tests/lint/doc_block_test.lua
    and the fixtures of L8050, L8051, L8052 and L8055.
14. A module or a file of luna's own `src/std` is checked with the rest
    of `src/std` as LuaLS's library (2026-11-03). The tree as a whole is
    the workspace of its own check (decision 9) and is clean; a part of
    it was the workspace alone (a file: a copy of it and what it
    requires), so `std.int64.value`, `std.fs.file` or `std.class.Class`,
    types of modules the part does not require, were undefined (L7001,
    L1002 on what they type). Now `--std-source` stays and
    `workspace.library` is `src/std`: LuaLS reads the other files and
    reports none (`diagnostics.libraryFiles` is `Opened`), and a part is
    checked where it is, never as a copy, so no module is defined twice
    (the library's file and the workspace's are the same URI). The cache
    key holds the content of the whole tree, as the tree's own check
    does. The editor (`luna lsp`) is not changed: it has its own
    workspace rules.
15. Without paths, `luna lint` checks the project and needs a
    `Luna.toml` here or above (2026-11-04). Outside a project it fails
    at once with E0612, before LuaLS starts (it would diagnose the whole
    folder); there it checks only the paths named. `--list` needs no
    project. Inside a project both forms work as before. `luna lsp` is
    not affected.
