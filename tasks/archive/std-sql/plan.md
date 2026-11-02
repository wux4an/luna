# Plan: @std.sql

Spec: [internals/specs/std-sql.md](../../../internals/specs/std-sql.md).

Dependency order: the driver contract and the SQLite driver first (every
other part speaks through it); tables and their DDL before queries;
queries and their compilation before running them; values before
writes; relations once reads work; the pool and the writer's turn before
transactions over them; migrations before `sync`/`diff`, which reuse
their transactions and lock; the command last. A review closes the work.

1. **Driver contract and SQLite driver** — `sql.driver`, `sql.use`,
   `internal/sqlite.lua` over @std.sqlite: run/all/exec/transaction,
   errors, introspection; `sql.open` by URL scheme.
2. **Tables and DDL** — `sql.table`, every column type and option,
   protections (`not_null`, `strict`), relations declared, CREATE
   statements per dialect.
3. **Queries** — chained, immutable queries; conditions with operators;
   fragments; select/order/limit/offset/group/having; `q:sql()`;
   unknown names raising with suggestions.
4. **Reading** — `db:all/first/find/count/exists/sql/explain`; values by
   column type (booleans, json, times, int64, enums, uuid); hidden
   columns.
5. **Writing** — insert (one, many), update (increments), upsert,
   delete, `require_where`, hooks, validation, defaults (`sql.now`,
   `sql.uuid_v7`), explained errors.
6. **Relations** — `with` (has_many, belongs_to, has_one, through;
   nested; conditions; batches), `join`/`left_join`.
7. **Pool and transactions** — connections per task, the writer's turn
   (an async mutex when loaded), `db:transaction` (tx raising,
   `tx:rollback`, nesting, read-only), crashes and cancellations.
8. Checkpoint: every suite, bootstrap, review.
9. **Migrations** — files (embedded, plain tables), `schema_migrations`,
   checksums, the lock, up/down/to, foreign keys off for rebuilds,
   status.
10. **sync and diff** — introspection compared with the schema, additive
    statements, the 12-step rebuild for the rest, `diff`'s migration text.
11. **Command and logging** — `sql.command` (status, up, down, new,
    diff), `log = true`.
12. Checkpoint: every suite, bootstrap, adversarial review, LuaLS check.
13. **Docs** — AGENTS.md, README, the round 4 map (and archive round 4's
    task files: round 4 ends here).

Risks: the rebuild on real schemas (triggers, views, foreign keys that
point at the rebuilt table); the writer's turn under cancellation and
reentrancy; LuaLS generics for rows along a chain; the size of the
module (several internal parts, kept small and separate).
