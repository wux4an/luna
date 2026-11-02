# Plan: `--watch` — `fs.watch`, load trace, `luna run --watch`, `luna test --watch`

Specs: [`watch.md`](../../../internals/specs/watch.md) (map),
[`std-fs-watch.md`](../../../internals/specs/std-fs-watch.md), [`run-watch.md`](../../../internals/specs/run-watch.md),
[`test-watch.md`](../../../internals/specs/test-watch.md).
Tasks: [`tasks/todo.md`](todo.md). Previous plans: `tasks/archive/`.

## Architecture decisions

1. **One watcher model, two backends.** `fs.lua` keeps the watched paths,
   the snapshots (`lstat` of every watched path and of the entries of
   watched directories) and the batching; a backend only says *which*
   paths may have changed. Polling says "all of them" every interval;
   inotify names them. Events always come from comparing snapshots, so
   both backends report the same thing.
2. **inotify on directories only**, from the core (`inotify_init1`,
   `inotify_add_watch`, a `poll(2)` read with a timeout); names are
   filtered in Lua.
3. **The trace is written by the runtime** (`luna_runtime_trace`), called
   from `luna_runtime_load_file` and from `@std.embed`'s disk reads; it
   reads and unsets `LUNA_TRACE` once.
4. **`luna run --watch` is an embedded Lua pipeline** (`src/run/watch.lua`
   → `luna.run.watch`) started by `cmd_run.c`, like `luna test`.
5. **The `luna test` runner becomes a function** over a list of files that
   also returns each file's trace; `--watch` loops over it.

## Dependency graph

```
T2 fs.watch model + polling ─ T3 inotify backend ─┐
T4 load trace ─────────────────────────────────────┼─ T5 run --watch ─ T6 test --watch ─ T7 docs
```

## Risks

| Risk | Impact | Mitigation |
|---|---|---|
| Timing-dependent tests (debounce, polling) are flaky | High | Tests wait for events with generous timeouts, never sleep a fixed time before asserting; the 0.02 s polling backend makes them fast |
| inotify under qemu-user | Medium | qemu translates inotify; the binary harness covers it; polling is the fallback |
| A restart leaves a process from the previous run | High | Each run in its own group; tests check the old pid is gone |
| Editors' save patterns (rename over, delete + create) | Medium | Directory watches + before/after snapshots; explicit tests per pattern |

## Checkpoints

- After T4: `fs.watch` and the trace; smoke + bootstrap.
- After T7: every spec's criteria; smoke + bootstrap.
