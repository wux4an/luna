# Todo: @std.sql

Every task: a failing test first, the suites it touches green
(`sh tests/run.sh std:sql`, also as a binary), one commit.

- [x] **T1: driver contract and SQLite driver** (sql.lua, internal/sqlite.lua, tests/std/sql_test.lua)
  - Acceptance: `sql.open("sqlite:…")` and `":memory:"`; `sql.use` with a
    fake driver; the SQLite driver's run/all/exec/transaction/errors/
    introspection.
- [x] **T2: tables and DDL** (internal/schema.lua)
  - Acceptance: every column type and option to DDL under each
    protection setting; relations declared; bad declarations raise.
- [x] **T3: queries** (internal/query.lua, internal/compile.lua; sql.pick, like escaping)
  - Acceptance: every operator and combination compiles to the expected
    text and values; immutability; suggestions for unknown names.
- [x] **T4: reading** (sql.lua, internal/values.lua)
  - Acceptance: all/first/find/count/exists/sql/explain; every column
    type read back; hidden columns.
- [x] **T5: writing** (sql.lua, internal/values.lua, internal/errors.lua)
  - Acceptance: insert/update/upsert/delete with RETURNING, increments,
    require_where, hooks, validation, defaults, every explained error.
- [x] **T6: relations** (internal/query.lua, sql.lua)
  - Acceptance: with/join for every kind, nested, batched, query counts.
- [x] **T7: pool and transactions** (internal/pool.lua, sql.lua)
  - Acceptance: two tasks writing never see busy; reads during a write;
    tx rules; crashes and cancellations release what they held.
- [x] Checkpoint (every suite, bootstrap, review)
  - 2026-10-19: a fresh-context review of the code found 21 defects (update
    and delete dropping joins and limits, sql_read running BEGIN, a hang
    when @std.async loads inside a transaction…); each fixed with a test
    that failed first.
- [x] **T8: migrations** (internal/migrate.lua)
  - Acceptance: up/down/to/status, checksums, missing files, the lock
    across two processes, foreign keys off.
- [x] **T9: sync and diff** (internal/diff.lua)
  - Acceptance: additive and destructive changes keep the data;
    `diff`'s text applied gives the schema.
- [x] **T10: command and logging** (internal/command.lua, sql.lua)
- [ ] Final checkpoint (every suite, cross, bootstrap, review, LuaLS)
- [ ] **T11: docs, and round 4's task files archived**
