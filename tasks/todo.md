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
- [ ] **T5: brotli**
  - Acceptance: the same, plus brotli's test data.
- [ ] Checkpoint (suites, bootstrap, security review)
- [ ] **T6: docs**
- [ ] Final checkpoint (suites, bootstrap, cross, interop with the tools, sizes; archive)
