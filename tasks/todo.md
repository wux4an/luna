# Todo: @std.sqlite

Every task: a failing test first where there is behavior, the suites it
touches green (`sh tests/run.sh std:sqlite`, also as a binary), one
commit.

- [x] **T1: source and linking** (scripts/deps.lock, src/std/sqlite/{build.conf,native.c,sqlite.lua}, src/std/std.{c,h})
  - Acceptance: `sqlite.version()` is "3.54.0" in `luna run` and in a
    built binary on the three targets; the bootstrap reaches gen 2 ==
    gen 3; the binary's size noted.
- [x] **T2: connections, values, rows** (native.c, sqlite.lua, tests/std/sqlite_test.lua)
  - Acceptance: the spec's value table both ways, every reading
    function, named and positional values, the cache, the defaults,
    every error code.
- [x] **T3: transactions** (sqlite.lua, native.c)
  - Acceptance: the spec's transaction rules, each with a test (a failed
    `tx:run` never committed, failed COMMIT rolled back, savepoints,
    SQLite's own rollback, another task raising, manual COMMIT raising).
- [x] **T4: functions, backup, closing** (native.c, sqlite.lua)
  - Acceptance: `func` (raise, yield, innocuous, DIRECTONLY, collected
    when self-referencing), `backup` (snapshot, stale siblings, no
    partial file), `close` rules, a thread with its own connection.
- [ ] **T5: untrusted** (native.c, sqlite.lua)
  - Acceptance: limits, authorizer, `timeout`, heap limit, `quick_check`,
    each with the spec's hostile test.
- [ ] Checkpoint (every suite, bootstrap, adversarial review of the code)
- [ ] **T6: docs** (AGENTS.md, README.md, tasks/std-4-network.md, docs/specs/std-conventions.md)
