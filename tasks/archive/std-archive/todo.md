# Todo: @std.archive

Every task: a failing test first where there is behavior, the suites it
touches green (`sh tests/run.sh std:archive`, also as a binary), one
commit.

- [x] **T1: fixtures** (tests/std/archive_data/make.sh, the archives, MANIFEST)
  - Acceptance: the real tools' archives of every kind in the spec's
    testing strategy, hostile and damaged ones, committed with a
    manifest of names, kinds, sizes and checksums.
  - Verify: make.sh regenerates them; the manifest matches.
- [x] **T2: tar reader** (src/std/compress/compress.lua `_step`, src/std/archive/internal/source.lua, tar.lua, tests/std/archive_test.lua)
  - Acceptance: every tar fixture reads to its manifest, from a path, a
    string and a stream; damaged and truncated ones give their codes,
    never a raise or a hang; pax and GNU limits hold.
- [x] **T3: tar writer** (tar.lua)
  - Acceptance: round trips (names past 100 bytes, sizes, links, modes,
    times, gzip, zstd) to a path, a stream and memory; same input, same
    bytes; a reader without `size` raises.
- [x] **T4: zip reader** (src/std/archive/zip.lua)
  - Acceptance: every zip fixture reads to its manifest, `find` works,
    zip64 and the stub; disagreeing headers, bad CRCs, encryption and
    other methods give their codes.
- [x] **T5: zip writer** (zip.lua)
  - Acceptance: round trips (store/deflate choice, zip64 past 4 GiB of
    offsets simulated with a sparse stream, data descriptors for readers,
    modes, UTF-8, times); same input, same bytes.
- [x] **T6: extraction** (src/std/archive/internal/extract.lua, tar.lua, zip.lua)
  - Acceptance: every hostile fixture refused with `"unsafe"` and nothing
    written outside; `max`, `entries`, `strip`, `filter`, `overwrite`,
    modes without setuid; devices skipped.
- [x] **T7: @std.archive** (src/std/archive/archive.lua)
  - Acceptance: detection by content and extension, `open`, `extract`,
    `create` (walk order, `base`, `follow`, `mtime`, no partial output),
    `list`, `writer`; reproducible at two paths.
- [x] Checkpoint (every suite, bootstrap, security review)
  - 2026-10-13: a fresh-context review of the code found 13 defects (two
    escapes, a hang, a CPU sink); each fixed with a test that failed
    first (spec decision 12).
- [x] **T8: docs** (AGENTS.md, README.md, tasks/std-4-network.md, the spec)
- [x] Final checkpoint (every suite, cross, bootstrap, interop, sizes; archive the plan)
  - 2026-10-13: every suite green (cross included, 30 min); bootstrap
    gen 2 == gen 3 (its quick run's only failure was url_test's timing
    ratio under load, passing alone); interop.sh: GNU tar, bsdtar,
    Info-ZIP and Python read all of luna's archives (28 checks); with
    -O size a binary is about 504 KB with @std.archive.zip, 898 KB with
    .tar (zstd) and 993 KB with both.
