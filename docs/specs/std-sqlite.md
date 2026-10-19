# Spec: `@std.sqlite`

Status: **done** (2026-10-13), after adversarial reviews of the spec
(decision 7) and the code (decision 8). Plan and tasks:
`tasks/archive/std-sqlite/`. Decided with the user: a synchronous driver (as Bun's
`bun:sqlite` and better-sqlite3), integers as numbers and as
`@std.int64` past 2^53, safe defaults, then `@std.sql` over it. Round 4
(map: tasks/archive/std-maps/std-4-network.md, id `std-sqlite`, decisions 3, 15, 16 and
18).

## Objective

SQLite in a few obvious lines, as the driver `@std.sql` builds on and as a
module of its own for plain SQL: open a file, run statements with bound
values, get rows as tables, transactions that cannot be left half done or
open, a backup. SQL never gets values pasted into it, the defaults are the
ones a server wants (foreign keys, WAL, a busy timeout), and one switch
makes SQL or a file from elsewhere safe to run.

## Tech stack

- **SQLite 3.54.0** (public domain), its amalgamation (`sqlite3.c`,
  `sqlite3.h`), pinned in `scripts/deps.lock` by the sha256 of
  `https://sqlite.org/2026/sqlite-amalgamation-3540000.zip`; its SHA3-256
  (`7b670a62…2d93`, the one sqlite.org publishes) is recorded next to it
  and was checked on the first download (the fetcher checks sha256 only:
  the first download is the one trusted). `shell.c` is not installed.
- Compile options, in `src/std/sqlite/build.conf`:
  - from https://sqlite.org/compile.html's recommended list:
    `SQLITE_DQS=0`, `SQLITE_DEFAULT_WAL_SYNCHRONOUS=1` (NORMAL with WAL:
    the last commits may be lost on power failure, never corrupt the
    file; `synchronous = "full"` restores full durability),
    `SQLITE_LIKE_DOESNT_MATCH_BLOBS`, `SQLITE_OMIT_DEPRECATED`,
    `SQLITE_OMIT_SHARED_CACHE`, `SQLITE_STRICT_SUBTYPE=1`;
  - not taken from that list: `THREADSAFE=0` (threads exist:
    `async.thread`), `DEFAULT_MEMSTATUS=0` (it would disable the heap
    limit of `untrusted`), `OMIT_PROGRESS_CALLBACK` (it is `timeout`),
    `OMIT_DECLTYPE` (`st:columns()` gives declared types),
    `MAX_EXPR_DEPTH=0`, `OMIT_AUTOINIT`;
  - ours: `SQLITE_THREADSAFE=2` (multi-thread: a connection is used by
    the one Lua state that opened it; `async.thread` states open their
    own), `SQLITE_OMIT_LOAD_EXTENSION` (no native code loaded from disk;
    the amalgamation supports it, and the tests check it is gone),
    `SQLITE_ENABLE_FTS5`, `SQLITE_ENABLE_MATH_FUNCTIONS` (JSON is built
    in).
- A mixed module: `src/std/sqlite/sqlite.lua` (the API, options,
  transactions, the statement cache) over a native core
  (`@std.sqlite.native`: open, prepare, bind, step, rows built in C,
  functions, limits). `@std.int64` for integers past 2^53.

## API

