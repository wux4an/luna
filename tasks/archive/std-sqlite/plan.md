# Plan: @std.sqlite

Spec: [internals/specs/std-sqlite.md](../../../internals/specs/std-sqlite.md).

Dependency order: SQLite comes in and builds in every mode (luna, the
bootstrap, `luna build`, cross) before code uses it; the core's values
and rows before the API; the API before transactions and the rest; a
security review closes the work.

1. **Source and linking** — SQLite 3.54.0's amalgamation in
   scripts/deps.lock, `build.conf` with the compile options, a core that
   opens a database and reports `sqlite.version()`; luna, the bootstrap
   and `luna build` link it; binary size measured.
2. **Connections, values, rows** — `open` and its defaults, `exec`, `run`,
   `one`, `all`, `value`, `rows`, `prepare`; values both ways; errors and
   codes; the statement cache.
3. **Transactions** — `tx` that raises, rollback rules, failed commits,
   savepoints from SQLite's state, the owning task.
4. **Functions, backup, closing** — `func` under `lua_pcall` with
   DIRECTONLY/innocuous, functions in the connection's environment,
   `backup` through `VACUUM INTO`, `close` rules; threads.
5. **untrusted** — limits, the authorizer, `timeout` and `interrupt`,
   the heap limit, the file checks.
6. Checkpoint: every suite, bootstrap, adversarial review of the code.
7. **Docs** — AGENTS.md, README, the round 4 map, the conventions' code.

Risks: Lua errors and yields crossing SQLite's C frames (functions,
authorizer, progress handler: all under `lua_pcall` or in C only); SQLite's size in a binary (the amalgamation is ~9 MB of C);
warnings or Clang quirks in its 250 000 lines (compiled with `-w` as
third-party code); int64 values across the C boundary; statements left
alive by loops that end early (finalized by `__gc` and `close`).
