# Plan: `@std` round 1 — bit, int64, bytes, encoding, hash, utf8, random, uuid, crypto, password

Map: [`std-1-data.md`](../std-maps/std-1-data.md). Specs: [`std-bit`](../../../internals/specs/std-bit.md),
[`std-int64`](../../../internals/specs/std-int64.md), [`std-bytes`](../../../internals/specs/std-bytes.md),
[`std-encoding`](../../../internals/specs/std-encoding.md), [`std-hash`](../../../internals/specs/std-hash.md),
[`std-utf8`](../../../internals/specs/std-utf8.md), [`std-random`](../../../internals/specs/std-random.md),
[`std-uuid`](../../../internals/specs/std-uuid.md), [`std-crypto`](../../../internals/specs/std-crypto.md),
[`std-password`](../../../internals/specs/std-password.md). Tasks: [`todo.md`](todo.md).

## Architecture decisions

1. **int64 first**: `bytes`, `hash`, `random`, `encoding.varint` return or
   accept int64 for values beyond 2^53. Its C API (`luna_int64_push`,
   `luna_int64_test`) lives in a header-only file shared by the native
   modules (`src/std/int64.h`), like the error helper: a module that
   needs int64 values requires `@std.int64` from its Lua part, so
   `luna build` links both.
2. **Every C dependency through `scripts/deps.lock`** (xxHash, the UCD,
   TF-PSA-Crypto, Monocypher, crypt_blowfish). `deps.lua` gains support for
   plain files (the UCD's `.txt` inside UCD.zip are archives already;
   single-file downloads if needed).
3. **Generated tables** (Unicode) are produced by an xmake-side Lua
   generator into `src/std/utf8/deps/unicode/tables.h` (gitignored, so
   `luna build` gets it with the module's sources), rewritten only when
   its content changes (the `embedded_lua.c` rule: no-op builds and the
   bootstrap fixed point).
4. **TF-PSA-Crypto is configured by luna** (`src/std/crypto/crypto_config.h`,
   applied by the lock's `overlay`): only the mechanisms used, so
   binaries that use `crypto` stay small; Mbed TLS 4.1 LTS (TLS, X.509)
   joins it in round 4. (Decided in T11: Mbed TLS 3.6 LTS ends in March
   2027, 4.1 LTS in March 2029.)
5. Every test file runs as a binary on the three targets
   (`tests/std/binaries.sh`), as in previous rounds.

## Dependency graph

```
T2 bit
T3 int64 ─┬─ T4 bytes ─ T5 encoding
          ├─ T6 hash (xxHash)
          └─ T9 random ─ T10 uuid
T7 utf8 basics ─ T8 utf8 Unicode (UCD + generator)
T9 random ─ T11 crypto hashes/MAC/KDF (TF-PSA-Crypto, Monocypher) ─ T12 crypto AEAD ─ T13 crypto keys ─ T14 password (crypt_blowfish)
all ─ T15 docs
```

## Risks

| Risk | Impact | Mitigation |
|---|---|---|
| Lua 5.1 cannot compare int64 with numbers (`__lt`) | Medium | Clear error naming the fix; methods `lt`/`le`; documented in the spec |
| Unicode tables size and generator correctness | Medium | Two-level tables; NormalizationTest.txt (all lines) as the oracle |
| TF-PSA-Crypto build config mistakes (missing module, insecure option) | High | Its own config header, NIST/RFC vectors per primitive, `luna nm` to check what is linked |
| Crypto misuse through the API | High | `seal`/`open` handle nonces; no unauthenticated modes; tampering tests |
| Endianness assumptions | Low | All targets little-endian today; explicit `>` formats tested |

## Checkpoints

- After T6: bit, int64, bytes, encoding, hash; smoke + bootstrap.
- After T10: utf8, random, uuid; smoke + bootstrap.
- After T15: crypto, password, docs; smoke + bootstrap.