```lua
local sqlite = require("@std.sqlite")

local db = assert(sqlite.open("app.db"))          -- created if missing; WAL, foreign keys, busy timeout
local mem = assert(sqlite.open(":memory:"))
local ro = assert(sqlite.open("app.db", {readonly = true}))
local guest = assert(sqlite.open("upload.db", {untrusted = true}))   -- a file or SQL from elsewhere

assert(db:exec([[
    CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT NOT NULL, email TEXT UNIQUE, age INTEGER) STRICT;
    CREATE INDEX users_age ON users (age);
]]))                                              -- a script: several statements, no values

local r = assert(db:run("INSERT INTO users (name, email, age) VALUES (?, ?, ?)", "Ana", "ana@x.org", 30))
print(r.changes, r.last_id)                       --> 1  1
db:run("UPDATE users SET age = :age WHERE id = :id", {age = 31, id = 1})   -- named values

local ana, err = db:one("SELECT * FROM users WHERE id = ?", 1)   -- a row, or nil (none), or nil, err
local all = assert(db:all("SELECT id, name FROM users WHERE age > ?", 18))
local n = assert(db:value("SELECT count(*) AS n FROM users"))
for row in assert(db:rows("SELECT * FROM users")) do print(row.id, row.name) end

local st = assert(db:prepare("SELECT * FROM users WHERE email = ?"))   -- reused, values rebound
local row = st:one("ana@x.org")
print(st:columns()[1].name, st:columns()[1].type)  --> id  INTEGER
st:close()

local ok, err = db:transaction(function(tx)       -- inside, tx's calls raise on failure
    tx:run("UPDATE accounts SET balance = balance - 100 WHERE id = ?", 1)
    tx:run("UPDATE accounts SET balance = balance + 100 WHERE id = ?", 2)
end)                                              -- committed, or rolled back with nil, message, code

db:func("slug", function(s) return (s:lower():gsub("%W+", "-")) end, {deterministic = true, innocuous = true})
assert(db:backup("backups/app.db"))               -- a consistent copy while in use
db:close()

sqlite.blob(bytes)      -- a value bound as BLOB
sqlite.null             -- an explicit NULL in named values
sqlite.version()        --> "3.54.0"
```

### Values

| Lua → SQLite | SQLite → Lua |
|---|---|
| `nil`, `sqlite.null` → NULL | NULL → `nil` (the key is absent from the row) |
| `true`/`false` → 1/0 | INTEGER → a number when within ±(2^53−1), else an `@std.int64` |
| a number that is an integer within ±(2^53−1), and not −0 → INTEGER; any other number → REAL | REAL → a number |
| an `@std.int64` → INTEGER | TEXT → a string |
| a string that is valid UTF-8 without NUL → TEXT; any other string → BLOB | BLOB → a string |
| `sqlite.blob(s)` → BLOB, always | |

