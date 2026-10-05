# Spec: `@std` round 4 — async, network and data (capability map)

Status: **draft** (map under review; module specs not written yet). Index:
[`std-maps.md`](std-maps.md).

## Objective

Servers, clients and databases in a few obvious lines: an event loop with
code that reads as blocking, TCP/UDP/TLS, the **best HTTP API there is**
(client and server), WebSockets, SQLite with a query layer that needs no
SQL knowledge, compression and archives.

## Capability map

| id | Responsibility | Depends on | Kind |
|---|---|---|---|
| `std-async` | Event loop (epoll; kqueue later): `async.run`, `spawn`, `sleep`, `timeout`, `channel`, `select`, `all`/`race`; `process`, `fs.watch` and `time.sleep` yield inside it | std-process, std-fs, std-time | M |
| `std-signal` (async) | The basic `signal` of round 3, delivered through the event loop too (`async` tasks wait for signals) | std-async | N |
| `std-url` | Parse/build URLs, query strings, percent-encoding, relative resolution (WHATWG) | std-encoding | L |
| `std-net` | TCP, UDP, Unix sockets, TLS (Mbed TLS 4.1 LTS), DNS, IP/CIDR parsing | std-async, std-crypto | N |
| `std-compress` | gzip/deflate/zlib (miniz), zstd; streaming | std-bytes | N |
| `std-archive` | tar and zip read/write | std-compress, std-fs | L |
| `std-http` | Client (`fetch`: HTTPS, redirects, timeouts, streaming, gzip, proxies, cookies) and server (`serve`: router, middleware, static files, cookies, forms, multipart, SSE, graceful shutdown) | std-net, std-url, std-compress, std-json, std-mime | M |
| `std-websocket` | Client and server (with `http.serve`), ping/pong, close codes | std-http | M |
| `std-sqlite` | Open, prepared statements, rows as tables, transactions, int64 rowids, JSON and FTS5 | std-int64 | N (SQLite) |
| `std-sql` | The query layer over `sqlite` and migrations | std-sqlite, std-schema | L |

Build order: async → signal, url → net → compress → archive → http →
websocket; sqlite → sql (independent of the network branch).

## Decisions (from the decision form)

1. TLS with **Mbed TLS 4.1 LTS**, on the TF-PSA-Crypto fetched and
   configured in round 1 (T11 moved round 1 from Mbed TLS 3.6 to the 4.x
   LTS). Root certificates:
   the system's store, with Mozilla's bundle compiled in as the fallback
   (fetched through `scripts/deps.lock`).
2. `@std.async` is public; everything that waits integrates with it.
3. HTTP/1.1 now; HTTP/2 (nghttp2) when needed.
4. Compression: **miniz** (MIT) and **zstd** (BSD); brotli not selected.
5. SQLite (public domain) fetched, never committed.
6. Not in this round: `smtp`, `redis`/`postgres`, `thread`.

## Before the module specs: two design sessions (your notes)

1. **The HTTP API** — "better than Hono, Elysia and every Go HTTP
   library; so natural and coherent that no AI is needed". A dedicated
   session to design the API by example (routing, handlers, middleware,
   validation with `schema`, responses, streaming, errors, testing a
   server without a socket) before `std-http.md` is written.
2. **The SQL layer** — easy enough that the API shape and the LSP alone
   explain what to do, without knowing how a SQL database works. Same:
   design by example first (tables as Lua definitions, queries as method
   chains or plain tables, migrations derived from the definitions).

## Assumptions (to settle in the module specs)

1. Inside `async.run`, blocking calls of `fs`, `process` and `time`
   become non-blocking transparently; outside, they behave as today.
2. One OS thread; parallelism for CPU work is out of scope (`thread`
   not selected).
