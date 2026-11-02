# Spec: `@std` round 1 — what Lua 5.1 lacks, bytes and crypto (capability map)

Status: **done**; module specs in `internals/specs/std-<name>.md`, plan in
[`plan.md`](../std-round-1/plan.md). Index: [`std-maps.md`](../../std-maps.md).

## Objective

Give Luna programs what Lua 5.1 does not have and every runtime takes for
granted: bitwise operations, exact 64-bit integers, UTF-8 and Unicode,
binary layouts, encodings, hashes, good randomness, UUIDs, cryptography and
password hashing. Everything else in `@std` (formats, network, databases)
builds on this round.

## Capability map

| id | Responsibility | Depends on | Kind |
|---|---|---|---|
| `std-bit` | Bitwise ops on 32-bit values, LuaJIT's `bit` API | std-conventions | N |
| `std-int64` | Exact signed/unsigned 64-bit integers: arithmetic, comparison, parsing, formatting, bytes | std-conventions | N |
| `std-bytes` | `pack`/`unpack` (Lua 5.3 `string.pack` formats), a growable buffer, byte helpers | std-int64 | N |
| `std-encoding` | hex, base64 (std/url, padding), base32, base58, ascii85, varint, quoted-printable, percent | std-bytes | N |
| `std-hash` | Non-cryptographic hashes: crc32, crc64, adler32, fnv1a, xxh3/xxh64, murmur3 | std-int64 | N |
| `std-utf8` | Lua 5.3 `utf8` backported, plus validation, char-wise `sub`, display width, case mapping and NFC/NFD | std-conventions | M |
| `std-random` | Seedable PRNG (xoshiro256**) and the system's CSPRNG: ints, floats, choice, shuffle, sample, weighted, normal | std-int64 | M |
| `std-uuid` | UUID v4/v7 and ULID: generate, parse, validate | std-random | M |
| `std-crypto` | Hashes (md5, sha1, sha2, sha3, blake2b), HMAC, HKDF, PBKDF2, constant-time compare, AES-GCM, ChaCha20-Poly1305, Ed25519, X25519, ECDSA P-256, RSA, PEM/DER keys | std-random, std-encoding | N |
| `std-password` | Argon2id hashing and verification, bcrypt verification, safe defaults | std-crypto | N |

Build order: bit, int64 → bytes → encoding, hash, utf8 → random → uuid,
crypto → password.

## Decisions (from the decision form)

1. Flat module names; families as fields (`crypto.sha256`).
2. One `encoding` module with every encoding.
3. `utf8` includes NFC/NFD and full case folding (Unicode tables, only in
   binaries that use it).
4. Third-party C is fetched through `scripts/deps.lock`, never committed:
   - **TF-PSA-Crypto** 1.1 LTS (Apache-2.0), the cryptography of Mbed TLS
     4.x: SHA family, HMAC, HKDF, PBKDF2, AES-GCM, ChaCha20-Poly1305, ECDSA,
     RSA, PEM/DER (Mbed TLS 4.1 LTS adds TLS in round 4). Mbed TLS 3.6 was
     the first choice; 3.6 LTS ends in March 2027 and 4.1 LTS in March
     2029 (decided in T11, internals/specs/std-crypto.md);
   - **Monocypher** (CC0/BSD-2): Ed25519, X25519, BLAKE2b,
     XChaCha20-Poly1305 and Argon2id — the PSA builtins have neither
     Ed25519 nor BLAKE2b (decided while writing the specs);
   - **crypt_blowfish** (Openwall, public domain): bcrypt verification;
   - **xxHash** (BSD-2): xxh3/xxh64;
   - **Unicode Character Database** files (Unicode license): turned into
     C tables at build time by a generator script, like
     `build/gen/embedded_lua.c`.

## Assumptions (to settle in the module specs)

1. **`int64` values are interned userdata**: one userdata per distinct
   value (weak cache), so `==` and table keys work like numbers.
   Arithmetic mixes int64 and numbers (`x + 1`). Lua 5.1 only calls `__lt`
   and `__le` when **both** operands are int64, so `x < 10` raises a clear
   error; you write `x < int64(10)` or `x:lt(10)`. This is a limit of
   Lua 5.1, documented in the spec.
2. Digests are lowercase hex strings by default, raw bytes on request.
   32-bit hashes (crc32, adler32, fnv1a-32) are plain numbers; 64-bit ones
   are int64.
3. Lua strings are already byte strings: `bytes` works on strings, plus
   one mutable `buffer` type for building binary data efficiently.
4. Secret material (keys, passwords) lives in Lua strings; the module
   cannot guarantee zeroing them in memory (documented).

## Out of this round

TLS sockets (round 4, with `net`), X.509 chain validation beyond what
`crypto` needs to read keys, `big` (arbitrary precision; optional in the
form, not selected).
