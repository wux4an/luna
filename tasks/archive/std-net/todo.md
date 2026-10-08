# Todo: @std.net

Every task: a failing test first, `sh tests/run.sh std:net` green (also as
a binary), one commit.

- [x] **T1: addresses** (`native.c`, `net.lua`, `std.c`/`std.h`, test)
  - Acceptance: `net.ip` parses IPv4, IPv6 and IPv4-mapped forms, prints
    them canonically (RFC 5952), compares with `==`/`<`, classifies
    (loopback, private, link-local, multicast, unspecified, global);
    `net.cidr` parses, normalizes and answers `contains`; bad text is
    `nil, message, "invalid"`.
  - Verify: `std:net`.
- [x] **T2: DNS and waiting** (`native.c`, `net.lua`, test)
  - Acceptance: `net.resolve("localhost")` gives `127.0.0.1` (and `::1`
    when the system has it) in a task and without async, other tasks
    running meanwhile; literals never reach the resolver; `family` and
    `timeout`; `reverse`, `hostname`; at most 16 lookups at once; a
    handle collected before its lookup ends leaks nothing.
  - Verify: `std:net,async`.
- [x] **T3: TCP** (`native.c`, `net.lua`, test)
  - Acceptance: everything in the spec's "Connections" and "Servers"
    tables for TCP; happy eyeballs; `refused`, `timeout` (connection
    still usable), `closed`, `too_long`; no SIGPIPE; 100 clients in tasks
    in well under a second; the same calls without async.
  - Verify: `std:net,async`, `build`.
- [x] Checkpoint 1: every suite, `xmake bootstrap`, adversarial review of
  the core so far, review with the user
  - 2026-10-07: every suite and the bootstrap green; the review found 18
    issues, fixed in 821597f (two left as decisions, spec 4–11). The user
    had approved the whole plan, to run to the end.
- [x] **T4: Unix** (`native.c`, `net.lua`, test)
  - Acceptance: streams by path and in the abstract namespace, `mode`,
    `replace` (only a socket file is removed), datagrams with paths.
  - Verify: `std:net`.
- [x] **T5: UDP** (`native.c`, `net.lua`, test)
  - Acceptance: bind (`"*"`, port 0), connect, send/receive, `send_to`/
    `receive_from` with the peer, truncation reported, multicast join/
    leave on loopback (skipped with a reason where unsupported).
  - Verify: `std:net`.
- [x] **T6: interfaces** (`native.c`, `net.lua`, test)
  - Acceptance: `net.interfaces()` lists `lo` with `127.0.0.1/8`.
  - Verify: `std:net`.
- [x] **T7: docs** (AGENTS.md, README, spec)
- [x] Final checkpoint: every suite, bootstrap, cross; archive the plan
  - 2026-10-08: a second adversarial review (Unix, UDP, interfaces) found
    14 issues, fixed in 2a250f5 (spec decisions 12–14). Then every suite
    (cross included) and the bootstrap green, gen 2 == gen 3.
