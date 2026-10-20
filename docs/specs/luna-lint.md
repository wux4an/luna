# Spec: `luna lint` and luna's error codes

Status: **approved** (2026-10-19). Map:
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

LuaLS (docs/specs/luals.md) does the analysis: its 70 diagnostics with
types, plus **luna's own lints**, written as LuaLS diagnostic modules
of our own (`src/luals/diagnostics/<name>.lua`) and registered by a
driver script that runs inside LuaLS (`proto.diagnostic.register`,
a public function; LuaLS's files are never edited). Its names are
LuaLS's (kebab-case), so `---@diagnostic disable-next-line: name` works
in the editor and in `luna lint` alike; ours register under names of
their own. Measured: a check of one file takes about 3 s (loading @std's
types dominates), `src/cmd/` about 5 s; results are cached by content.

## Codes

| Range | What | Examples |
|---|---|---|
| `E01xx` | Syntax (the Lua parser) | E0101 unexpected-symbol, E0102 expected-token, E0103 unfinished-string, E0104 unfinished-long-string, E0105 malformed-number, E0106 invalid-escape, E0107 ambiguous-call, E0108 vararg-outside-function, E0109 break-outside-loop, E0110 too-many-locals, E0111 too-many-upvalues, E0112 too-complex, E0113 version-syntax (newer than the runtime's Lua) |
| `E02xx` | Runtime (an error while the program runs) | E0201 call-nil, E0202 call-non-function, E0203 index-nil, E0204 call-nil-field, E0205 arithmetic-on-nil, E0206 arithmetic-on-string, E0207 concat-nil, E0208 compare-types, E0209 table-index-nil, E0210 bad-argument, E0211 stack-overflow, E0212 yield-across-c, E0213 assertion-failed, E0214 bad-pattern, E0215 bad-format, E0216 closed-file, E0217 out-of-memory, E0218 dead-coroutine, E0219 for-not-number, E0220 wait-in-for-iterator (@std.async), E0221 int64-compare (@std.int64), E0299 error-raised (the program's own `error(...)`) |
| `E03xx` | Modules | E0301 module-not-found, E0302 unknown-std-module, E0303 std-internal-module, E0304 luna-only-module, E0305 module-load-loop, E0306 module-syntax-error |
| `E04xx` | `luna build` | E0401 invalid-target, E0402 target-not-installed, E0403 unsupported-target, E0404 compile-failed, E0405 link-failed, E0406 no-cache-dir, E0407 output-over-input, E0408 single-output-several-targets, E0409 native-module-missing |
| `E05xx` | `@std.embed` | E0501 embed-not-literal, E0502 embed-invalid-pattern, E0503 embed-file-many, E0504 embed-bad-path |
| `E06xx` | Projects (`Luna.toml`, `luna init`) | E0601 toml-syntax, E0602 unknown-key, E0603 wrong-type, E0604 invalid-name, E0605 invalid-version, E0606 path-outside, E0607 no-project, E0608 already-a-project, E0609 files-exist |
| `E07xx` | The command line | E0701 unknown-flag, E0702 unknown-command, E0703 missing-argument, E0704 missing-value, E0705 invalid-value, E0706 flags-conflict |
| `E08xx` | `luna test` | E0801 test-failed, E0802 file-crashed, E0803 timed-out, E0804 no-report |
| `W03xx` | Warnings of `luna build` about modules | W0301 dynamic-require (the module must come by a literal require or it fails at run time) |
| `W07xx` | Warnings of the command line | W0701 deprecated-flag, W0702 deprecated-command |
| `L1xxx` | Lints: correctness (deny) | L1001 undefined-global, L1002 undefined-field, L1003 param-type-mismatch, L1004 assign-type-mismatch, L1005 return-type-mismatch, L1006 missing-parameter, L1007 redundant-parameter, L1008 duplicate-index, L1009 count-down-loop, L1010 cast-type-mismatch, L1011 close-non-object, L1012 not-yieldable, L1013 global-in-nil-env, + luna's: L1050 unknown-std-member, L1051 thread-upvalue, L1052 embed-not-literal, L1053 format-arguments, L1054 int64-compare, L1055 wait-in-iterator |
| `L2xxx` | suspicious (warn) | L2001 need-check-nil, L2002 unbalanced-assignments, L2003 redundant-value, L2004 missing-return, L2005 missing-return-value, L2006 redundant-return-value, L2007 newline-call, L2008 newfield-call, L2009 ambiguity-1, L2010 different-requires, L2011 inject-field, L2012 duplicate-set-field, L2013 discard-returns, L2014 deprecated, L2015 invisible, L2016 unreachable-code, L2017 code-after-break, + luna's: L2050 unchecked-result (`nil, message, code` dropped), L2051 dynamic-require, L2052 pcall-of-call, L2053 self-assignment |
| `L3xxx` | style (warn) | L3001 unused-local, L3002 unused-function, L3003 unused-label, L3004 unused-vararg, L3005 redefined-local, L3006 empty-block, L3007 redundant-return, L3008 lowercase-global, L3009 trailing-space (off: `fmt`'s), + luna's: L3050 std-alias (`require("std.x")`), L3051 redundant-nil |
| `L4xxx` | complexity (warn) | L4001 unnecessary-assert, L4002 cast-local-type, + luna's: L4050 flippable-negation, L4051 bool-comparison |
| `L5xxx` | perf (warn) | luna's: L5050 concat-in-loop, L5051 table-insert-append |
| `L6xxx` | pedantic (allow) | L6001 no-unknown, L6002 global-element, L6003 missing-fields, L6004 await-in-sync, L6005 undefined-env-child, L6006 spell-check, L6007 name-style-check, L6008 codestyle-check, L6009 missing-global-doc, L6010 missing-local-export-doc, L6011 incomplete-signature-doc |
| `L7xxx` | annotations (`---@`, warn) | L7001 undefined-doc-name, L7002 undefined-doc-class, L7003 undefined-doc-param, L7004 duplicate-doc-param, L7005 duplicate-doc-field, L7006 duplicate-doc-alias, L7007 doc-field-no-class, L7008 circle-doc-class, L7009 unknown-diag-code, L7010 unknown-cast-variable, L7011 unknown-operator |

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
  `docs/errors.md`. The explanations are English (decision 5).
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
- `--fix` applies the fixes marked safe (luna's lints provide them;
  LuaLS's where luna writes one: `unused-local` → `_name`, `std-alias`).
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
   explanation; `docs/errors.md` lists all of them.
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
