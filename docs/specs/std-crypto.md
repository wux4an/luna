# Spec: `@std.crypto`

Status: **draft**. Map: [`tasks/std-1-data.md`](../../tasks/std-1-data.md)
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

- Native module with two fetched libraries (`scripts/deps.lock`):
  - **mbedTLS** 3.6 LTS (Apache-2.0): SHA-1/2/3, MD5, HMAC, HKDF, PBKDF2,
    AES-GCM, ChaCha20-Poly1305, ECDSA P-256, RSA, PEM/DER, ASN.1. Built
    with a luna `mbedtls_config.h` enabling only what is used (and what
    TLS needs in round 4).
  - **Monocypher** 4 (CC0/BSD-2): Ed25519 (RFC 8032, its `optional/`
    SHA-512 variant), X25519, BLAKE2b, XChaCha20-Poly1305.
- Random numbers for mbedTLS come from a CTR-DRBG seeded by `getrandom`.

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

1. **Monocypher next to mbedTLS**: mbedTLS 3.6 has neither Ed25519 nor
   BLAKE2b; Monocypher covers them (and Argon2id for `@std.password`) in
   one small, audited file.
2. `xchacha20_poly1305` is the recommended default (random nonces are
   safe with 24 bytes); `seal`/`open` handle nonces so users do not.
