# Spec: `luna run --watch` (and the load trace)

Status: **implemented**. Plan and tasks: `tasks/archive/watch/`. Map: [`watch.md`](watch.md) (ids `load-trace`,
`run-watch`).

## Objective

`luna run --watch app.lua` runs the program and restarts it whenever a
file it uses changes, for scripts that end and for servers that never do,
without ever reacting to files the program does not use.

## Command

```
luna run --watch [--clear] [file] [-- args...]
```

- The watch flags go **before** the file: everything after the file
  belongs to the program, as without `--watch`. Without a file, the
  project's entry (as `luna run`).
- `--clear` clears the screen before each start.
- `--watch` with `-` as the file (`luna run -`, the program on stdin, see luna-repl.md decision 30) is a usage
  error: stdin is read once and there is nothing to restart.

## Behavior

```console
$ luna run --watch src/main.lua
Hello, world!
── exited with code 0 · watching 3 files ──
── restarting: src/greet.lua changed ──
Hello, Luna!
── exited with code 0 · watching 3 files ──
```

- The program runs as `luna run <file> <args>` in its own process group
  (`process.spawn` with `group = true`), with luna's stdin, stdout and
  stderr. Ctrl-C ends it and the watcher.
- **What is watched**: the files it loaded (the trace, below), plus the
  project's `Luna.toml` and the entry itself (so a syntax error at the
  first start is fixed by saving the entry).
- **A change** (one batch of `fs.watch`): the separator names the
  changed file (`src/greet.lua changed`, or `3 files changed`); a running
  program gets `TERM`, then `KILL` after 1 s; then it starts again with a
  fresh trace.
- **When the program ends by itself**: `── exited with code N · watching
  M files ──` (or `killed by signal S`), and the watcher waits for a
  change.
- Separator lines go to stderr, dimmed when stderr is a terminal. Paths
  are relative to the current directory.

## Load trace

- When the environment variable `LUNA_TRACE` names a file, the runtime
  (`src/runtime/runtime.c`) **appends the absolute path of every file it
  loads from disk** — the entry, each module found by the root searcher,
  each file `@std.embed` reads from disk — one per line, as it loads it
  (opened with `O_APPEND`, written with one `write` per line, so lines
  never interleave and a crash loses nothing written before).
- The runtime removes `LUNA_TRACE` from its environment at startup, so
  programs the traced program starts are not traced into the same file.
- Built binaries load nothing from disk and never trace.
- The watcher reads the trace incrementally (only the new lines) after
  every batch and on a short interval, so files loaded late (a server
  that `require`s on demand) are watched as soon as they are loaded.

## Technical design

- `src/cmd/run/run.c` sees `--watch` first and hands the arguments to an
  embedded Lua pipeline, `luna.cmd.run.watch` (`src/cmd/run/watch.lua`), which
  uses `@std.fs` (`watch`), `@std.process` and `@std.time`.
- The trace is a temporary file (`fs.temp_file`), truncated before each
  start and removed at the end.

## Testing strategy

`tests/watch/run_test.lua` (run by `luna test`, so a hang is a timeout):
it starts `luna run --watch` on a script in a temporary project with
`process.spawn` (stderr piped) and drives it by editing files:

- the first run, then the separator and a second run after editing a
  required module; an edit to an unrelated file in the same directory
  causes nothing;
- an atomic save restarts once;
- a server (a loop that never ends) is stopped with TERM and restarted,
  and the old process is gone;
- a module required only after a delay is watched once loaded;
- a syntax error at the first start, fixed by saving: it runs;
- `--clear` emits the clear sequence; arguments after the file reach the
  program; project mode without a file;
- `INT` to the watcher's group ends everything.

`tests/run/run.sh`: `LUNA_TRACE` lists the entry and its modules (and
nothing in a binary).

## Success criteria

1. A change to a loaded file restarts the program once; any other file
   never does.
2. No program from a previous run survives a restart or Ctrl-C.
3. Programs that end and programs that never do both work.

## Decisions

1. Flags before the file (as without `--watch`, arguments after it are
   the program's).
2. The trace is written by the child itself, as it loads, rather than
   guessed by the watcher from the source: dynamic `require`s and
   `@std.embed` reads count.

### Taken during implementation

3. A file is traced **before** it is read, so a module with a syntax
   error (or one that cannot be opened) is still watched: fixing it
   restarts the program.
4. Only what actually runs is traced: a `require` inside a function that
   never runs loads nothing (unlike `luna build`, which follows every
   literal `require`). It is traced the first time it runs.
5. `@std.embed` disk reads are traced, empty files included; the list of
   files an `embed.files` pattern matches is not (a new file under an
   embedded directory restarts nothing until something reads it).
6. **Changes between loading and watching**: the watcher reads the trace
   every 0.1 s, so a file can change after the program loaded it but
   before it is watched. A traced file whose mtime is later than the
   start of the run (the mtime of the emptied trace file, on the same
   clock) counts as changed: no edit is ever missed.
7. `luna_runtime_main` passes the first argument as `arg[0]`; the
   pipeline reads `{arg[0], ...}`.
8. Two small public additions came with it: `child:read(n, timeout)`
   (internals/specs/std-process.md) for the tests' driver, and
   `file:is_terminal()` (internals/specs/std-fs.md) to dim the separators.
