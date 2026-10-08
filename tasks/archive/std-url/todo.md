# Todo: @std.url

- [x] **T1: test data pinned** (scripts/deps.lock)
- [x] **T2: parser** (`src/std/url/url.lua`, `tests/std/url_test.lua`)
  - Acceptance: every `urltestdata.json` case passes except the listed
    IDNA ones; punycode tests pass.
- [x] **T3: API** (resolve, build, query, encode, decode)
  - Acceptance: the spec's examples, build round-trips.
- [x] **T4: docs and checkpoint**
  - 2026-10-08: every suite (cross included) and the bootstrap green,
    gen 2 == gen 3.
