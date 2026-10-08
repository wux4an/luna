# Todo: @std.net

Every task: a failing test first, `sh tests/run.sh std:net` green (also as
a binary), one commit.

- [ ] **T1: addresses** (`native.c`, `net.lua`, `std.c`/`std.h`, test)
  - Acceptance: `net.ip` parses IPv4, IPv6 and IPv4-mapped forms, prints
    them canonically (RFC 5952), compares with `==`/`<`, classifies
    (loopback, private, link-local, multicast, unspecified, global);
    `net.cidr` parses, normalizes and answers `contains`; bad text is
    `nil, message, "invalid"`.
  - Verify: `std:net`.
- [ ] **T2: DNS and waiting** (`native.c`, `net.lua`, test)
  - Acceptance: `net.resolve("localhost")` gives `127.0.0.1` (and `::1`
    when the system has it) in a task and without async, other tasks
    running meanwhile; literals never reach the resolver; `family` and
    `timeout`; `reverse`, `hostname`; at most 16 lookups at once; a
    handle collected before its lookup ends leaks nothing.
  - Verify: `std:net,async`.
- [ ] **T3: TCP** (`native.c`, `net.lua`, test)
  - Acceptance: everything in the spec's "Connections" and "Servers"
    tables for TCP; happy eyeballs; `refused`, `timeout` (connection
    still usable), `closed`, `too_long`; no SIGPIPE; 100 clients in tasks
    in well under a second; the same calls without async.
  - Verify: `std:net,async`, `build`.
- [ ] Checkpoint 1: every suite, `xmake bootstrap`, adversarial review of
  the core so far, review with the user
- [ ] **T4: Unix** (`native.c`, `net.lua`, test)
  - Acceptance: streams by path and in the abstract namespace, `mode`,
    `replace` (only a socket file is removed), datagrams with paths.
  - Verify: `std:net`.
- [ ] **T5: UDP** (`native.c`, `net.lua`, test)
  - Acceptance: bind (`"*"`, port 0), connect, send/receive, `send_to`/
    `receive_from` with the peer, truncation reported, multicast join/
    leave on loopback (skipped with a reason where unsupported).
  - Verify: `std:net`.
- [ ] **T6: interfaces** (`native.c`, `net.lua`, test)
  - Acceptance: `net.interfaces()` lists `lo` with `127.0.0.1/8`.
  - Verify: `std:net`.
- [ ] **T7: docs** (AGENTS.md, README, spec)
- [ ] Final checkpoint: every suite, bootstrap, cross; archive the plan
