# Spec: `@std.crypto`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-1-data.md`](../../tasks/archive/std-maps/std-1-data.md)
(id `std-crypto`).

## Objective

Modern cryptography that is hard to misuse: hashes, MACs, key
derivation, authenticated encryption, signatures and key exchange, keys in
PEM/DER — with safe defaults, constant-time comparisons and no footguns
(no unauthenticated encryption, no ECB, no MD5 for passwords).

## API

```lua
local crypto = require("@std.crypto")

crypto.sha256("luna")                        --> hex digest
crypto.hmac("sha256", key, message, {raw = true})
local key = crypto.random(32)
local sealed = crypto.xchacha20_poly1305.seal(key, "secret")   -- random nonce inside
local plain = assert(crypto.xchacha20_poly1305.open(key, sealed))

local pair = crypto.ed25519.keypair()
local sig = crypto.ed25519.sign(pair.secret, "message")
crypto.ed25519.verify(pair.public, "message", sig)   --> true
```

### Hashes and MACs

| Function | Result |
|---|---|
| `crypto.hash(alg, data, opts?)` | `alg`: `md5`, `sha1`, `sha224`, `sha256`, `sha384`, `sha512`, `sha3_256`, `sha3_512`, `blake2b` (`opts.size` 1–64); hex digest, raw bytes with `opts.raw` |
| `crypto.md5(data)` … `crypto.blake2b(data)` | Shortcuts for each `alg` |
| `crypto.hasher(alg)` | Streaming: `update(data)` (chainable), `digest(opts?)` |
| `crypto.hmac(alg, key, data, opts?)` | HMAC with any SHA-2/SHA-3 `alg`; `blake2b` uses its keyed mode |
| `crypto.equal(a, b)` | Constant-time comparison of two strings |

### Key derivation

| Function | Result |
|---|---|
| `crypto.hkdf(alg, ikm, opts)` | HKDF (RFC 5869): `opts.salt`, `opts.info`, `opts.length` |
| `crypto.pbkdf2(alg, password, salt, iterations, length)` | PBKDF2-HMAC (for interoperability; passwords → `@std.password`) |
| `crypto.argon2id(password, salt, opts)` | Argon2id (RFC 9106): `opts.memory` (KiB) and `opts.iterations` required, `opts.parallelism`, `opts.length` (32), `opts.key`, `opts.ad` |

### Authenticated encryption

| Table | Key | Nonce |
|---|---|---|
| `crypto.xchacha20_poly1305` | 32 bytes | 24 bytes (random nonces are safe) — **the recommended default** |
| `crypto.chacha20_poly1305` | 32 bytes | 12 bytes (RFC 8439) |
| `crypto.aes_gcm` | 16, 24 or 32 bytes | 12 bytes |

Each has:

- `seal(key, plaintext, opts?)` → `nonce .. ciphertext .. tag`, with a
  fresh random nonce (or `opts.nonce`), and `opts.aad` (additional data);
- `open(key, sealed, opts?)` → plaintext, or `nil, message, "invalid"`
  when authentication fails (wrong key, tampered data, wrong `aad`);
- `encrypt(key, nonce, plaintext, aad?)` / `decrypt(key, nonce,
  ciphertext_and_tag, aad?)` for protocols that manage nonces themselves.

### Signatures and key exchange

| Table | Functions |
|---|---|
| `crypto.ed25519` | `keypair(seed?)` → `{public, secret}` (32/64 raw bytes), `sign(secret, msg)`, `verify(public, msg, sig)` → boolean (RFC 8032) |
| `crypto.x25519` | `keypair()`, `shared(secret, peer_public)` → 32 bytes (RFC 7748); feed the result to `hkdf` |
| `crypto.ecdsa` (P-256) | `keypair()` → key object |
| `crypto.rsa` | `keypair(bits?)` (2048 default, ≥ 2048) → key object |

