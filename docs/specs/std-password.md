# Spec: `@std.password`

Status: **draft**. Map: [`tasks/std-1-data.md`](../../tasks/std-1-data.md)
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

Native: Argon2id from **Monocypher** (already fetched for `@std.crypto`;
its `crypto_argon2`, computing the lanes sequentially), bcrypt from
**crypt_blowfish** (Openwall, public domain), fetched through
`scripts/deps.lock`; the PHC string format (base64 without padding) in
Lua.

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
