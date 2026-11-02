# Plan: `@std` in luna and in binaries, `@std.test`, `luna test`, `@std.json`

Specs: [`internals/specs/std.md`](../../../internals/specs/std.md) (map + std-core),
[`internals/specs/luna-test.md`](../../../internals/specs/luna-test.md),
[`internals/specs/std-json.md`](../../../internals/specs/std-json.md).
Tasks: [`tasks/todo.md`](todo.md). Previous plans: `tasks/archive/`.

## Architecture decisions

1. An `@std` module lives in `src/std/<name>/`: `<name>.lua` (code, or a
   `---@meta` stub if it is native), optional `native.c`, fetched `deps/`.
2. The Lua of `@std` is embedded in luna with the `luna.build.*` generator,
   generalized; `luna build` compiles it from that copy.
3. The runtime common to both modes adds the `std.x` alias.
4. Natives are compiled into luna for `luna run`; for binaries, per
   (target, mode, module) with the runtime's cached mechanism,
   generalized.
5. `luna test` is embedded Lua (`luna.test.*`) that relaunches luna per
   file; results through a report file.

## Order and dependencies

```
T2 std-core in luna run ─→ T3 @std.test ─→ T4 luna test ─→ T5 migrate unit tests
        │                                                        │
        └──────────────→ T6 @std.json (luna run) ←───────────────┘ (its tests use luna test)
                                  │
T7 luna build: Lua @std ─→ T8 luna build: natives ─→ T9 docs
```

## Risks

| Risk | Impact | Mitigation |
|---|---|---|
| The bootstrap fixed point breaks because of generated code (embedding) | High | The generator already writes only on change; stable file order |
| Relaunching luna per file is slow | Medium | Measure with our own tests; parallelism later with `internal.run` |
| cJSON does not give line/column | Low | Computed from `return_parse_end` of `cJSON_ParseWithOpts` |
| A native used in the binary clashes with another one's symbols | Low | Only `luaopen_std_*` is global in `native.c`; the rest is `static` |
| Hello's size changes because of the alias/registration | Low | Existing size test in `build.sh` |

## Checkpoints

- After T5: `luna test` runs our own unit tests; smoke + bootstrap.
- After T9: criteria of the three specs; smoke + bootstrap; sizes measured.
