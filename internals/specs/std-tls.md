# Spec: `@std.tls`

Status: **done** (2026-10-12). Decided with the user: shortcuts and a
wrapper, the full first version (mTLS, certificates by SNI, pinning,
resumption, SSLKEYLOGFILE), test certificates made once with OpenSSL.
Round 4 (map: tasks/archive/std-maps/std-4-network.md, decisions 1 and 9); `@std.http`
builds on it.

## Objective

TLS 1.2 and 1.3 clients and servers with the safety of a browser by
default: certificates and names always verified against the system's
roots, no legacy versions or ciphers, nothing insecure unless asked by
name. A TLS connection reads and writes exactly as a `@std.net`
connection does (the same buffered methods, limits and timeouts), waits
through `@std.async` when it is loaded, and blocks otherwise.

## Tech stack

- **Mbed TLS 4.1.1** (LTS, supported until March 2029; Apache-2.0): its
  TLS and X.509 sources only, compiled into `@std.crypto`'s core over the
  **TF-PSA-Crypto 1.1.1** already there (the version Mbed TLS 4.1.1
  ships): one copy of the crypto in any binary.
- **Mozilla's CA bundle** (as certifi publishes it, MPL-2.0), compiled
  into the core as the fallback when the system has no store.
- `@std.tls` is Lua (`src/std/tls/tls.lua`) over the crypto core and
  `@std.net`, as `@std.password` is Lua over the crypto core.

## API

```lua
local tls = require("@std.tls")

-- Clients
local conn = assert(tls.connect("example.com", 443, {alpn = {"h2", "http/1.1"}, timeout = 10}))
conn:write("GET / HTTP/1.1\r\nHost: example.com\r\n\r\n")
local status = conn:read_line()            -- every method of a net connection
conn:alpn()        --> "h2"
conn:version()     --> "TLSv1.3"
conn:cipher()      --> "TLS1-3-AES-128-GCM-SHA256"
conn:peer_certificate()  --> {subject, issuer, sans, not_before, not_after, sha256}
conn:session()     --> an opaque string: resume with {session = s} next time
conn:close()       -- sends close_notify, then closes the socket

-- Wrapping a connection that exists (STARTTLS, a proxy's CONNECT)
local raw = assert(net.tcp.connect("mail.example.com", 587))
local secure = assert(tls.wrap(raw, {hostname = "mail.example.com"}))

-- Servers
local server = assert(tls.listen("*", 8443, {cert = "cert.pem", key = "key.pem"}))
local client = assert(server:accept())     -- the handshake is done by then
client:hostname()  --> the name the client asked for (SNI)

tls.listen("*", 443, {
    cert = "default.pem", key = "default.key",                     -- no name, or another one
    certs = {["a.example"] = {cert = "a.pem", key = "a.key"},
             ["*.b.example"] = {cert = "b.pem", key = "b.key"}},   -- by SNI
    client_auth = {ca = "clients.pem", required = true},          -- mTLS
    alpn = {"h2", "http/1.1"},
})
local config = assert(tls.server_config({cert = "cert.pem", key = "key.pem"}))
local secured = assert(tls.wrap(raw_server_conn, config))         -- wrap on the server side
```

### Client options

| Option | Default | Meaning |
|---|---|---|
| `hostname` | the host given | name to verify and send in SNI (`wrap` needs it, or `insecure`) |
| `ca` | the system's store | a PEM file path, PEM text, or a list of them: the roots to trust |
| `cert`, `key` | none | a client certificate (mTLS) |
| `pin` | none | `"sha256/<base64>"` of the peer's public key (SPKI), or a list: one must match, besides the normal verification |
| `alpn` | none | protocols offered, in order |
| `versions` | `{min = "1.2", max = "1.3"}` | `"1.2"` or `"1.3"` |
| `session` | none | a `conn:session()` string to resume |
| `timeout` | none | seconds for the connect and the handshake |
| `insecure` | `false` | `true` skips every verification (never by default; a warning on stderr) |

