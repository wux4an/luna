# Plan: luna's error codes and `luna lint`

Spec: [`internals/specs/luna-lint.md`](../../internals/specs/luna-lint.md) (ids
`luna-diagnostics`, `luna-lint`).

## Approach

```
src/cmd/diagnostics/            luna.cmd.diagnostics
  codes/e01.lua … l7.lua        the registry: code, name, kind, group, level, summary, explain
  codes.lua                     lookup by code or name, checks, the generated index
  render.lua                    rustc's layout, short, JSON (colors through @std.color/@std.tty)
  classify.lua                  a Lua error message -> its code (syntax, runtime, modules)
src/cmd/explain/explain.lua     `luna --explain <code|name>` (a flag of the app)
src/cmd/lint/                   `luna lint`: paths, levels, -W/-A/-D, cache, --fix, --list, --explain
src/luals/plugin.lua            + registers luna's lints (proto.diagnostic.register)
src/luals/core/diagnostics/     luna's lints, one LuaLS diagnostic module each
```

- **Spike done** (2026-10-19): a diagnostic registered by the plugin
  (`proto.diagnostic.register` plus `proto.define`'s default tables) and
  loaded from `<plugin dir>/core/diagnostics/<name>.lua` (the plugin's
  directory is on LuaLS's `package.path`) is reported by `--check`, in
  its worker processes too, with LuaLS's types at hand.
- **Levels are luna's**: LuaLS runs the diagnostics the configuration
  enables (groups that are not `allow`); luna maps each name to its
  code, group and level and decides what is an error.
- **Errors of a running program**: the runtime (`src/runtime/runtime.c`)
  prints `progname: message` plus the traceback. Under `luna run` and
  `luna test` (never in a built binary) luna puts a reporter in the
  registry (`luna.report_error`); when present, the runtime hands it the
  message and the traceback, and it renders them with their code, then
  (the middleware) checks the traceback's files and adds what explains
  the error. Without it (binaries) nothing changes.
- **Cache**: a lint result per file is kept in luna's cache under the
  sha256 of the file, its project's configuration, LuaLS's version and
  luna's; a project whose files did not change checks in milliseconds.
  LuaLS checks a whole directory at once, so a run checks the files
  whose results are missing and reuses the rest.

## Order and checkpoints

1. The registry and `luna --explain` (T1), the renderer (T2). Each code
   range then arrives with its explanations and fixtures.
2. luna's own errors with codes: syntax and runtime through the
   reporter (T3), modules, build, embed, projects, command line, tests
   (T4).
3. `luna lint` on LuaLS (T5), luna's own lints (T6), the cache (T7),
   `--fix` (T8).
   Checkpoint: every suite, bootstrap.
4. The middleware: `luna build` refuses error-level lints; a failing
   `luna run`/`luna test` is explained; `LUNA_LINT=off`, `--no-lint`,
   `[lint] enabled` (T9).
5. Dogfooding: `luna lint` on this repository, its errors fixed (T10).
6. `internals/errors.md` generated, docs (T11).

## Risks

| Risk | Mitigation |
|---|---|
| ~150 codes to explain well | each range is a task with its fixtures; the registry test refuses a code without explanation or fixture |
| Classifying Lua's messages by text | Lua 5.1's messages are fixed (ldebug.c, llex.c, lparser.c, lauxlib.c); a message no rule knows is `E0299`/`E0199` with its text, never lost |
| LuaLS's internals change (`proto.diagnostic`, `parser.guide`) | pinned version; the suite runs luna's lints on fixtures, so an update that breaks them fails there |
| 3 s per check | cache by content; checks only in `lint`, `build` and after failures |
| The reporter runs Lua after the program failed (a broken state) | it runs in a fresh Lua state of its own, given the message and the traceback as strings |
| Messages translated, codes not | codes and names are never translated; the explanations go through the i18n catalogs |
