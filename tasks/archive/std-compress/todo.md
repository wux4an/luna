# Todo: @std.compress

Every task: a failing test first where there is behavior, the suites it
touches green (also as binaries), one commit.

- [x] **T1: sources and linking** (scripts/deps.lock, src/std/compress/build.conf, an empty native.c)
  - Acceptance: luna, the bootstrap (gen 2 == gen 3) and `luna build`
    link the three libraries; luna has one zlib and one zstd, or the
    module's are renamed (decision recorded); `luna cc -gz` still works.
- [x] **T2: fixtures** (tests/std/compress_data/, brotli testdata in scripts/deps.lock)
- [x] **T3: gzip, zlib, deflate** (native.c, compress.lua, compress_test.lua)
  - Acceptance: round trips (levels, sizes, pieces), the tools' files,
    every error code, `max` and the bomb, multi-member gzip, `flush`,
    reproducible output, `detect`.
- [x] **T4: zstd**
  - Acceptance: the same, plus the window limit.
- [x] **T5: brotli**
  - Acceptance: the same, plus brotli's test data.
- [x] Checkpoint (suites, bootstrap, security review: decisions 7 and 8)
- [x] **T6: docs**
- [x] Final checkpoint (suites, bootstrap, cross, interop with the tools, sizes; archive)
  - 2026-10-12: every suite (cross included) and the bootstrap green,
    gen 2 == gen 3; gzip, brotli, zstd and Python's zlib read all 96 files
    luna makes (interop/interop.sh); with -O size a binary is about 300 KB
    with gzip, zlib or deflate, 680 KB with zstd and 1.1 MB with brotli
    (a module per format: decision 7).
