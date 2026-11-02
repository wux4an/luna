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
- [x] **T5: untrusted** (native.c, sqlite.lua)
  - Acceptance: limits, authorizer, `timeout`, heap limit, `quick_check`,
    each with the spec's hostile test.
- [x] Checkpoint (every suite, bootstrap, adversarial review of the code)
  - 2026-10-13: the review of the code found 13 defects (a use-after-free,
    transactions broken inside tasks, ways to commit after a failure);
    each fixed with a test that failed first (spec decision 8).
- [x] **T6: docs** (AGENTS.md, README.md, tasks/std-4-network.md, internals/specs/std-conventions.md)
- [x] Final checkpoint (every suite, cross, bootstrap)
  - 2026-10-13: every suite green (cross included); bootstrap gen 2 ==
    gen 3 with SQLite inside; with -O size a binary that opens a
    database and queries it is about 1.25 MB.
