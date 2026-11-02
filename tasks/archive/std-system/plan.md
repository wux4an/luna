# Plan: `@std` system modules — conventions, path, fs, env, time, process

Specs: [`std-system.md`](../../../internals/specs/std-system.md) (map),
[`std-conventions.md`](../../../internals/specs/std-conventions.md), [`std-path.md`](../../../internals/specs/std-path.md),
[`std-fs.md`](../../../internals/specs/std-fs.md), [`std-env.md`](../../../internals/specs/std-env.md),
[`std-time.md`](../../../internals/specs/std-time.md), [`std-process.md`](../../../internals/specs/std-process.md).
Tasks: [`tasks/todo.md`](todo.md). Previous plans: `tasks/archive/`.

## Architecture decisions

1. **Error helper header-only** (`src/std/errors.h`, `static` functions):
   every native module includes it, so a binary that links several
   modules never has duplicate symbols and hello world gets nothing.
2. **Mixed modules** are recognized by their files (`<name>.lua` without
   `---@meta` + `native.c`). The core is preloaded as `@std.<name>.native`
   (`luaopen_std_<name>_native`); `resolve` adds it to `natives` when the
   module's Lua requires it, and rejects that name from user code.
3. **One implementation for luna and programs:** `fs` and `process` own
   the C; `luna.internal` loses its file helpers and its pool, and the
   pipelines (`luna.build/test/project`) use `@std.fs`/`@std.process`
   (they can already load `@std`).
4. **Binary parity harness:** every `tests/std/*_test.lua` is also built
   with `luna build` and run as a binary (x86_64, and aarch64/riscv64 under
   qemu when the bundles exist). A standalone `@std.test` file exits 0 even
   on failure, so the harness fails on any `✗` line and on no `✓` line.
5. File objects wrap `FILE *` (shared with `print`/`io`); process I/O uses
   file descriptors with `poll`.
6. Signal forwarding lives in the process core and is used by the
   `luna test` pool too.

## Dependency graph

```
T2 conventions ─ T3 mixed modules + fs.read/write ─┬─ T4 path
                                                   ├─ T5 fs metadata/dirs/copy ─ T6 fs files+stdio ─ T7 fs walk+glob ─ T8 luna.internal → fs
                                                   ├─ T9 env
                                                   └─ T10 time clocks ─ T11 time calendar/text
T9, T11 ─ T12 process run/output ─ T13 process spawn ─ T14 luna test → process
all ─ T15 docs
```

## Risks

| Risk | Impact | Mitigation |
|---|---|---|
| Moving luna's internals onto `fs`/`process` breaks build/test/init | High | Their own tasks (T8, T14) after the modules are tested; smoke + bootstrap right after |
| Signals: forwarding races, handlers left installed | High | Signals blocked while registering; tests that `INT` Luna with live children and check no process survives |
| Pipe deadlocks with large data | Medium | `poll` loop feeding and draining together; 10 MB both-ways test |
| strftime/RFC 3339 edge cases | Medium | Directive-by-directive tests; Go's duration examples |
| Differences between targets (musl on arm64/rv64) | Medium | Binary parity harness under qemu for every module |
| `**` in the shared matcher changes `@std.embed` | Low | `**` only reachable from `fs.glob`; embed's tests unchanged |

## Checkpoints

- After T3: conventions and mixed modules proven in both modes; smoke + bootstrap.
- After T8: `path` and `fs` complete, luna on `fs`; smoke + bootstrap.
- After T11: `env` and `time`; smoke + bootstrap.
- After T15: every spec's criteria; smoke + bootstrap.