What holds exactly: every integer to ±2^63 (as a number or an int64),
every REAL, every TEXT, and every BLOB that is not valid UTF-8. A BLOB
that happens to be valid UTF-8 comes back as a string that would bind
as TEXT: write it back with `sqlite.blob` (a STRICT `BLOB` column refuses
TEXT; `@std.sql` knows the column's type and does it). A boolean comes
back as 1 or 0. A column may give a number in one row and an int64 in
another (a Lua 5.1 limit: an int64 is never `==` a number and cannot be
compared with `<`); the pre-release's Lua 5.4 makes both native integers.
`r.last_id` follows the INTEGER rule; `r.changes` is a number. An int64
cannot cross into or out of an `async.thread` (its values are copied as
plain Lua values): a thread returns such values with `tostring`.

A table, a function, a NaN or a userdata other than int64/blob/null as a
value raises. `sqlite.blob(s)` and `sqlite.null` are userdata, so they
are never mistaken for a table of named values.

### Binding

- Positional values are `...`, counted with `select("#", ...)` (a `nil`
  at the end counts). `?` and `?NNN` share one numbering: with gaps
  (`?1, ?3`) the count is the largest index, and the gap takes a value.
- Named values are one table whose keys match `:name`, `@name` or
  `$name` without the sigil. A parameter with no key raises (`nil` is a
  missing key: an intended NULL is `sqlite.null`), and so does a key no
  parameter has (a typo).
- A statement mixing `?` and named parameters raises at prepare.
- The wrong number of positional values raises.

### Rows

A row is a table keyed by column name. Two columns of the same name
(`SELECT * FROM a JOIN b`, `SELECT 1, 1`) are an error (`"invalid"`,
naming the column): the second would hide the first. Name expression
columns with `AS`: SQLite's name for an unnamed expression "may change
from one release to the next" (c3ref/column_name). `prepare(sql,
{array = true})` gives rows as arrays in column order (`n` set, NULLs as
`nil`), for SQL whose names repeat. `st:columns()` lists each column's
`name` and declared `type`.

### Options of `sqlite.open`

| Option | Default | Meaning |
|---|---|---|
| `readonly` | `false` | opens for reading only (implies `create = false`) |
| `create` | `true` | creates the file if missing (`"not_found"` otherwise) |
| `wal` | `true` | `journal_mode = WAL`, on files opened for writing; the mode is persistent in the file; a file system that cannot do WAL fails the open (`"io"`) |
| `foreign_keys` | `true` | enforces foreign keys |
| `busy_timeout` | `5` | seconds (fractions allowed) to wait for a lock before `"busy"`; set before anything else at open |
| `synchronous` | `"normal"` with WAL | `"full"` for durability across power loss |
| `cache` | `64` | prepared statements kept for `run`/`one`/`all`/`value`/`rows` |
| `timeout` | none | seconds a statement may run; past it, interrupted (`"timeout"`) |
| `untrusted` | `false` | SQL or the file comes from elsewhere (below) |

`path` is a file name, relative to the current directory, or exactly
`":memory:"`; URI file names are off. Defensive mode
(`SQLITE_DBCONFIG_DEFENSIVE`) is always on, and `trusted_schema` off
(through `SQLITE_DBCONFIG_TRUSTED_SCHEMA`): a schema cannot call
functions with side effects, and SQL cannot corrupt the file on purpose.
SQL can still change a setting with `PRAGMA` (foreign keys, the busy
timeout) unless `untrusted`.

### `untrusted = true`

What https://sqlite.org/security.html asks for SQL or a database file
from elsewhere, in one switch:
- limits (`sqlite3_limit`): SQL length 100 000, expression depth 10,
  compound SELECT 3, attached databases 0, trigger depth 10, LIKE
  patterns 50, variables 1000, a string or BLOB 16 MiB (the parser's
  depth is SQLite's compile-time 100 already); `timeout` 5 s unless given; a heap
  limit of 64 MiB for the connection's process (`sqlite3_hard_heap_limit64`,
  process-wide: the strictest one opened wins);
- an authorizer that refuses `ATTACH`, `DETACH` and every `PRAGMA`
  that sets a value, and `VACUUM` (and so `VACUUM INTO`) refused before
  it is prepared (the authorizer does not see it), all as
  `"permission"`; the program's own `backup` is let through;
- for the file: `PRAGMA cell_size_check = ON`, `mmap_size = 0`, and a
  `PRAGMA quick_check` at open (`"invalid"`, detail `"corrupt"`, if it
  fails).

Without it, a statement can still run as long as it likes unless
`timeout` is set, and ATTACH and VACUUM INTO can create files: a program
that runs SQL it did not write uses `untrusted`.

### Errors

`nil, message, code, detail` with the message SQLite gives
(`sqlite.run: UNIQUE constraint failed: users.email`):

| Code | When | `detail` |
|---|---|---|
| `constraint` (new) | a constraint failed | `"unique"`, `"primary_key"`, `"foreign_key"`, `"not_null"`, `"check"`, `"datatype"`, `"trigger"`, `"rowid"`, `"function"` |
| `busy` | a lock was not free (within `busy_timeout`; a deferred transaction that needs to write fails at once), or the table is locked by this connection's own open statement | |
| `read_only` | a write on a read-only connection or file | |
| `timeout` | `timeout` passed, or `interrupt()` | |
| `too_long` | a string, BLOB or SQL past a limit | |
| `memory` | out of memory, or past `untrusted`'s heap limit | |
| `not_found`, `permission`, `is_dir`, `no_space`, `io` | the disk's, from the system's errno when SQLite could not open the file | |
| `invalid` | an SQL error (syntax, a missing table or column), a damaged file, two columns of one name | `"sql"`, `"corrupt"`, `"columns"` |

`one` returns `nil` when there is no row and `nil, message, code` on a
failure; `value` the same (a NULL value is also `nil`: check `err`).
Wrong arguments (a non-string SQL, a bad value, the wrong values, an
unknown option, a closed connection, a call from a task that does not
hold the connection's transaction) raise. `db:rows` returns its error
before the loop (preparing); a failure in the middle of the loop raises,
as an iterator of plain items does (the conventions).

## Behavior

### Calls, tasks and threads

- Synchronous: a call runs to its end in the calling thread (decision
  1). With @std.async other tasks wait meanwhile, also while
  `busy_timeout` waits for a lock (a C wait cannot yield): servers keep
  write transactions short, and long queries go in `async.thread`, whose
  state opens its own connection.
- One connection is meant for one task at a time; @std.sql keeps a pool.
  While a transaction is open, a call from another coroutine on the same
  connection raises ("in a transaction of another task"): its writes
  would silently join or be rolled back with the other task's.

### Statements

- `run`, `one`, `all`, `value` and `rows` keep the statement of each SQL
  text in a cache (`cache` statements, least recently used finalized),
  prepared with `SQLITE_PREPARE_PERSISTENT`; a schema change re-prepares
  them (`prepare_v3`). `prepare` gives one the caller owns.
- A statement is reset and its values cleared after each use; `rows`
  resets it when the loop reaches the end. A loop left with `break`
  keeps its statement (and in WAL a read snapshot) until the iterator's
  `close()` or its collection: `local it = db:rows(sql); for row in it do
  … end; it:close()`. Prefer `all` when a loop may stop early. A cached
  statement held by an unfinished loop is not reused: another is prepared
  and finalized when that use ends.
- Statements keep their connection alive; after `close()`, a statement's
  methods raise. `close()` finalizes every statement and closes
  (`sqlite3_close_v2`, so a statement still referenced never keeps the
  file open); closing twice is fine; a collected connection closes
  itself. `close()` inside a transaction or a function raises.
- `exec(script)` runs statements one by one (rows are discarded); it is
  not atomic: on a failure it returns the message with the failing
  statement's index, and if the script opened a transaction it is rolled
  back. A statement that takes a value is `"invalid"`.

### Transactions

- `transaction(fn, opts)`: `BEGIN` (`opts.mode`: `"immediate"`, the
  default: a writer takes its lock first, so `busy` cannot strike in the
  middle; `"deferred"`; `"exclusive"`), then `fn(tx)`, then `COMMIT`.
- Inside, `tx` is the connection whose `run`, `one`, `all`, `value`,
  `rows` and `exec` **raise** on failure: an error cannot be ignored and
  committed. `transaction` catches those and returns `nil, message, code,
  detail` after the rollback.
- `fn` raising anything else: rollback, the error goes on. `fn`
  returning `nil, message, …` (a first value nil and a second present):
  rollback, those values are returned. Anything else (nothing included):
  `COMMIT`, then `fn`'s values (or `true`).
- A failed `COMMIT` (a deferred foreign key, `busy`) is rolled back and
  its error returned: the connection never stays inside a transaction.
- Inside, a failure caught by `fn` (pcall) still prevents the commit;
  `tx` reaches no raw connection, and statements it prepares, loops it
  opens and nested transactions raise their failures too. Calls after
  SQLite rolled the transaction back raise, never autocommit.
- Nested calls are savepoints: `SAVEPOINT sN`, then `RELEASE sN`, or
  `ROLLBACK TO sN; RELEASE sN`; a nested failure raises out of the inner
  call (its savepoint already rolled back), so `fn` either lets the whole
  transaction fail or catches it and goes on. Whether a transaction is open comes from
  SQLite (`sqlite3_get_autocommit`), not from a counter; when SQLite
  already rolled the whole transaction back (a full disk, an
  interruption), no rollback is attempted and the original error is the
  one returned. `fn` that commits or rolls back by hand (`exec("COMMIT")`)
  raises.

### Functions

- `func(name, fn, opts)`: a scalar SQL function in Lua; `opts.args`
  (count, `-1` any), `opts.deterministic`, `opts.innocuous` (usable in
  views, triggers, CHECK, indexes and generated columns, where
  `trusted_schema` off allows only innocuous functions); without
  `innocuous` a function is `SQLITE_DIRECTONLY` (only in the program's
  own SQL), as security.html recommends for functions with side effects.
- `fn` runs under `lua_pcall` in the Lua state of the call that is
  stepping the statement; an error it raises, a yield (an async wait) or
  a `close()` inside it is the statement's error (`"invalid"`, detail
  `"sql"`). Functions are kept in the connection's environment table,
  never the registry, so a function that refers to its own connection
  does not keep it alive.

### Backup

- `backup(path)`: `VACUUM INTO` a temporary next to `path`, its data
  synced, then renamed over it: a failed backup leaves nothing, and the
  copy is a consistent snapshot even while others write. It refuses
  (`"exists"`) when `path-wal`, `path-shm` or `path-journal` exist (they
  would be replayed over the copy), and inside a transaction (raises).

## What `@std.sql` gets from this driver

Decision 15's contract, as SQLite fills it (the contract itself is
`@std.sql`'s spec): `?` placeholders; `run`'s `changes` and `last_id`
(INSERT … RETURNING too); `st:columns()`; errors normalized to `code`
and `detail`; savepoints through nested `transaction`; introspection by
`PRAGMA table_list` / `table_xinfo` / `foreign_key_list` / `index_list`;
a migration lock by `BEGIN IMMEDIATE` on the migrations table (SQLite has
no advisory locks); `foreign_keys = false` at open for the 12-step table
rebuild (the pragma does nothing inside a transaction), with
`PRAGMA foreign_key_check` before re-enabling. The pool is `@std.sql`'s.

## Commands

```
xmake                                # fetches SQLite (scripts/deps.lock), builds luna
sh tests/run.sh std:sqlite           # the tests, also as a binary
sh tests/run.sh cross:sqlite         # as arm64 and rv64 binaries under qemu
```

## Project structure

```
src/std/sqlite/sqlite.lua      @std.sqlite: the API, options, transactions, the statement cache
src/std/sqlite/native.c        @std.sqlite.native: connections, statements, values, rows, functions, limits, authorizer
src/std/sqlite/build.conf      SQLite's compile options
src/std/sqlite/deps/sqlite/    fetched: sqlite3.c, sqlite3.h
tests/std/sqlite_test.lua      the tests
```

## Code style

As the other mixed modules (compress, tls): LuaLS annotations and an
example on every public function; messages `sqlite.<function>:
<reason>`; options checked against known keys; C with the project
header, statics only, `luna_std_fail` for errors.

## Testing strategy

`tests/std/sqlite_test.lua`, on temporary files and `:memory:`:
- values: every row of the table, ±(2^53−1) and ±2^53, int64 to ±2^63,
  −0.0, 2^60 as a number, 3.0, NaN and tables raising, BLOBs with NULs,
  invalid UTF-8 stored as BLOB, a BLOB read and written back with
  `sqlite.blob` into a STRICT table, empty strings vs NULL;
- binding: positional with trailing nils, `?NNN` gaps, named with a
  missing key, an unknown key, `sqlite.null`, mixed styles;
- `exec` (a failing third statement, a script's BEGIN rolled back),
  `run`, `one`, `all`, `value`, `rows` (early `break` and `close()`,
  errors mid-loop), `prepare`, `columns`, arrays, duplicate and unnamed
  columns, the cache (more statements than it holds, a cached statement
  held by a loop);
- defaults: foreign keys, WAL on a file and not on a read-only open,
  `busy` after the timeout with a second connection holding the lock,
  defensive mode, `trusted_schema` off, no `load_extension`;
- `untrusted`: a runaway recursive CTE stopped by `timeout`, ATTACH and
  VACUUM INTO refused, a writing PRAGMA refused, `zeroblob(1e9)`
  refused, a damaged file refused at open;
- transactions: commit; rollback on a raise, on `nil, err`, on a failed
  `tx:run` the function ignored; a COMMIT failing on a deferred foreign
  key leaves no transaction open; nesting; a savepoint whose outer
  transaction SQLite already rolled back; modes; a call from another task
  during a transaction raises; manual COMMIT inside raises;
- functions: a raise inside, a yield inside, `innocuous` in an index,
  a DIRECTONLY function refused in a view, a self-referencing function
  whose connection is collected;
- every error code and detail; `close` during a loop, a transaction and
  a function; statements after close;
- `backup` (the copy opens with the data; stale `-wal` refused; nothing
  left on failure);
- threads: `async.thread` with its own connection to the same file.
Runs as a binary on the three targets.

## Boundaries

- Always: values bound, never pasted; foreign keys, WAL, busy timeout,
  defensive mode, `trusted_schema` off by default; `untrusted` for SQL
  or files from elsewhere; SQLite pinned and fetched, never committed.
- Ask first: loading extensions, encryption (SQLCipher or SEE), more
  compile-time features (R*Tree, sessions), an asynchronous mode, a
  connection pool in this module.
- Never: SQL built by concatenating values in the module; silent loss of
  integer precision; a transaction left open by the module.

## Success criteria

1. Integers to ±2^63, REALs, TEXT and non-UTF-8 BLOBs round-trip
   exactly (the rest as "Values" says).
2. A transaction is committed whole or not at all, and the connection is
   never left inside one; a failed call inside cannot be committed by
   mistake.
3. The defaults hold at open; with `untrusted`, SQL cannot run without
   bounds, create files, or change settings.
4. Statements are reused through the cache; loops that end reset their
   statement, and `close` releases everything.

## Decisions

1. Synchronous, as `bun:sqlite` and better-sqlite3 (the user's choice):
   fastest for the short queries that are most of them; `async.thread`
   for long ones.
2. INTEGER is a number within ±(2^53−1) and an `@std.int64` past it (the
   user's choice); with Lua 5.4 (the pre-release) they become native
   integers.
3. Safe defaults, each with an option (the user's choice); a new error
   code `"constraint"`, and a `detail` 4th value (the constraint's kind,
   or what kind of `"invalid"`).
4. SQLite 3.54.0, the amalgamation, without the shell or extension
   loading.
5. Strings bind as TEXT when they are valid UTF-8 without NUL, as BLOB
   otherwise: binary data is never TEXT that SQLite's string functions
   misread, and it comes back the same.
6. One switch, `untrusted`, applies security.html's measures; without it
   the program trusts its SQL and its file.
7. An adversarial review of the first draft found that its own
   transaction example committed half a transfer (calls inside returned
   errors the function ignored), that a failed COMMIT left the
   transaction open, that two tasks shared one transaction, that Lua
   errors in SQL functions would cross SQLite's C frames, and gaps in
   untrusted SQL, values, binding, rows, closing, WAL, backup, errors
   and compile options. This version answers each: `tx` raises, failed
   commits roll back, the owning task is checked, functions run under
   `lua_pcall`, `untrusted`, the binding and value rules above.

8. An adversarial review of the code found: the owning-task check broke
   transactions inside any task (luna's pcall runs a function in a worker
   coroutine; the owner is now @std.async's task, through an internal
   `async._current`); an SQL function could finalize the statement calling
   it (a use-after-free: a running statement now refuses reset, rebind
   and close); cached statements kept stale column names after a schema
   change (names are reread after each run's first row); loops left with
   `break` were never released (a proxy's `__gc` releases them); values
   past the length limit became NULL silently (bind errors are returned);
   ways to commit after a failure (the raw connection behind `tx`,
   prepared statements, nested transactions, a failure caught with pcall:
   each now raises or blocks the commit), calls after SQLite lost the
   transaction autocommitted; and smaller gaps (a timeout per row,
   functions keyed by name only, busy timeouts that wrapped, a heap limit
   never lifted, boolean options unchecked, pragmas that act without a
   value). Each has a test ("review") that failed before its fix. On the
   main thread, a wait inside an SQL function pumps the event loop (luna's
   main-thread waits do): other tasks may run meanwhile, safely, since a
   running statement refuses to be reset or closed.

## Open questions

- None.
