# Spec: `@std.compress`

Status: **done** (2026-10-12). Decided with the user: a one-shot API and
a streaming one, the formats of the round 4 map (gzip, zlib, deflate,
brotli, zstd), a limit on what decompression produces by default. Round 4
(map: tasks/archive/std-maps/std-4-network.md, decision 12); `@std.http` (content
encodings) and `@std.archive` build on it.

## Objective

Compress and decompress in the formats the web and packages use, in one
call or a piece at a time, safely: data from elsewhere can never make
decompression eat the memory (a "bomb" of a few KB that inflates to GB),
and a damaged or truncated stream is an error, never a silent short
result.

## Tech stack

- **zlib 1.3.2** (zlib license): gzip, zlib and raw deflate. Its file API
  (`gz*.c`: `gzopen`, `gzwrite`…) is not compiled: compression is in
  memory, and CVE-2026-85091 (fixed by Alpine with a patch) is in
  `gzwrite.c`.
- **brotli 1.2.0** (MIT): `br`, the web's content encoding.
- **zstd 1.5.7** (BSD): `zstd`, also a web content encoding and the
  modern archive format. Without its assembly (`ZSTD_DISABLE_ASM`, the C
  path on every target) and without its legacy formats or dictionary
  builder.
- A module per format, `@std.compress.gzip`, `.zlib`, `.deflate`,
  `.brotli` and `.zstd`, each over the part of the native core of its
  library (`@std.compress.native.zlib`, `.zstd`, `.brotli`): a program
  carries only the libraries of the formats it requires (decision 7).
  `@std.compress` itself is their common Lua and `detect`.

## API

```lua
local gzip = require("@std.compress.gzip")      -- also .zlib, .deflate, .brotli, .zstd

-- One call
local gz = gzip.compress(data)                   -- level 6
local back = assert(gzip.decompress(gz))         -- at most 64 MiB out
require("@std.compress.zstd").compress(data, {level = 19})
require("@std.compress.brotli").decompress(br, {max = 1024 * 1024 * 1024})
require("@std.compress.deflate").decompress(raw, {max = false})   -- no limit

-- A piece at a time
local enc = require("@std.compress.zstd").compressor({level = 3})
local out = {enc:write(chunk1), enc:write(chunk2), enc:flush(), enc:finish()}

local dec = gzip.decompressor({max = 100 * 1024 * 1024})
local piece, message, code = dec:write(received) -- what it could produce
dec:finish()                                       -- the end, or "truncated"

-- Which format a buffer starts with (gzip, zlib, zstd; brotli has no magic)
require("@std.compress").detect(data)   --> "gzip" | "zlib" | "zstd" | nil
gzip.version()                          --> "1.3.2", its library's
```

Formats: `@std.compress.gzip`, `.zlib`, `.deflate` (raw, no header),
`.brotli`, `.zstd` (`std.compress.gzip`… too); each has `compress`,
`decompress`, `compressor`, `decompressor` and `version`.

### Options

| Option | Formats | Default | Meaning |
|---|---|---|---|
| `level` | all | gzip/zlib/deflate 6 (0–9), brotli 6 (0–11), zstd 3 (1–22) | speed against size |
| `max` | decompression | 64 MiB | bytes it may produce in all; `false`: no limit |

Streams: `write(data)` returns the bytes produced so far (maybe `""`);
`flush()` (compressors) emits everything given so far, decodable at
once (for a response that streams: SSE, chunks); `finish()` ends the
stream. A decompressor's `finish()` fails with `"truncated"` when the
stream did not end; data after the end of a stream is `"invalid"`
(except gzip, where members may follow one another, as `gzip -d` reads
them).

Errors: `nil, message, code` with `"invalid"` (damaged data, a wrong
checksum; raw deflate and brotli have no checksum, nor zstd frames made
without one, so damage there may decode to other bytes without an
error: use gzip, zlib or zstd as luna writes it to detect it), an empty
input is `"truncated"` (as `gzip -d` says), `"truncated"`, `"too_long"` (past `max`); wrong arguments
(an unknown level, a non-string) raise.

## Behavior

