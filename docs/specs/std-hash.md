# Spec: `@std.hash`

Status: **draft**. Map: [`tasks/std-1-data.md`](../../tasks/std-1-data.md)
(id `std-hash`).

## Objective

Fast non-cryptographic hashes and checksums for integrity checks, hash
tables, sharding and caches. (Cryptographic hashes are `@std.crypto`.)

## API

```lua
local hash = require("@std.hash")

hash.crc32("luna")              --> 3245066049 (a number)
hash.xxh64("luna")              --> an unsigned int64
hash.xxh3("luna", {hex = true}) --> "…" (16 hex digits)

local h = hash.crc32_stream()
h:update("lu"):update("na")
print(h:digest())               --> same as hash.crc32("luna")
```

| Function | Result | Width |
|---|---|---|
| `hash.crc32(data, seed?)` | CRC-32 (IEEE 802.3, as zlib) | number |
| `hash.crc32c(data, seed?)` | CRC-32C (Castagnoli, as iSCSI/ext4) | number |
| `hash.crc64(data)` | CRC-64/XZ | unsigned int64 |
| `hash.adler32(data, seed?)` | Adler-32 (zlib) | number |
| `hash.fnv1a32(data)`, `hash.fnv1a64(data)` | FNV-1a | number / unsigned int64 |
| `hash.murmur3(data, seed?)` | MurmurHash3 x86_32 | number |
| `hash.xxh32(data, seed?)` | XXH32 | number |
| `hash.xxh64(data, seed?)` | XXH64 | unsigned int64 |
| `hash.xxh3(data, seed?)` | XXH3 64-bit | unsigned int64 |

- Every function also takes `opts.hex = true` to return lowercase hex
  (8 or 16 digits). A `seed` is a number or int64.
- Streaming: `hash.<name>_stream(seed?)` returns an object with
  `update(data)` (chainable) and `digest(opts?)`, for every function.

## Technical design

Native module; CRCs table-driven (slicing-by-8), Adler/FNV/Murmur in C,
the xxHash family from **xxHash** (BSD-2, `xxhash.h`), fetched through
`scripts/deps.lock`.

## Testing strategy

`tests/std/hash_test.lua`: the standard check values (CRC-32 of
`"123456789"` = `0xcbf43926`, CRC-32C = `0xe3069283`, CRC-64/XZ =
`0x995dc9bbdf1939fa`, Adler-32 of `"Wikipedia"` = `0x11e60398`), FNV and
Murmur3 reference vectors, xxHash's sanity values; seeds; streaming equals
one-shot for random splits; hex output. Runs as a binary on the three
targets.

## Success criteria

1. Every published check value matches.
2. Streaming and one-shot agree for any split of the input.
