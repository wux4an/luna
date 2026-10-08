# Todo: @std.url

- [ ] **T1: test data pinned** (scripts/deps.lock)
- [ ] **T2: parser** (`src/std/url/url.lua`, `tests/std/url_test.lua`)
  - Acceptance: every `urltestdata.json` case passes except the listed
    IDNA ones; punycode tests pass.
- [ ] **T3: API** (resolve, build, query, encode, decode)
  - Acceptance: the spec's examples, build round-trips.
- [ ] **T4: docs and checkpoint**