Key objects (ECDSA, RSA, and any loaded key) have `sign(data, opts?)`
(SHA-256 by default; RSA: PSS by default, `opts.padding = "pkcs1"`),
`verify(data, sig, opts?)` → boolean, `public()` (the public half),
`pem(opts?)` / `der(opts?)` (private by default for private keys;
`opts.public = true`), and for RSA `encrypt(data)`/`decrypt(data)` (OAEP,
SHA-256). `crypto.load_key(pem_or_der, password?)` reads PKCS#1, PKCS#8
and SubjectPublicKeyInfo keys, encrypted PEM included.

### Randomness

`crypto.random(n)` → `n` bytes from the system's CSPRNG (same as
`random.bytes`).

## Behavior

- Failures that come from data (bad signature encoding, bad PEM, failed
  authentication, wrong password for a key) return
  `nil, message, "invalid"`; `verify` returns `false` for a wrong
  signature. Wrong key sizes, unknown algorithms or options raise.
- Weak choices are not offered for new data: MD5 and SHA-1 exist only as
  hashes (legacy checksums), RSA keys below 2048 bits are rejected, there
  is no unauthenticated cipher mode.
- Secrets are Lua strings; they cannot be wiped from memory (documented).

## Technical design

- Native core (mixed module: `crypto.lua` is the API) with two fetched
  libraries (`scripts/deps.lock`):
  - **TF-PSA-Crypto** 1.1 (Apache-2.0), the cryptography of Mbed TLS 4.x
    behind the PSA API, from its LTS branch (with Mbed TLS 4.1 LTS,
    supported until March 2029): SHA-1/2/3, MD5, HMAC, HKDF, PBKDF2,
    AES-GCM, ChaCha20-Poly1305, ECDSA P-256, RSA, PEM/DER, ASN.1. Built
    with luna's `src/std/crypto/crypto_config.h` (copied over the
    library's by the lock's `overlay`), enabling only what is used.
  - **Monocypher** 4 (CC0/BSD-2): Ed25519 (RFC 8032, its `optional/`
    SHA-512 variant), X25519, BLAKE2b, XChaCha20-Poly1305 (and Argon2id
    for `@std.password`).
- Randomness: `getrandom(2)` for `crypto.random` and, through
  `MBEDTLS_PSA_CRYPTO_EXTERNAL_RNG`, for the library.

## Testing strategy

`tests/std/crypto_test.lua`: NIST/RFC test vectors — FIPS 180-4 (SHA),
FIPS 202 (SHA-3), RFC 7693 (BLAKE2b), RFC 4231 (HMAC-SHA2), RFC 5869
(HKDF), RFC 6070 (PBKDF2-SHA1), NIST GCM vectors, RFC 8439
(ChaCha20-Poly1305), XChaCha20 draft vectors, RFC 8032 (Ed25519),
RFC 7748 (X25519); seal/open round trips and every tampering case
(flipped bit in nonce, ciphertext, tag, aad; wrong key); ECDSA/RSA sign
and verify, OAEP round trip, PEM/DER round trips and loading keys made by
OpenSSL (fixtures); constant-time `equal` results. Runs as a binary on the
three targets.

## Success criteria

1. Every published test vector passes.
2. Any tampering makes `open` fail and `verify` return false.

## Decisions

1. **Monocypher next to TF-PSA-Crypto**: the PSA builtins have neither
   Ed25519 nor BLAKE2b (nor XChaCha20 or Argon2id); Monocypher covers
   them in one small, audited file.
2. `xchacha20_poly1305` is the recommended default (random nonces are
   safe with 24 bytes); `seal`/`open` handle nonces so users do not.
3. **TF-PSA-Crypto 1.1 LTS instead of Mbed TLS 3.6 LTS** (decided while
   implementing): 3.6 is supported only until March 2027, 4.1 (whose
   cryptography is TF-PSA-Crypto 1.1) until March 2029. Code is written
   against the PSA API, which is the only crypto API of 4.x; Mbed TLS
   itself (TLS, X.509) comes in round 4.