- Output is reproducible: the same input, format and level give the
  same bytes on every target (gzip's header carries no time or name).
  That holds for the one-shot functions; a stream fed in other pieces may
  give other bytes for the same content (zstd's frame records the size
  only when it has all the data at once).
- The limit counts what decompression produces, checked before anything
  grows past it: a stream that would pass `max` stops there with
  `"too_long"`. zstd's window is limited too (`windowLogMax` 27, 128 MiB:
  Zstandard's default), so a frame cannot demand more memory than that.
- Output grows by chunks, never by appending to one string.
- Streams belong to one Lua state; nothing is shared between them, so
  `async.thread` needs nothing more.

## Technical design

- deps in `src/std/compress/deps/{zlib,brotli,zstd}/`, pinned in
  `scripts/deps.lock` with their sha256 (zstd's published sum; zlib's
  and brotli's checked against Alpine's APKBUILDs); `build.conf` lists the
  sources and defines (`ZSTD_DISABLE_ASM`, no legacy formats).
- The core: one userdata per stream over `z_stream`,
  `BrotliEncoderState`/`BrotliDecoderState`, `ZSTD_CCtx`/`ZSTD_DCtx`,
  producing output in bounded steps (at most 64 KiB per C call) that
  compress.lua gathers into a list of chunks; the one-shot functions are
  a stream fed once.
- **Risk to settle in T1**: luna itself links Alpine's `libz.a` and
  `libzstd.a` (the same versions, for LLVM's compressed debug sections).
  The module's copies must not clash with them: either luna links one
  copy (the module's, LLVM using it), or the module's symbols are renamed
  (zlib's `Z_PREFIX`). Binaries built by `luna build` have no LLVM, so
  only luna is concerned.

## Commands

```
xmake                             # fetches zlib, brotli and zstd (scripts/deps.lock), builds luna
sh tests/run.sh std:compress      # the tests, also as a binary
sh tests/run.sh cross:compress    # as arm64 and rv64 binaries under qemu
sh tests/std/compress_data/make.sh  # regenerates the fixtures (the real tools; only by hand)
sh tests/std/compress_data/interop/interop.sh  # the real tools read what luna makes (in a container)
```

## Project structure

```
src/std/compress/compress.lua    @std.compress: the formats' common Lua, detect
src/std/compress/<format>.lua    @std.compress.gzip, .zlib, .deflate, .brotli, .zstd
src/std/compress/stream.h        the stream contract the core's parts share
src/std/compress/{zlib,zstd,brotli}.c  the parts: @std.compress.native.<library>
src/std/compress/native.c        the core's entry (empty: the parts do the work)
src/std/compress/build.conf      sources and defines
src/std/compress/deps/           fetched: zlib, brotli, zstd
tests/std/compress_test.lua      the tests
tests/std/compress_data/         fixtures made by gzip, brotli and zstd (make.sh, committed)
```

## Testing strategy

`tests/std/compress_test.lua`: round trips of every format and level on
empty, small, large (several MiB) and incompressible data, in one call
and in pieces of every size (1 byte, odd sizes); fixtures made by the
real tools (`gzip`, `brotli`, `zstd` in an Alpine container,
`compress_data/make.sh`) decompress to the right bytes, and the tools
read what luna makes (checked by make.sh's interop step); brotli's test
files in its repository (pinned) decompress; every
error and its code (damaged, wrong checksum, truncated, trailing data,
past `max`, a bomb: 1 GiB of zeros in a few KB stopped at the limit
without allocating it); flush makes everything so far decodable;
reproducible output; `detect`. Runs as a binary on the three targets.

## Boundaries

- Always: a limit on decompressed output by default; damaged and
  truncated data are errors; libraries pinned and fetched, never
  committed.
- Ask first: dictionaries (zstd, brotli), more formats (xz, lz4),
  multithreaded zstd, a `gz*.c`-like file API.
- Never: decompression without a limit by default; a second copy of a
  library that luna already links, if it can clash.

## Success criteria

1. Every format round-trips at every level, in one call and in pieces,
   identical on the three targets.
2. What the real tools make decompresses, and they read what luna makes.
3. No input can make decompression produce more than `max`, or zstd use
   more window than its limit.

## Decisions

1. One-shot functions and streams (the user's choice).
2. gzip, zlib, deflate, brotli and zstd; no xz or lz4 (the user's
   choice, the round 4 map).
3. Decompression stops at 64 MiB by default, `max` changes it,
   `max = false` removes it (the user's choice).
4. zlib 1.3.2 without its `gz*.c` file API (CVE-2026-85091 is there);
   brotli 1.2.0; zstd 1.5.7 without assembly.
5. luna links one zlib and one zstd, the module's: the host bundle's
   `libz.a` and `libzstd.a` (the same versions) are no longer linked, and
   LLVM's compressed debug sections (`-gz`, LLD's
   `--compress-debug-sections`, `objcopy --decompress-debug-sections`)
   use the module's copies. gen 0, which has no @std, keeps the bundle's.
6. brotli's conformance files are the ones in its repository (pinned
   with the source); the release's larger `testdata.txz` needs xz, which
   the host does not have. The real tools' fixtures cover the rest.
7. A module per format (the user's choice): `require("@std.compress.gzip")`
   carries zlib only, where one module for all would bring the three
   libraries into any binary (about 1.6 MB). With `-O size` a round trip is about 300 KB with
   gzip, zlib or deflate, 680 KB with zstd and 1.1 MB with brotli (its
   dictionary and tables). The parts' static functions have names
   unique across the module's files: `luna build` joins them with
   `ld -r`, which merges sections of the same name (`.text.step`), and one
   part would pull the others in.
8. Security review: an input over 4 GiB reached zlib's 32-bit counter and
   was cut short silently; each C call now takes at most 1 GiB and Lua
   gives it the rest. Each zstd decompressor may reserve up to its 128 MiB
   window of virtual memory (a server with many should mind
   overcommit); levels past 19 need hundreds of MiB to compress.

## Open questions

- None.
