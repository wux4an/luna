# Spec: `@std.password`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-1-data.md`](../../tasks/archive/std-maps/std-1-data.md)
(id `std-password`).

## Objective

Store passwords correctly with two functions: hash with Argon2id and safe
parameters, verify against Argon2id or legacy bcrypt hashes, and know
when a stored hash should be upgraded.

## API

```lua
local password = require("@std.password")

local stored = password.hash("correct horse")
-- "$argon2id$v=19$m=19456,t=2,p=1$<salt>$<hash>"
password.verify("correct horse", stored)    --> true
password.verify("wrong", stored)            --> false
password.needs_rehash(stored)               --> false (current parameters)
```

| Function | Result |
|---|---|
| `password.hash(pw, opts?)` | A PHC string. Argon2id with `opts.memory` (KiB, default 19456), `opts.iterations` (2), `opts.parallelism` (1), a 16-byte random salt, a 32-byte hash |
| `password.verify(pw, hash)` | `true`/`false`; Argon2id (PHC string) and bcrypt (`$2a$`, `$2b$`, `$2y$`); `nil, message, "invalid"` for a malformed hash string |
| `password.needs_rehash(hash, opts?)` | Whether the hash uses another algorithm or weaker parameters than `opts` (or the defaults) |

## Behavior

- Defaults follow OWASP's Password Storage Cheat Sheet minimum for
  Argon2id (m = 19 MiB, t = 2, p = 1); parameters below a floor
  (m < 8 MiB or t < 1) raise.
- Verification is constant-time in the hash comparison.
- bcrypt is verify-only (to migrate old databases): new hashes are always
  Argon2id; `needs_rehash` is true for bcrypt hashes.
- Passwords longer than 72 bytes verify correctly with Argon2id; for
  bcrypt, as bcrypt itself, only the first 72 bytes count (documented).

## Technical design

A Lua module over `@std.crypto`: Argon2id is `crypto.argon2id`
(Monocypher's `crypto_argon2`, the lanes computed one after the other),
bcrypt is **crypt_blowfish** (Openwall, public domain, fetched through
`scripts/deps.lock`) inside the crypto core; the PHC string format (base64
without padding) is Lua.

## Testing strategy

`tests/std/password_test.lua`: RFC 9106 Argon2id test vector (through an
internal raw function), PHC strings produced by the reference `argon2`
CLI and by Python's `argon2-cffi` (fixtures) verify; bcrypt hashes from
OpenBSD/Python `bcrypt` (all prefixes) verify; wrong passwords fail;
malformed strings are `invalid`; `needs_rehash` cases. Runs as a binary on
the three targets.

## Success criteria

1. Hashes interoperate with the reference implementations both ways.

## Decisions

1. Argon2id only for new hashes; bcrypt verify-only (decision form).
2. Argon2id from Monocypher, not phc-winner-argon2: one fewer dependency
   (Monocypher is already there for `@std.crypto`).
3. Monocypher lives once, in the crypto core: a second copy in a
   password core would give duplicate symbols in a binary that uses both
   modules. So Argon2id is public as `crypto.argon2id` (a KDF with
   explicit cost, key and associated data, which also carries RFC 9106's
   vector) and bcrypt is an internal function of the crypto core next to
   it; `@std.password` is Lua.
4. Only Argon2 version 19 and the `argon2id` variant verify; `argon2i`,
   `argon2d`, other versions and any other scheme are `invalid`, as are
   parameters out of range (they would make verification a denial of
   service): p in 1..255, m from 8·p to 4 GiB, t in 1..1000.
5. `needs_rehash` is true for bcrypt, for parameters below the target
   (memory, iterations or parallelism lower) and for a salt shorter than
   16 or a hash shorter than 32 bytes; stronger parameters do not ask for
   a rehash.
6. bcrypt keys are C strings: as in every bcrypt, a password ends at a NUL
   byte and only its first 72 bytes count. Argon2id has neither limit.
7. Interoperability both ways: the test verifies hashes made by the
   reference `argon2` CLI, argon2-cffi and Python's bcrypt, and recomputes
   the CLI's bytes with `crypto.argon2id`; hashes made by luna were checked
   once with argon2-cffi (`PasswordHasher.verify`, both parameter sets).
