# Plan: `@std.embed`

Spec: [`internals/specs/std-embed.md`](../../../internals/specs/std-embed.md). Tasks:
[`tasks/todo.md`](todo.md). Previous plans: `tasks/archive/`.

## Architecture decisions

1. Declarations are found on the compiled bytecode by `luna.internal.compile`,
   like `require`: chained calls, locals and upvalues holding a literal
   `require("@std.embed")`.
2. One C matcher (`src/std/embed/match.c`) for build and run, exposed to the
   pipeline as `luna.internal.embed_match`.
3. `#embed` (C23) in the generated `main.c`; a declaration table keyed by
   (chunkname, patterns) passed to the runtime and stored in the registry.
4. The native module finds the caller's chunkname with `lua_getinfo`; in a
   binary it only reads the table, in `luna run` only the disk.

## Dependency graph

```
T2 matcher (C) + internal.embed_match ─┬─ T4 @std.embed, disk mode ─┐
T3 detection in compile ───────────────┴───────────────────────────┴─ T5 luna build + runtime ─ T6 docs
```

## Risks

| Risk | Impact | Mitigation |
|---|---|---|
| Register tracking misses a declaration form | Medium | Runtime error in binaries for undeclared calls, never silent; unit tests per form |
| Build and run matching diverge | High | A single C implementation used by both |
| `#embed` paths with unusual characters | Low | Absolute path from `realpath`; `"` or newline in a path is a build error |
| Bootstrap fixed point (new C files in luna) | Low | Deterministic sources; `xmake bootstrap` at each checkpoint |
| Chunkname differs between build and runtime | Medium | The key is the chunkname stored in the bytecode itself; tests run the binary from another directory |

## Checkpoints

- After T4: `@std.embed` works in `luna run`; smoke + bootstrap.
- After T6: spec criteria; smoke + bootstrap.
