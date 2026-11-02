# Plan: projects — `Luna.toml`, `luna init`, project builds, robust `luna test`

Specs: [`project.md`](../../../internals/specs/project.md) (map),
[`std-toml.md`](../../../internals/specs/std-toml.md), [`luna-init.md`](../../../internals/specs/luna-init.md),
[`build-project.md`](../../../internals/specs/build-project.md), [`test-robust.md`](../../../internals/specs/test-robust.md).
Tasks: [`tasks/todo.md`](todo.md). Previous plans: `tasks/archive/`.

## Architecture decisions

1. `@std.toml` (tomlc17) is the only TOML parser; luna's own pipelines load
   `@std` (as `luna run` does) to read `Luna.toml`.
2. `luna.project` (embedded Lua, `src/project/`) owns the schema, the
   validation and the root discovery; build, run, test and init use it.
3. Root-relative chunknames need control over module loading in `luna run`
   and `luna test`: a searcher in the common runtime loads `<root>/?.lua`
   and `<root>/lib/?.lua` with chunknames relative to the root; the root is
   stored in the registry (also for `@std.embed` on disk).
4. `luna.internal.run` grows per-job output capture and timeouts; `luna test`
   builds on it.
5. `git init` is written natively by `luna init` (the files `git init`
   creates), never by running git.

## Dependency graph

```
T2 @std.toml ─ T3 luna.project ─┬─ T4 root-relative chunknames ─┬─ T6 build/run project mode ─ T7 reproducible builds
                                ├─ T5 luna init                 └─ T8 robust luna test
                                                                                 └─ T9 docs
```

## Risks

| Risk | Impact | Mitigation |
|---|---|---|
| Root-relative chunknames change messages seen in tests and by users | Medium | One task (T4) updates run, test, build and embed together; parity tests guard them |
| Reproducibility broken by paths in debug info or temporary names | Medium | `-ffile-prefix-map`; a test that builds two copies at different paths in every mode |
| Parallel test output interleaving | Low | Captured per file, printed in discovery order |
| tomlc17 API/behavior surprises | Low | Its own `toml-test` compliance; our tests per type |
| Native `.git` layout differs from git's | Low | Mirror `git init`'s files exactly; documented in the spec |

## Checkpoints

- After T4: project model and chunknames; smoke + bootstrap.
- After T7: build side complete; smoke + bootstrap.
- After T9: every spec's criteria; smoke + bootstrap.