4. The library is installed flat in `deps/tfpsa/` (its sources and
   internal headers in one directory, public headers under `psa/`,
   `mbedtls/`, `tf-psa-crypto/`): one include path per library. The rule
   for every native module: its C files see each `deps/<lib>/` as an
   include path, in luna's build (xmake) and in `luna build`
   (`runtime.std_includes`).
5. No DRBG and no entropy module in the library: `getrandom` is already a
   CSPRNG (`MBEDTLS_PSA_CRYPTO_EXTERNAL_RNG`). Keys are volatile and live
   for one call: no key storage, no file system, no threads.
6. Hashes and MACs return lowercase hex by default (`opts.raw` for
   bytes); KDFs return raw bytes (they make keys). `sha3_224` and
   `sha3_384` are offered too.
7. MD5 is only a hash: `hmac`, `hkdf` and `pbkdf2` refuse it. SHA-1 is
   accepted there (HMAC-SHA1 is still sound and needed for TOTP and old
   webhooks; RFC 6070's PBKDF2 vectors use it). `blake2b` in `hmac` is
   BLAKE2b's keyed mode (keys up to 64 bytes); HKDF and PBKDF2 need an
   HMAC hash.
8. PSA rejects empty HMAC keys; HMAC pads a short key with zeros, so an
   empty key (or password, in PBKDF2) is passed as `"\0"`, which gives
   the same result.
9. `hasher:digest()` works on a copy of the state (`psa_hash_clone`), so
   the stream can go on, as in `@std.hash`.
10. Authenticated encryption: XChaCha20-Poly1305 is Monocypher's
    `crypto_aead_lock`; ChaCha20-Poly1305 and AES-GCM are PSA AEADs with
    a 16-byte tag, the key imported for the call. `seal` output is
    `nonce .. ciphertext .. tag`; data shorter than a nonce and a tag
    fails `open` like any tampering (`invalid`). Nonces have exactly the
    scheme's size (no other GCM IV lengths); a wrong key or nonce size
    raises.
11. Key objects (RSA, ECDSA, Ed25519) share one interface: `type`,
    `curve` (ECDSA), `bits`, `private`, `sign`, `verify`, `public`,
    `pem`, `der`, and `encrypt`/`decrypt` for RSA. RSA and ECDSA keys keep
    their material in PSA's export format and import it, for each call,
    with the exact policy of that call (a PSA key allows one algorithm,
    and PSS, PKCS#1 v1.5 and OAEP must share the key).
12. ECDSA signs deterministically (RFC 6979, no dependence on the RNG
    for the nonce) and returns DER by default, as OpenSSL does;
    `opts.format = "raw"` gives r‖s (JOSE, WebCrypto). `ecdsa.keypair`
    makes P-256 by default and also P-384 and P-521; loaded keys may be
    any of the three. RSA signs PSS with a salt as long as the hash and
    verifies PSS with any salt length (OpenSSL's default differs).
13. Private keys are written as PKCS#1 (RSA) and SEC1 (EC), what the
    library writes, and PKCS#8 for Ed25519; public keys as
    SubjectPublicKeyInfo. Encrypted keys load from PKCS#8 (PBES2, as
    OpenSSL 3 writes them); the legacy `Proc-Type: 4,ENCRYPTED` PEM is not
    supported. Ed25519 keys load from PKCS#8 and SubjectPublicKeyInfo
    (RFC 8410: fixed DER prefixes before the 32-byte key), so OpenSSL's
    Ed25519 keys work as key objects too.
14. `x25519.shared` rejects an all-zero result (a low-order public key)
    as `invalid`, as RFC 7748 allows, so protocols get contributory
    behavior.
15. The fixtures in `tests/std/crypto_data/` were made by OpenSSL 3.5
    (`make.sh`, run in an Alpine container): luna reads their keys,
    verifies their signatures, decrypts their OAEP ciphertext and makes
    the same Ed25519 signature.
