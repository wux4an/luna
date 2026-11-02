# Spec: `@std` round 4 — async, network and data (capability map)

Status: **done** (2026-10-19): every module of the map, each with its
spec in `internals/specs/` and its plan in `tasks/archive/`; the HTTP and SQL
design sessions (2026-10-07) and their decisions are below. Index: [`std-maps.md`](../../std-maps.md).

## Objective

Servers, clients and databases in a few obvious lines: an event loop with
code that reads as blocking, TCP/UDP/TLS, the **best HTTP API there is**
(client and server), WebSockets, SQLite with a query layer that needs no
SQL knowledge, compression and archives.

## Capability map

| id | Responsibility | Depends on | Kind | State |
|---|---|---|---|---|
| `std-async` | Tasks over an implicit epoll loop (no `async.run`: the main code pumps it while it waits), groups, scopes, timeouts, channels, `select`, sync primitives, threads; `time.sleep`, `process`, `fs.watch`, `tty` and signals wait through it | std-process, std-fs, std-time, std-signal | M | ✅ internals/specs/std-async.md |
| `std-signal` (async) | Signals delivered through the event loop (`async.signal`), the SIGQUIT dump | std-async | N | ✅ in std-async |
| `std-net` | TCP, Unix streams and datagrams, UDP and multicast, DNS (the system's resolver on core threads), IP/CIDR, interfaces | std-async | N | ✅ internals/specs/std-net.md |
| `std-tls` | TLS 1.2/1.3 over a `net` connection: client and server, SNI, ALPN, mTLS, CA store, pinning | std-net, std-crypto | L over crypto's core | ✅ internals/specs/std-tls.md |
| `std-url` | Parse/build URLs, query strings, percent-encoding, relative resolution (WHATWG) | std-utf8 | L | ✅ internals/specs/std-url.md |
| `std-compress` | gzip/deflate (zlib), brotli, zstd; streaming | std-bytes | N | ✅ internals/specs/std-compress.md |
| `std-http` | Client (`@std.http.client`) and server (`@std.http.server`), a module per side: HTTP/1.1 and 2, WebSocket, SSE, middleware, ACME (decisions below) | std-tls, std-url, std-compress, std-json, std-mime, std-schema, std-template | M | ✅ internals/specs/std-http.md |
| `std-archive` | tar and zip read/write, safe extraction | std-compress, std-fs | L | ✅ internals/specs/std-archive.md |
| `std-sqlite` | The SQLite driver: open, prepared statements, rows as tables, transactions, int64 rowids, JSON and FTS5, backup, an untrusted mode | std-int64 | M (SQLite) | ✅ internals/specs/std-sqlite.md |
| `std-sql` | The ORM over a driver contract: schema, chained queries, relations, transactions, migrations, CLI command (decisions below) | std-sqlite, std-schema, std-embed, std-cli, std-log | L | ✅ internals/specs/std-sql.md |

Build order: async ✅ → net ✅ → url ✅ → tls ✅ → compress ✅ → http ✅ → archive ✅;
sqlite ✅ → sql ✅ is independent of the network branch and can go at any
point. WebSocket is part of `std-http` (no module of its own).

## Decisions

### From the decision form

1. TLS with **Mbed TLS 4.1 LTS**, on the TF-PSA-Crypto fetched and
   configured in round 1 (T11 moved round 1 from Mbed TLS 3.6 to the 4.x
   LTS). Root certificates: the system's store, with Mozilla's bundle
   compiled in as the fallback (fetched through `scripts/deps.lock`).
2. `@std.async` is public; everything that waits integrates with it.
3. SQLite (public domain) fetched, never committed.
4. Not in this round: `smtp`, `redis`/`postgres` (PostgreSQL and MySQL
   come as community drivers of `std-sql`, decision 18).

### Taken while building (async, net)

5. The loop is implicit and every module waits through `async` only when
   the program loaded it (never requiring it): a program without tasks
   links nothing more (internals/specs/std-async.md, decision 21).
6. Threads are in (`async.thread`, `async.threads`): the old assumption
   "one OS thread, `thread` not selected" no longer holds
   (internals/specs/std-async.md, decisions 22–27).
7. `net`'s API is one table per protocol (`net.tcp`, `net.unix`,
   `net.udp`), host and port apart; DNS is the system's resolver on core
   threads, not a resolver of our own (internals/specs/std-net.md).
