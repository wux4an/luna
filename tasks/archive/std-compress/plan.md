# Plan: @std.compress

Spec: [internals/specs/std-compress.md](../../../internals/specs/std-compress.md).

Dependency order: the libraries come in and build in every mode (luna,
the bootstrap, `luna build`) before code uses them, with the question of
luna's own zlib and zstd settled first; the fixtures exist before the
tests that read them; one format end to end (gzip) fixes the shape of
the core before the others follow it; a security review closes the core.

1. **Sources and linking** — zlib 1.3.2 (no `gz*.c`), brotli 1.2.0 and
   zstd 1.5.7 (no assembly, no legacy, no dictionary builder) in
   scripts/deps.lock, a `build.conf`; an empty core that links all three.
   Settle luna's two copies of zlib and zstd (one copy, or `Z_PREFIX` and
   renamed symbols) and prove it: luna, the bootstrap (gen 2 == gen 3)
   and `luna build` all link; LLVM's compressed debug sections still work
   (`luna cc -gz`).
2. **Fixtures** — `tests/std/compress_data/make.sh` (gzip, brotli, zstd in
   an Alpine container): files of each format, multi-member gzip, damaged
   and truncated ones, a bomb; brotli's `testdata.txz` pinned.
3. **gzip, zlib, deflate** — the core's streams over zlib and
   `compress.lua`: one-shot and streams, levels, `flush`, `finish`,
   errors and codes, `max`, multi-member gzip, reproducible headers,
   `detect`.
4. **zstd** — the same contract over `ZSTD_CCtx`/`ZSTD_DCtx`, the window
   limit.
5. **brotli** — the same contract over the brotli encoder and decoder,
   its test data.
6. Checkpoint: every suite, bootstrap, adversarial security review
   (limits, bombs, malformed input, memory).
7. **Docs** — AGENTS.md, README, the round 4 map, the spec's decisions.
8. Final checkpoint: every suite, bootstrap, cross, the tools read what
   luna makes (make.sh's interop step), the binary sizes per format
   measured; archive the plan.

Risks: the clash with luna's own zlib/zstd (symbols, versions, the
fixed point); brotli's `model` attribute with Clang; binary size (brotli's
dictionary is ~120 KB, zstd's compressor is large) and keeping each
format out of programs that do not use it; output that must not grow
quadratically or past `max` in one C call.
