# Plan: `luna build`

Spec: [`internals/specs/luna-build.md`](../../../internals/specs/luna-build.md). Tasks:
[`tasks/todo.md`](todo.md).

## Summary

`luna build app.lua` compiles the entry and its Lua modules to bytecode with the
Lua 5.1.5 parser, generates a `main.c` that only holds data (bytecode +
module table), compiles a cached runtime per target (VM + entry
shared with `luna run`) and links a static executable with the embedded
compiler. The pipeline is written in Lua and embedded in luna.

## Architecture decisions

1. **Common entry in `src/runtime/runtime.c`.** `luna run` and the binaries
   share the state code, the `arg` table, the traceback and the exit code.
   It takes a preload callback, so the runtime does not depend on `@std`
   (`@std.cc` does not exist in binaries). The error prefix is the
   program name (`luna:` in `luna run`).
2. **The generated C is data only.** Bytecode arrays, a
   `{name, data, size, chunkname}` table and a one-line `main` that calls
   `luna_runtime_bundle_main()`. The loading logic lives in `runtime.c`,
   compiled and tested once.
3. **`require` detection on the bytecode** (`luna.internal.compile`):
   `GETGLOBAL "require"` followed by `LOADK <string>` and `CALL A 2` is a
   literal require; any other use of `require` is a warning. It walks
   nested functions; line from `lineinfo`. It uses Lua's internal headers
   (`lobject.h`, `lopcodes.h`), only in `src/core/compiler.c`.
4. **Pipeline in Lua embedded as source.** xmake generates
   `build/gen/embedded_lua.c` from `src/build/*.lua` (it only rewrites it if the
   content changed, so as not to break incremental builds or the fixed point).
   They are registered in `package.preload` as `luna.build.<module>`.
5. **`luna.*` modules are internal.** They are also preloaded in `luna run`
   so they can be tested with Lua scripts; they are documented as internal and
   unstable, and they never go into `@std` or into binaries.
6. **The install prefix comes from the backend** (`luna_backend_prefix()`
   in the C API), so the `lib/luna/` search is not duplicated. It implies
   rebuilding the host bundle (~3 min).
7. **Runtime per target: objects compiled in parallel, joined with
   `luna ld.lld -r`** into one `runtime.o` per (target, mode), written
   atomically to the cache. Key: sha256 of the runtime sources + luna's
   version + triple + mode.
8. **Runtime sources in `lib/luna/runtime/`**, copied by xmake when
   luna is built (Lua 5.1.5 + `runtime.{c,h}`).

## Dependency graph

```
runtime.c (T1) ─────────────────────────────┐
luna.internal.compile (T2) ──┐              │
embedding + CLI + targets (T3) ─┼─ resolver (T4) ─┐
native helpers + prefix (T5) ──┴─ runtime per target + cache (T6) ─┴─ codegen + link (T7) ─ modes, cross, errors (T8) ─ docs (T9)
```

## Risks

| Risk | Impact | Mitigation |
|---|---|---|
| Lua's internal headers (`Proto`, opcodes) | Medium | Only in `compiler.c`; Lua 5.1.5 is frozen; unit tests of every form of `require` |
| Size < 400 KB | Medium | `-ffunction-sections` + `--gc-sections` + `-s`; measured in T7 and tuned there |
| xmake and generated files (rebuild/fixed point) | Medium | Rewrite only if it changed; `xmake bootstrap` at the checkpoint |
| Parallelism of the first runtime build | Low | `run_jobs` limited to the cores; atomic write of the result |
| `env -i` without `HOME` in tests | Low | The tests set `LUNA_CACHE_DIR`; without any variable, an explicit error |
