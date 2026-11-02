# Spec: `--watch` (capability map)

Status: **implemented**. Plan and tasks: `tasks/archive/watch/`.

## Objective

Save a file and see the result: `luna run --watch` restarts the program
and `luna test --watch` re-runs the tests that the change affects, both
reacting only to the files the program actually uses. The file watching
underneath is a public API, `fs.watch`, so programs (dev servers, build
tools, config reloads) get the same tested implementation.

## Capability map

| id | Responsibility | Depends on | Spec |
|---|---|---|---|
| `fs-watch` | `@std.fs.watch`: watch files and directories (recursively on request) for creation, modification and removal, atomic saves included; batched and debounced events; inotify on Linux, polling as the fallback | std-fs | [`std-fs-watch.md`](std-fs-watch.md) |
| `load-trace` | `luna run` and the `luna test` child record every file they load from disk (entry, `require`d modules, `@std.embed` reads, `Luna.toml`), appended as it happens, when luna asks for it | — (runtime) | in [`run-watch.md`](run-watch.md) |
| `run-watch` | `luna run --watch`: run the program in its own process group, watch what it loaded, restart it on a change (TERM, then KILL after a grace), keep watching after it exits; separator lines, `--clear` | fs-watch, load-trace, std-process | [`run-watch.md`](run-watch.md) |
| `test-watch` | `luna test --watch`: a full run, then on each change only the test files whose loaded files include it (a changed test file: itself; a new test file: it; `Luna.toml`: everything) | fs-watch, load-trace, test-robust | [`test-watch.md`](test-watch.md) |

Build order: fs-watch → load-trace → run-watch → test-watch.

## Decisions (taken with the user)

1. **What is watched is what was loaded** (Bun, Deno), not every `.lua`
   under a directory (nodemon): precise, never triggered by `dist/` or
   `.git`, and the same for a single script anywhere. Adding a `require`
   changes a watched file, so the graph updates itself on the next run.
2. **`fs.watch` is public.**
3. **`luna test --watch` re-runs only the affected test files** (Jest,
   Vitest).
4. **A restart prints a separator** (`── restarting: src/greet.lua changed
   ──`) and keeps the previous output; `--clear` clears the screen first.

## Assumptions

1. Linux uses inotify, watching the **directories** of watched files and
   filtering by name: editors that save by writing a temporary file and
   renaming it over the original replace the inode, which a watch on the
   file itself would lose. Polling (stat every interval) is the fallback
   when inotify cannot be used (watch limits, other systems later).
2. Events are batched: changes that arrive within a short debounce
   (50 ms) produce one restart.
3. The traced files are absolute paths; the child appends each one to a
   file luna gives it (an internal environment variable), so a server
   that never exits still reports what it loads.
4. Ctrl-C ends the watcher and the program (the program runs in a process
   group with signal forwarding, internals/specs/std-process.md).
5. The program keeps the terminal's stdin (interactive programs work);
   the watcher reads nothing from it.

## Out of scope

Hot module replacement (reloading modules inside a running program),
watching `luna build` (rebuild on change), keyboard shortcuts in watch
mode (rerun all, quit).
