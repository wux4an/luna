# Todo: @std.tls

Every task: a failing test first where there is behavior, the suites it
touches green (also as binaries), one commit.

- [x] **T1: sources** (scripts/deps.lock, crypto build.conf, mbedtls_config.h, a generator for the bundle)
  - Acceptance: luna, the bootstrap and `luna build` compile the TLS
    sources in the crypto core; a binary that uses crypto but not TLS is
    not bigger than before. (Done: no Mbed TLS in such a binary, but
    PSA's dispatch adds about 8 KB: spec, decision 12.)
- [x] **T2: net's shared buffer** (net.lua)
  - Acceptance: an internal constructor over a transport; net's tests
    unchanged and green.
- [x] **T3: test certificates** (tests/std/tls_data/)
- [x] **T4: handshake and data** (crypto/tls.c, tls.lua, tls_test.lua)
  - Acceptance: TLS 1.2 and 1.3 on loopback in tasks and without async;
    every verification failure refused with its reason; ALPN; the
    reading methods and limits as net's; wrap after plaintext.
- [x] Checkpoint 1 (suites, bootstrap, security review: decisions 9, 10, 14, 15)
- [x] **T5: servers' options** (SNI certificates, mTLS, encrypted keys, tickets)
- [x] **T6: clients' options** (pinning, resumption, insecure, ca, store, SSLKEYLOGFILE)
- [x] **T7: introspection** (version, cipher, peer_certificate, hostname, session)
- [x] **T8: docs**
- [x] Final checkpoint (suites, bootstrap, cross, OpenSSL interop, security review; archive)
  - 2026-10-12: every suite (cross included) and the bootstrap green,
    gen 2 == gen 3; OpenSSL 3.5.9 interop both ways
    (tests/std/tls_data/interop/); a second security review (decisions 9
    and 14 revised, std-async decision 28).
