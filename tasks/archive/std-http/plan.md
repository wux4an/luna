# Plan: @std.http

Spec: [internals/specs/std-http.md](../../../internals/specs/std-http.md).

Dependency order: the capability map of the spec, bottom up. The
foundations (libraries linked in every mode, internal submodules, the
extensions to finished modules) come first; then the values every layer
shares (status, errors, headers, cookies, bodies); then HTTP/1 on the
wire, which fixes the connection pipeline; the client before the server,
so the server's tests talk through a real client; the router and context
before the middlewares; WebSocket/SSE and HTTP/2 over the finished
pipeline; ACME last, since it needs the client, the server and the tls
extensions. A checkpoint with a security review closes each layer that
faces the network.

1. **Foundations** — llhttp, nghttp2 and the Public Suffix List in
   scripts/deps.lock and `build.conf`; the core `@std.http.native` with
   empty parts `h1`, `h2`, `ws`, `psl`, linked in luna, the bootstrap and
   `luna build`; the public modules `@std.http`, `.server`, `.client`,
   `.middleware`, `.acme` as empty files; internal submodules `@std.http.internal.*` (embedded,
   required only from @std code, no `std.` alias) in the runtime and the
   resolver.
2. **Core values** — `http.status` (IANA's registry, generated once into
   a Lua table and committed with its source named), `http.error`,
   headers values, cookies (parse, format, prefixes), HTTP dates, media
   types and `Accept*` negotiation, urlencoded forms, multipart (parsing
   in a stream with limits, spooling to disk; building).
3. **HTTP/1 on the wire** — the `h1` part over llhttp (strict), the
   message reader/writer over a transport (net, tls or memory): limits,
   chunked, trailers, `100-continue`, keep-alive, pipelining; the
   smuggling corpus.
4. **Client** — `http.fetch`, `http.client`: requests and bodies, the
   pool, timeouts, redirects, retries, decompression, streaming, the jar
   (with the PSL), proxies (HTTP CONNECT, SOCKS5, env), Unix sockets,
   logs without secrets.
5. Checkpoint: every suite, bootstrap, security review of h1 and the
   client.
6. **Router** — radix tree, every path form, constraints, precedence,
   405/OPTIONS/HEAD, names and `url_for`, groups, mounts, domains.
7. **Server and context** — `http.app`, `listen` (addresses, TLS,
   limits, timeouts, max connections, graceful shutdown), the context
   (request, parameters, negotiation, binding, uploads, responses,
   redirects and flash, views), `on_error`, hooks, `http.serve`,
   `app:test`, the banner.
8. **Workers** — `net.*.from_fd`, `process.spawn`'s passed descriptors,
   the supervisor (restart, INT/TERM, HUP reload), systemd socket
   activation.
9. Checkpoint: every suite, bootstrap, security review of the server
   (slowloris, limits, trust of the client's address, response
   splitting, shutdown).
10. **Middlewares** — in four batches: basics; security and
    authentication; traffic and content; routes and operation (the
    proxy last).
11. **SSE and WebSocket** — `c:sse`, `res:event()`; the `ws` part,
    server and client, `permessage-deflate`, limits, origins.
12. **HTTP/2** — the `h2` part over nghttp2, server (ALPN, prior
    knowledge) and client, flood defenses; the same app tests over h1, h2
    and `app:test`.
13. Checkpoint: every suite, bootstrap, security review of WebSocket,
    HTTP/2 and the middlewares that guard (cors, csrf, auth, limiter,
    static, proxy).
14. **ACME** — tls extensions (certificates swapped while serving, a
    certificate chosen after ALPN, CSRs and self-signed certificates in
    the crypto core), the ACME client, HTTP-01 and TLS-ALPN-01, cache and
    renewal (ARI); a test CA in Lua.
15. **Docs** — AGENTS.md, README, the round 4 map, the spec's decisions.
16. Final checkpoint: every suite, bootstrap, cross, interop by hand
    (curl h1/h2/h2c, h2spec, Autobahn, Pebble), sizes and the benchmark;
    archive the plan.

## How the work is done (the user's choice: fast, effective, light on usage)

One agent does the work: every task needs the spec and the code before
it, and a subagent starts with neither, so it costs more than it saves
here. Subagents only where they pay: the adversarial security reviews at
the checkpoints (read-only, a fresh eye is the point of them), and
mechanical batches when a task has one (generating a table from a
published source).

## Risks

- llhttp's strict mode and nghttp2's callbacks in a step design (no
  blocking inside C): the shape of `h1` is fixed in task 3 and `h2`
  follows it.
- Speed in Lua 5.1: the success criterion (10,000 requests per second,
  one worker, or as close as the hot path allows) is measured early (after task 7) so the hot path is fixed
  before the middlewares build on it.
- Binary size: a module per side (spec decision 16) and encodings that
  follow what the program loaded (decision 17); measured at every
  checkpoint (decision 15), with a fixture per side in tests/build.
- Mbed TLS: choosing a certificate after ALPN for TLS-ALPN-01 may not be
  possible; then HTTP-01 alone, recorded as a decision.
- Flaky network tests under qemu: deadlines on every wait, never sleeps
  (the tls and net lessons).