8. TLS is **not** in `net`: it is `@std.tls` (decision 9).

### From the HTTP session

9. **`@std.tls` lives in `@std.crypto`'s core**: Mbed TLS 4 shares the
   TF-PSA-Crypto already there (two copies would clash in a binary that
   links both modules); `@std.tls` is Lua over that core, like
   `@std.password`. `luna build` drops what a program does not use, so a
   program that only hashes does not pay for TLS. TF-PSA-Crypto is built
   with `MBEDTLS_THREADING_C` already (internals/specs/std-async.md,
   decision 27).
10. **Namespaces**: `http.status.*`, `http.error.*`; no
    `get`/`post` shortcuts: every request is `fetch(url, {method = …})`.
    The single namespace (`http.app`, `http.fetch`…) became a module per
    side, as `@std.compress` has one per format (internals/specs/std-http.md,
    decision 16).
11. **The whole first version at once**: every protocol, server and
    client feature the session listed, with its configuration, HTTP/2
    included (this replaces "HTTP/1.1 now, HTTP/2 when needed"). HTTP/3
    is out (internals/specs/std-http.md, decision 3: QUIC's TLS hooks do not
    exist in Mbed TLS).
12. **Libraries**: llhttp (HTTP/1.x, Node's parser), nghttp2 (HTTP/2),
    zlib, brotli and zstd (this replaces
    "miniz and zstd, brotli not selected"); WebSocket of our own.
13. **One handler type**, `function(c)`, with a fresh context per request
    (never reused, unlike Fiber's); errors are values handled by one
    `on_error` (Echo); middleware is `function(c, next)`.
14. **Go's rigidity**: timeouts and limits are on by default, the client
    IP comes from explicit trust rules (never `X-Forwarded-For` as is),
    `insecure` TLS only when asked, graceful shutdown on INT/TERM,
    prefork workers with `SO_REUSEPORT`.

### From the SQL session

15. **Layers as Go's**: `@std.sql` (the ORM) speaks to any driver through
    a small contract; `@std.sqlite` is the driver included, usable alone
    for plain SQL.
16. **Protections on by default** (`NOT NULL` unless `null = true`, no
    `update`/`delete` without `where`, foreign keys, `STRICT` tables,
    WAL and `busy_timeout`, errors that explain), one switch
    (`plain = true`) for SQL as it is, or each one alone (`protect`).
17. **Queries are chained values** (`users:where{…}:order"-created_at"
    :limit(20)`) that touch the database only when given to `db`
    (`db:all`, `db:first`, `db:find`…); the operator goes in the key
    (`["age >="] = 18`); relations load without N+1 (`with`, `join`);
    LuaLS types the row along the chain (checked with lua-language-server
    3.15). An unknown column is an error when the query is built, with a
    suggestion.
18. **SQLite only in `@std`**: PostgreSQL, MySQL and others are community
    drivers implementing the same contract (`sql.driver`, `sql.use`).
19. **Dates** in ISO 8601, stored as UTC text.
20. **Migrations inside the program**, not in the `luna` binary: files in
    the project, embedded with `@std.embed`, applied by `db:migrate`
    (a `schema_migrations` table with each file's checksum, a lock against
    two processes, `down` to go back) and a ready command for the
    program's CLI (`sql.command`: status, up, down, new, diff). `db:sync()`
    for prototypes.
21. **Left out on purpose**: codegen, two APIs for one thing, Active
    Record, lazy loading, SQL with concatenated values, migrations tied to
    an external tool.

## Notes for the module specs

- Iterators that wait (`ws:messages()`, `res:lines()`, `conn:rows()` over
  a remote driver) cannot be a `for` inside a task in Lua 5.1
  (internals/specs/std-async.md, decision 10): every one has a read function
  next to it.
- `std-http`'s `c:ip()` builds on `net.cidr` for the trusted proxies, and
  its sockets on `net.tcp`/`net.unix` (`app:listen("unix:/run/x.sock")`).
