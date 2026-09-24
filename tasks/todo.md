# Tasks: toolchain tools and compiler-rt

Plan: [`tasks/plan.md`](plan.md). Each task ends with `xmake smoke`
green and a commit.

- [x] **T1: compiler-rt runtimes**
  - Acceptance: every Alpine runtime in each bundle with its per-target name; the bundle stamp includes `target.sh`; UBSan, `--coverage` and `-fprofile-instr-generate` work; ASan, TSan, MSan, LSan, dataflow, type, realtime, fuzzer and memprof are rejected before linking with a message of their own (they do not work in static binaries).
  - Verify: `tests/compiler/tools.sh` (compiler-rt section), cross with qemu.
  - Files: `scripts/target.sh`, `tests/compiler/tools.sh`, `xmake.lua`. (S)

- [x] **T2: `luna ar` and `luna ranlib`**
  - Acceptance: llvm-ar compiled from the LLVM clone; subcommand and symlink; a static library links and runs; `ar t` lists.
  - Verify: `tests/compiler/tools.sh`; `xmake bootstrap`.
  - Files: `scripts/gen0/build.sh` (sparse checkout), `src/backend/tools.cpp`, `src/backend/dispatch.cpp`, `xmake.lua`, `scripts/gen0/build.sh`. (M)

### Checkpoint 1
- [x] `xmake smoke` and `xmake bootstrap` green

- [ ] **T3: TableGen in gen 0 + `luna objcopy`/`strip`**
  - Acceptance: `.inc` files generated in the container; strip removes `.symtab`; `objcopy --strip-debug` removes `.debug_*`.
  - Verify: `tests/compiler/tools.sh`.
  - Files: `src/backend/tools.cpp`, `xmake.lua`. (M)

- [ ] **T4: `luna nm` and `luna readelf`**
  - Acceptance: symbols and headers of the three targets; existing tests without the host's `readelf`/`od`.
  - Verify: every suite.
  - Files: `src/backend/tools.cpp`, `xmake.lua`, `tests/…`. (M)

- [ ] **T5: zig-style `luna --help` + documentation**
  - Acceptance: help with Luna's commands and the drop-in tools apart; AGENTS.md, docs/compiler.md and the spec up to date.
  - Verify: `xmake smoke`, `xmake bootstrap`.
  - Files: `src/main.c`, `AGENTS.md`, `docs/compiler.md`, `docs/specs/toolchain-tools.md`. (S)

### Final checkpoint
- [ ] The spec's success criteria met
- [ ] `xmake smoke` and `xmake bootstrap` green
