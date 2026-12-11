# Spec: luna's command line on `@std.cli`, and `src/cmd/`

Status: **implemented**. Asked for by the user (2026-10-06): everything about
the command line lives in `src/cmd/`, one directory per command, and
luna's own CLI is an `@std.cli` app with the Go prototype's colors.

## Objective

One place for the command line, with one convention every command
follows, and a CLI that is built with luna's own library: the same help
layout, errors, suggestions, completions and docs as any `@std.cli`
program, in color on a terminal.

## Layout

```
src/cmd/
  main.c              process entry: the backend's tools first, the
                      `luna run <file>` fast path, then the Lua app
  cmd.lua             the app (luna.cmd): every command, its flags and help
  lib/                code shared by commands (luna.cmd.lib.<name>):
                      config.lua (Luna.toml), paths.lua
  <command>/          one directory per command:
    <command>.lua     the command (cli.command) and what it does   -> luna.cmd.<command>
    <file>.lua        its pipeline, if any                         -> luna.cmd.<command>.<file>
    <file>.c          its C, if any (only `run`)
```

- A command's directory holds everything about it; nothing about the CLI
  stays elsewhere in `src/` (`src/cmd/build/`, `src/cmd/test/`, `src/cmd/run/`,
  `src/project/`, `src/cmd/main.c` and `src/cmd/cmd_*.c` go).
- Every `.lua` under `src/cmd/` is embedded as `luna.cmd.<path>`
  (`build/resolve.lua` → `luna.cmd.build.resolve`; a directory's own file
  is the directory's module: `build/build.lua` → `luna.cmd.build`,
  `cmd.lua` → `luna.cmd`).
- A command module returns its `cli.command` (or `cli.group`); `cmd.lua`
  adds them. Its function turns the flags into the pipeline's options and
  returns the exit code; user errors print `luna <command>: <message>` and
  give 1.

## Behavior

- Help, usage errors (code 2), suggestions, `luna completion
  bash|zsh|fish` and `luna help <command>` come from `@std.cli`; the
  drop-in tools are listed in their own section and a closing note.
- `luna run <file> [args]` (the first argument after `run` not starting
  with `-`) runs the script from C without loading the CLI: `luna run`
  starts as fast as before. Every other `luna run` goes through the app.
  The script always runs in its own Lua state.
- `luna version` and `luna --version`: `luna <version> (backend API <n>)`.
- Colors: `@std.cli`'s default theme (the prototype's look) on a
  terminal, none with `NO_COLOR` or when not a terminal.

## `@std.cli` additions

- Themes: `cli.app(..., {theme = {...}})` over a default theme; `false`
  turns colors off. Roles: `usage`, `heading`, `options`, `examples`,
  `command`, `flag`, `description`, `error`.
- `:section(title)` takes the heading as written ("Drop-in tools").
- `:epilog(text)`: a paragraph at the end of the help.
- `app:test(argv, {colors = depth})` to check colored output.

## Testing strategy

The existing suites keep their meaning, with the messages and codes of
`@std.cli` (usage errors are code 2 now). `tests/compiler/tools.sh`
compares the help's commands and tools with the backend's table. Unit
tests move with their modules' names (`luna.cmd.*`). `@std.cli`'s tests
cover themes, sections and epilogs.

## Success criteria

1. `src/` has no command-line code outside `src/cmd/`.
2. `luna run file.lua` starts as fast as before (within noise).
3. `xmake smoke` and `xmake bootstrap` green.

## Decisions

1. The fast path for `luna run <file>`: loading `@std.cli` and its
   modules costs about 18 ms, as much as starting luna; scripts must not
   pay it.
2. **The script runs in a Lua state of its own** (`run_script` in
   `src/cmd/run/run.c`, exposed to the app as `luna.cmd.native`): the
   command line's modules and globals never reach it.
3. **`luna run` reads its own flags** (`passthrough` and
   `ctx:usage_error`): what follows the file is the script's, even when it
   looks like a flag.
4. **Pipeline errors stay `luna <command>: <message>`, code 1**
   (`luna.cmd.lib.ui`, red on a terminal); only usage errors changed (code
   2, the hint to `--help`).
5. The app module is `src/cmd/cmd.lua` (`luna.cmd`), by the same rule as
   every command (a directory's own file is the directory's module); the
   shared code is `lib/config.lua`, `lib/paths.lua` and `lib/ui.lua`.
6. The help lists every environment variable luna reads (the cache's
   and the color policy's; `LUNA_TRACE` is internal) in its own section.
7. **`luna --llms` prints a primer for AI agents** (`src/cmd/llms/llms.lua`,
   a flag of luna beside `--explain` and `--tour`, handled before
   @std.cli asks for a command): Markdown on stdout, no server, no file.
   It is **English only and not passed through `t()`**: it is read by a
   model, which reads English best, and a translated primer would be six
   texts to keep true instead of one. Only its one-line entry in
   `luna --help` is a normal message, with its six translations. The
   i18n check reads the `t("…")` calls of `src/cmd/`, so the primer (plain
   strings) is outside it without any exception. The list of `@std`
   modules is generated when it is printed, never written in the text:
   the module names come from `src/std` (in luna's tree) or the library
   installed beside luna, the summaries from the first sentence of each
   module's top comment with `luna.cmd.doc.comments`, the functions that
   build `luna doc @std`'s model, so both agree line by line. It is not
   `luna doc @std`'s model itself because that one needs LuaLS (about 11
   s on a cold cache); the primer answers in about 0.1 s. The files of the
   documentation (`lib/luna/docs/llms.txt`, `llms-full.txt`) are named
   with their real path only when they are installed.
   `tests/build/unit/llms_test.lua` keeps it true: every `luna <command>`
   and every flag it names exists, every `@std.<x>` is a module, and
   every module is listed.
   Kept true for 0.2.1 (2026-12-11): the target paragraph states what `platforms.UNSUPPORTED` says (empty: no module
   is refused with E0413) and a test fails if that table ever lists one while the primer claims none; the module list
   of an installed luna adds `@std.build` from the library's `@luna/build.lua` (it is listed, and the build script
   section says it exists only in `build.lua`).