### Server options

`cert`/`key` (paths or PEM text; the key may be a password-protected
PEM with `password`), and/or `certs` by host (exact names and `*.`
wildcards; `cert`/`key` serve a client that asks for no name or another
one, and without them such a client is refused), `client_auth = {ca,
required}`, `alpn` (the server's preference order), `versions`, `tickets`
(session tickets, on by default with keys rotated every hour; off with
`client_auth` unless asked for), `timeout`
(each handshake; 10 seconds by default). `server:accept()` returns a
client's handshake failure as `nil, message, code`: the server goes on.

## Behavior

- **Verification** (clients always, servers with `client_auth`): the
  chain up to a trusted root, validity dates, the name (SAN DNS and IP
  entries; the subject CN is not used), key usage; failures are `nil,
  message, "certificate"` with the reason (`expired`, `untrusted`, `name
  mismatch`, `revoked` is not checked: no CRL or OCSP). Other handshake
  failures are `"tls"`; timeouts `"timeout"`; the network's codes pass
  through (`refused`, `reset`…).
- **Roots**: the system's store, the first that exists of
  `/etc/ssl/certs/ca-certificates.crt`, `/etc/pki/tls/certs/ca-bundle.crt`,
  `/etc/ssl/ca-bundle.pem`, `/etc/ssl/cert.pem` (and `SSL_CERT_FILE` when
  set), read once per process; else the bundle compiled in.
- **Versions and ciphers**: TLS 1.2 and 1.3 only; TLS 1.2 with ECDHE and
  AEAD suites only; no renegotiation, no compression.
- **Reading and writing**: the buffered methods of a net connection with
  the same limits and timeouts (`read_line` 64 KiB…); a peer that closes
  without `close_notify` is `"closed"` only after the data before it.
  Writes of several tasks take turns. Without `@std.async` every wait is
  `poll`.
- **SSLKEYLOGFILE**: when the variable is set at a handshake, its keys
  are appended there in the NSS key log format (for Wireshark); never
  otherwise.
- **Threads**: safe in `async.thread` (TF-PSA-Crypto is built with
  `MBEDTLS_THREADING_C`); a connection belongs to the state that made it.

## Technical design

- Mbed TLS's `ssl_*.c`, `x509*.c` and `pkcs7.c` installed into
  `src/std/crypto/deps/mbedtls/` (scripts/deps.lock, `mbedtls_config.h`
  as an overlay); the crypto core gains a TLS context userdata
  (`crypto/tls.c`): configurations, handshake, read, write and
  close_notify in steps that answer "would read" or "would write" instead
  of blocking, over BIO callbacks that `recv`/`send` the socket's
  descriptor non-blocking.
- `tls.lua` drives the steps with the waits of `@std.net` (async or poll),
  and reuses net's connection buffer through an internal constructor of
  `@std.net` (a transport with `recv`, `send`, `fd`, `close`), so a TLS
  connection and a TCP one cannot behave differently.
- Root certificates parsed once per process (the store, or the bundle),
  shared by every configuration.
- The TLS code is a **part** of the crypto core, `@std.crypto.native.tls`
  (`luaopen_std_crypto_native_tls`, src/std/crypto/tls.c): `luna build`
  links crypto's object once and collects the sections no entry reaches,
  so a program that only hashes carries no Mbed TLS
  (internals/specs/std-conventions.md, "Mixed modules").

## Commands

```
xmake                          # fetches Mbed TLS and the CA bundle (scripts/deps.lock), builds luna
sh tests/run.sh std:tls        # the tests, also as a binary
sh tests/run.sh cross:tls      # as arm64 and rv64 binaries under qemu
sh tests/std/tls_data/make.sh  # regenerates the test certificates (OpenSSL; only by hand)
```

## Project structure

```
src/std/tls/tls.lua            the API (Lua)
src/std/crypto/tls.c, tls.h    the TLS layer of the crypto core
src/std/crypto/mbedtls_config.h  Mbed TLS's configuration (overlay)
src/std/crypto/deps/mbedtls/   fetched: Mbed TLS's TLS and X.509 sources
src/std/crypto/deps/cacert/    fetched: Mozilla's bundle, as a C header
tests/std/tls_test.lua         the tests
tests/std/tls_data/            certificates made by make.sh (committed)
```

## Testing strategy

`tests/std/tls_test.lua`, loopback only, with certificates from
`tests/std/tls_data/` (a CA, a server for `localhost`, `127.0.0.1` and
`::1`, one expired, one for another name, one from another CA, a client
certificate, a password-protected key; valid for 100 years, made once by
`make.sh` with OpenSSL and committed): handshakes with each version,
ALPN, SNI with several certificates, mTLS required and refused, every
verification failure and its code, pinning, resumption, `wrap` after a
plaintext exchange, the reading methods and their limits, close_notify
and a peer that drops the connection, timeouts, tasks and no async,
SSLKEYLOGFILE written only when set. Runs as a binary on the three
targets.

## Boundaries

- Always: verify by default; refuse TLS 1.0/1.1 and non-AEAD suites;
  keep key material out of messages and logs (SSLKEYLOGFILE is the only
  exception, and only when asked).
- Ask first: OCSP or CRL checking, TLS 1.3 0-RTT (early data), DTLS,
  QUIC's TLS, a CA bundle update policy.
- Never: `insecure` by default; renegotiation; a second copy of
  TF-PSA-Crypto.

## Success criteria

1. A client and a server of this module complete TLS 1.2 and 1.3
   handshakes on loopback in tasks and without async, on the three
   targets.
2. Every verification failure is refused with its own reason, and none
   can be reached without `insecure = true`.
3. A TLS connection passes the same reading tests as a TCP one (shared
   buffer).

## Decisions

1. Shortcuts (`tls.connect`, `tls.listen`) and `tls.wrap` for a
   connection that exists (the user's choice).
2. The whole first version: mTLS, certificates by SNI, pinning,
   resumption, SSLKEYLOGFILE (the user's choice).
3. Test certificates made once with OpenSSL and committed, as
   `tests/std/crypto_data/` (the user's choice).
4. Mbed TLS 4.1.1 (the LTS that ships TF-PSA-Crypto 1.1.1, the version
   pinned for `@std.crypto`); its sha256 checked against the project's
   published sum.
5. The CA bundle is certifi's `cacert.pem` (Mozilla's roots, MPL-2.0),
   pinned by version and sha256 like any source.
6. Names come only from the subject alternative names: Mbed TLS falls
   back to the subject's CN when a certificate has none, and the client's
   verify callback refuses that. A host given as an address is never sent
   as SNI (RFC 6066) and must be an iPAddress entry, never a DNS one.
7. `MBEDTLS_HAVE_TIME_DATE` is on in crypto_config.h: without it Mbed
   TLS never checks validity dates (an expired certificate would pass).
8. Without `cert`/`key`, a server with `certs` refuses a client whose SNI
   matches no entry (a Lua table has no "first" entry, and serving some
   other host's certificate leaks it).
9. Each server handshake is bounded (10 s unless `timeout`), in `accept`
   and in server-side `wrap`. With @std.async, one detached task per
   server accepts and runs up to 64 handshakes at once, and `accept`
   returns the first that ends, so silent clients hold places, not the
   server; a place is freed when a caller takes the result (results never
   overflow), a timeout around one call does not stop the handshakes the
   next takes (`async.spawn({detached = true})`, std-async decision 28),
   and `close` stops them and wakes every caller. Without @std.async they
   go one at a time. A
   client's failure is never `"closed"` (it is `"reset"` when the client
   left): `"closed"` means the server is closed. (Security review: one
   connect-and-close ended the documented accept loop.)
10. A session (`conn:session()`) is tied to the name and the trust it was
    made under (`ca` or the system's roots, the client certificate, the
    pins): one given for another host or another trust is ignored (a full
    handshake), since resumption skips the certificate. An `insecure`
    connection gives no session. A session is a credential (its secrets
    resume the connection): never take one from elsewhere. (Security
    review: a session made with `insecure` resumed into a verifying
    client.)
11. A write that was interrupted (a timeout while Mbed TLS held part of
    it) breaks the connection: Mbed TLS would otherwise send the old data
    and report the new as sent.
12. A binary that uses `@std.crypto` but not TLS carries no Mbed TLS
    code, but is about 8 KB larger than before (515,608 to 523,704 bytes
    with `-O size`): TF-PSA-Crypto's configuration is global, and its
    dispatch reaches the algorithms TLS added (X25519, ECDH, the HKDF
    steps, TLS 1.2's PRF) and the clock. A binary with `@std.tls` is
    about 1.1 MB.
13. Closing at once after writing can reset the connection when a TLS 1.3
    server's session ticket arrives after the close (the kernel answers
    a closed socket with a reset, and the peer loses what it had not
    read). `close` reads what already arrived, without waiting; the
    graceful end is `shutdown("write")`, read to the end, `close`.
14. With `client_auth = {required = false}`, a client certificate that
    fails verification is not shown: `peer_certificate()` is nil on the
    server, so an application cannot take an unverified subject for an
    identity. Every certificate has `verified`. With `client_auth`,
    session tickets are off unless `tickets = true`: a TLS 1.3 ticket
    resumes without the client's certificate (second security review).
15. A client's name must be a dNSName entry (Mbed TLS also accepts a URI
    entry equal to the host), and a server refuses an SNI name that is
    not a host name (control characters, "/"), so `conn:hostname()` is
    always one.

16. `tls.server(listener, opts)` makes a TLS server over a @std.net
    server that is already listening (a socket a process inherited:
    @std.http's workers), with `tls.listen`'s TLS options.

17. ACME's needs (@std.http.acme), in the TLS part of the crypto core:
    - `tls.csr({key, names, subject})` and `tls.certificate({key | csr,
      names, subject, issuer = {cert, key}, days | not_before/not_after,
      ca, acme_identifier})` write PEM with Mbed TLS's `x509write`
      (`MBEDTLS_X509_CRT_WRITE_C`, `_CSR_WRITE_C`); keys are PEM, a path
      or a @std.crypto key (ECDSA or RSA; Ed25519 is not in Mbed TLS's
      X.509). Serials are 128 random bits; leaves get digitalSignature
      and keyEncipherment, CAs keyCertSign and cRLSign; key identifiers
      are written. Mbed TLS writes the alternative names backwards: the
      core hands them over reversed, so they come out in the given order.
    - `tls.csr_info(pem)` checks a request's signature and returns its
      names and subject (a CA's side, the test CA's).
    - `tls.certificate_info(pem)` gives a certificate's fields (those of
      `peer_certificate`) with its serial, authority key identifier
      (ACME Renewal Information's certificate ID) and acmeIdentifier.
    - `alpn_certs = {[protocol] = {[host] = {cert, key}}}` serves a
      certificate only to a client that chose `protocol` (acme-tls/1,
      RFC 8737); the protocol joins the ALPN list. The certificate is
      chosen in Mbed TLS's certificate callback, which runs after the
      ClientHello (ALPN known); the SNI callback only checks and keeps the
      name, and still refuses a name nothing serves with an alert. A
      client that chose such a protocol for a name without its
      certificate fails: it never gets the ordinary one.
    - The critical acmeIdentifier extension is accepted when a server's
      own certificates are parsed (Mbed TLS refuses unknown critical
      extensions); Mbed TLS's client still refuses it, so a TLS-ALPN-01
      certificate is validated by a CA, never by this module.
    - `server:configure(opts | config)` replaces a server's certificates:
      the next handshakes use them; connections already made keep theirs
      (each holds a reference to its configuration).

## Open questions

- None blocking. Interoperability is tested only against this module
  itself (no host tools at test time); a manual check against OpenSSL's
  `s_client`/`s_server` is part of the final checkpoint.
