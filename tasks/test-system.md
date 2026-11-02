# Plan: the test system

Spec: [`internals/specs/tests.md`](../internals/specs/tests.md).

- [x] Measure each suite (the std binaries took 559 s of ~760 s).
- [x] `tests/std/binaries.sh` and `run.sh`: modules as arguments,
      `LUNA_TEST_TARGETS`, the shared cache `build/tests/cache/`.
- [x] `tests/run.sh`: suites, items, profiles, `--changed`, `-n`, `-v`,
      logs, times and summary.
- [x] Ordinary builds in tests/run and tests/project use the shared cache.
- [x] `tests/lua/` → `tests/run/`.
- [x] `xmake smoke [selection]`; `xmake bootstrap` runs `quick` with gen 3.
- [x] `Justfile`.
- [x] tests/README.md, AGENTS.md.
- [x] Verify: `sh tests/run.sh all`, `xmake bootstrap`.
