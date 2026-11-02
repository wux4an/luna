# Plan: @std.tls

Spec: [internals/specs/std-tls.md](../../../internals/specs/std-tls.md).

Dependency order: the sources come in and build in every mode (luna, the
bootstrap, `luna build`) before any code uses them; net's buffer is shared
before a TLS connection is built on it; a minimal client and server work
end to end before the options are added; a security review closes each
phase.

1. **Sources** — Mbed TLS 4.1.1's TLS and X.509 sources and Mozilla's
   bundle (through certifi, as a generated C header) in scripts/deps.lock;
   `mbedtls_config.h`; built into the crypto core in xmake, the bootstrap
   and `luna build`; the size a binary gains measured.
2. **Shared buffer** — `@std.net` gets an internal constructor for a
   buffered connection over any transport; TCP and Unix use it (a
   refactor: net's tests unchanged and green).
3. **Test certificates** — `tests/std/tls_data/make.sh` (OpenSSL in an
   Alpine container), the files committed.
4. **Handshake and data** — `crypto/tls.c` (contexts in steps over
   non-blocking BIO callbacks) and `tls.lua`: `connect`, `listen`, `wrap`,
   verification and its codes, versions, ALPN, the reading methods.
5. Checkpoint 1: every suite, bootstrap, adversarial security review.
6. **Servers' options** — certificates by SNI, mTLS, password-protected
   keys, session tickets.
7. **Clients' options** — pinning, resumption, `insecure` with its
   warning, `ca` in its forms, the system store and `SSL_CERT_FILE`,
   SSLKEYLOGFILE.
8. **Introspection** — `version`, `cipher`, `peer_certificate`,
   `hostname`, `session`.
9. **Docs** — AGENTS.md, README, the spec's decisions.
10. Final checkpoint: every suite, bootstrap, cross, a manual
    interoperability check against OpenSSL's `s_client`/`s_server` (in the
    container), a second security review; archive the plan.

Risks: Mbed TLS's configuration with TF-PSA-Crypto's (the TLS layer needs
algorithms crypto_config.h may not enable); the size of binaries that use
TLS (the bundle alone is ~230 KB); `luna build` compiling Mbed TLS per
target (time, cache); a BIO in steps around async (would-read during a
write, TLS 1.3 post-handshake messages).
