# Plan: @std.net

Spec: [internals/specs/std-net.md](../../../internals/specs/std-net.md). Round 4 map:
[tasks/std-4-network.md](../std-maps/std-4-network.md).

A mixed module: `src/std/net/native.c` (sockets, poll, DNS threads,
addresses) under `src/std/net/net.lua` (the API). Like @std.process, it
waits through @std.async only when the program loaded it.

1. **Addresses** — `net.ip`, `net.cidr` (inet_pton/inet_ntop in the
   core, the values in Lua): the base every other task prints and parses.
2. **DNS** — the core's lookup threads and eventfd; `net.resolve`,
   `net.reverse`, `net.hostname`; the wait helper (async or poll) that
   every later task uses.
3. **TCP** — connect (happy eyeballs), listen, accept, the buffered
   reads (`read`, `read_exact`, `read_line`, `read_all`, `lines`),
   `write`, `shutdown`, options, addresses, timeouts.
4. **Unix** — streams (paths, abstract, stale files, mode) and datagrams.
5. **UDP** — bind, connect, send/receive, multicast, truncation.
6. **Interfaces** — `net.interfaces()`.
7. **Docs** — AGENTS.md, README, the spec's decisions.

Checkpoints after 3 and at the end: every suite, `xmake bootstrap`, an
adversarial review of the C core (sockets and threads take what a peer
sends).

Risks: IPv6 or multicast missing in a container (tests skip with a
reason); musl's resolver reaching for a nameserver in tests (only
`localhost` and literals are resolved); a DNS thread outliving its handle
(reference count, freed by the last).
