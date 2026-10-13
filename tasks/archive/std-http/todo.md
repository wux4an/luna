# Todo: @std.http

Every task: a failing test first where there is behavior, the suites it
touches green (also as binaries), one commit.

- [x] **T1: foundations** (scripts/deps.lock, src/std/http/{build.conf,native.c,h1.c,h2.c,ws.c,psl.c}, runtime, resolve)
  - Acceptance: llhttp, nghttp2 and the PSL fetched and compiled in luna,
    the bootstrap (gen 2 == gen 3) and `luna build`; `@std.http.internal.*`
    loads from @std code, is refused elsewhere by `luna build` and has no
    `std.` alias.
- [x] **T2: status and errors** (internal/status.lua, internal/errors.lua)
  - Acceptance: every IANA code by name, `text`, the `is_*`; an error per
    4xx/5xx, `new`, `is`, headers (Retry-After, Allow), `tostring`.
- [x] **T3: headers, cookies, dates, negotiation**
  - Acceptance: case-insensitive headers with repeated values and
    Set-Cookie, CR/LF/NUL refused; cookies with every attribute and
    prefix; HTTP dates both ways; `Accept*` with q-values.
- [x] **T4: forms and multipart**
  - Acceptance: urlencoded both ways; multipart parsed in pieces with
    every limit, files spooled past 1 MB; multipart built for the client.
- [x] **T5: HTTP/1 wire** (h1.c, internal/h1.lua, tests/std/http_data/ corpus)
  - Acceptance: requests and responses read and written over net, tls
    and memory transports; chunked, trailers, 100-continue, keep-alive,
    pipelining; every corpus case refused with its status; every limit.
- [x] **T6: client requests** (fetch, client, bodies, responses, timeouts)
- [x] **T7: pool, redirects, retries, decompression, streaming**
- [x] **T8: cookies jar, proxies, Unix sockets, logs**
- [x] Checkpoint (security review of h1 and the client: decision 26)
- [x] **T9: router** (internal/router.lua)
  - Acceptance: every path form and constraint, precedence, 404/405,
    HEAD and OPTIONS, `url_for` round trips, groups, mounts, domains.
- [x] **T10: listen and the connection pipeline** (addresses, TLS, timeouts, limits, max connections, shutdown)
- [x] **T11: the context: request, parameters, negotiation, binding, uploads**
- [x] **T12: responses, files, streams, redirects and flash, views**
- [x] **T13: on_error, hooks, http.serve, app:test, banner**; benchmark measured (≈6,900 req/s, server at 78% of a core; tests/std/http_data/bench/)
- [x] **T14: workers** (net from_fd, process.spawn descriptors, supervisor, reload, socket activation)
- [x] Checkpoint (security review of the server: decision 34)
- [x] **T15: middlewares, basics** (logger, recover, request_id, response_time, timeout, body_limit, skip)
- [x] **T16: middlewares, security and authentication** (helmet, cors, csrf, host_authorization, encrypt_cookie, basic_auth, key_auth, jwt, session)
- [x] **T17: middlewares, traffic and content** (limiter, idempotency, cache, etag, compress, decompress, static, favicon)
- [x] **T18: middlewares, routes and operation** (rewrite, redirect, trailing_slash, method_override, healthcheck, metrics, paginate, body_dump, proxy)
- [x] **T19: server-sent events** (c:sse, res:event)
- [x] **T20: WebSocket** (ws.c, server and client, permessage-deflate)
- [x] **T21: HTTP/2** (h2.c, server and client, the same app tests over h1, h2 and app:test)
- [x] Checkpoint (security reviews of WebSocket, HTTP/2 and the middlewares, fixed; suites and bootstrap at the final checkpoint)
- [x] **T22: tls extensions for ACME** (certificate swap, after-ALPN choice, CSR and self-signed in the crypto core)
- [x] **T23: ACME** (client, challenges, cache, renewal, a test CA)
- [x] **T24: docs**
- [x] Final checkpoint (suites, bootstrap, cross, interop by hand, sizes, benchmark; archive)
