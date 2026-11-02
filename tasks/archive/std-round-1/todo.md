# Tasks: `@std` round 1

Plan: [`plan.md`](plan.md). Each task: failing test first, `xmake smoke`
green and a commit. Tasks that touch what is linked into luna also need
`xmake bootstrap`. Every `tests/std/*_test.lua` also runs as a binary on
the three targets.

- [x] **T1: specs and plan**
  - Files: `internals/specs/std-{bit,int64,bytes,encoding,hash,utf8,random,uuid,crypto,password}.md`, `tasks/`. (S)

- [x] **T2: `@std.bit`**
  - Acceptance: LuaJIT's `bit` API and semantics.
  - Verify: `tests/std/bit_test.lua`; `xmake bootstrap`.
  - Files: `src/std/bit/`, `src/std/std.{c,h}`, tests. (S)

- [x] **T3: `@std.int64`**
  - Acceptance: signed/unsigned kinds, interning, operators and methods, conversions, the shared C API.
  - Verify: `tests/std/int64_test.lua`.
  - Files: `src/std/int64/`, tests. (M)

- [x] **T4: `@std.bytes`**
  - Acceptance: Lua 5.3 pack/unpack (int64 beyond 53 bits), buffer, reader, helpers.
  - Verify: `tests/std/bytes_test.lua`.
  - Files: `src/std/bytes/`, tests. (M)

- [x] **T5: `@std.encoding`**
  - Acceptance: every family with its options, strict decoding with positions.
  - Verify: `tests/std/encoding_test.lua`.
  - Files: `src/std/encoding/`, tests. (M)

- [x] **T6: `@std.hash`**
  - Acceptance: every function, seeds, hex, streaming; xxHash fetched.
  - Verify: `tests/std/hash_test.lua`.
  - Files: `src/std/hash/`, `scripts/deps.lock`, tests. (M)

### Checkpoint 1
- [x] `xmake smoke` and `xmake bootstrap` green

- [x] **T7: `@std.utf8` without tables**
  - Acceptance: Lua 5.3's functions, `valid`, `sub`, `reverse`, `sanitize`.
  - Verify: `tests/std/utf8_test.lua`.
  - Files: `src/std/utf8/`, tests. (S)

- [x] **T8: `@std.utf8` Unicode**
  - Acceptance: UCD fetched, tables generated at build time; `width`, `truncate`, `upper`/`lower`/`fold`, `nfc`/`nfd` pass NormalizationTest.txt.
  - Verify: `tests/std/utf8_test.lua`; `xmake bootstrap` (generated sources).
  - Files: `src/std/utf8/`, `scripts/xmake/unicode.lua`, `scripts/deps.lock`, `xmake.lua`, tests. (L)

- [x] **T9: `@std.random`**
  - Acceptance: xoshiro256** with reference outputs, CSPRNG, every helper, identical sequences on every target.
  - Verify: `tests/std/random_test.lua`.
  - Files: `src/std/random/`, tests. (M)

- [x] **T10: `@std.uuid`**
  - Acceptance: v4, v7 (monotonic), parse/valid/format, ULID.
  - Verify: `tests/std/uuid_test.lua`.
  - Files: `src/std/uuid/`, tests. (S)

### Checkpoint 2
- [x] `xmake smoke` and `xmake bootstrap` green

- [x] **T11: `@std.crypto` hashes, MACs, KDFs**
  - Acceptance: TF-PSA-Crypto (configured by luna) and Monocypher fetched; hashes, hasher, HMAC, `equal`, HKDF, PBKDF2, `random` with their vectors.
  - Verify: `tests/std/crypto_test.lua`.
  - Files: `src/std/crypto/`, `scripts/deps.lock`, tests. (L)

- [x] **T12: `@std.crypto` authenticated encryption**
  - Acceptance: XChaCha20-Poly1305, ChaCha20-Poly1305, AES-GCM: seal/open and encrypt/decrypt, tampering tests.
  - Verify: `tests/std/crypto_test.lua`.
  - Files: `src/std/crypto/`, tests. (M)

- [x] **T13: `@std.crypto` signatures, key exchange, keys**
  - Acceptance: Ed25519, X25519, ECDSA P-256, RSA (PSS, PKCS#1, OAEP), PEM/DER load and export, OpenSSL-made fixtures.
  - Verify: `tests/std/crypto_test.lua`.
  - Files: `src/std/crypto/`, `tests/std/crypto_data/`. (L)

- [x] **T14: `@std.password`**
  - Acceptance: Argon2id PHC hashes, bcrypt verification (crypt_blowfish fetched), `needs_rehash`, interoperable fixtures.
  - Verify: `tests/std/password_test.lua`.
  - Files: `src/std/password/`, `scripts/deps.lock`, tests. (M)

- [x] **T15: documentation**
  - Acceptance: AGENTS.md, README's `@std` table and status; specs marked implemented with their decisions; plan archived.
  - Files: `AGENTS.md`, `README.md`, `internals/specs/`, `tasks/`. (S)

### Final checkpoint
- [x] Every spec's success criteria met
- [x] `xmake smoke` and `xmake bootstrap` green
