# Plan: toolchain tools and compiler-rt

Spec: [`internals/specs/toolchain-tools.md`](../../../internals/specs/toolchain-tools.md).
Tasks: [`tasks/todo.md`](todo.md). Previous plan: `tasks/archive/luna-build/`.

## Architecture decisions

1. LLVM tool sources unchanged, compiled in gen 0 from its LLVM clone
   inside the backend; they are entered through their `llvm_*_main`.
2. TableGen `.inc` files are generated in the container (`build/gen0/tblgen/`)
   per tool, and each tool compiles with its own include dir.
3. A single dispatch point (`dispatch.cpp`): subcommand or argv[0].
4. compiler-rt: full copy per target in `target.sh`; the bundle stamp
   now also depends on `target.sh`.

## Risks

| Risk | Impact | Mitigation |
|---|---|---|
| A tool drags in an unexpected dependency (like objdump → curl) | High | Already checked library by library; the gen 0 link would catch it |
| Size of luna | Medium | Measure before/after; objdump (disassemblers) is already out |
| Sanitizers in static binaries | Medium | Test each one; document the ones LLVM does not support |
