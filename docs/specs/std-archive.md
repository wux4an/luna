# Spec: `@std.archive`

Status: **approved** (2026-10-13). Decided with the user: tar and zip with
the common methods (tar plain, gzip or zstd; zip store and deflate,
zip64), a high-level API and a streaming one, strict protections on
extraction by default, tar also over streams. Round 4 (map:
tasks/std-4-network.md, id `std-archive`, over `std-compress` and
`std-fs`).

## Objective

Read and write the archives that packages, releases and backups use, in
Lua over @std.compress, @std.hash and @std.fs: unpack a release, pack a
directory, look inside an archive without unpacking it, or build one on
the fly for an HTTP response. An archive from elsewhere is hostile input:
it can never write outside the destination, follow a link out of it,
fill the disk, or make the reader raise or hang.

## Tech stack

- Lua only (the map's `L`): tar and zip are framing around data that
  @std.compress (gzip, zstd, raw deflate) and @std.hash (CRC-32) handle.
  No new third-party C.
- Formats, from their references:
  - tar: POSIX ustar and pax (IEEE Std 1003.1-2024, `pax`'s "ustar
    Interchange Format" and "pax Interchange Format",
    https://pubs.opengroup.org/onlinepubs/9799919799/utilities/pax.html);
    GNU's long names (`L`, `K`) and base-256 numbers read
    (https://www.gnu.org/software/tar/manual/html_node/Standard.html).
  - zip: PKWARE's APPNOTE 6.3.10
    (https://pkware.cachefly.net/webdocs/casestudies/APPNOTE.TXT):
    methods 0 (store) and 8 (deflate), zip64, data descriptors, the UTF-8
    flag (bit 11), Info-ZIP's extended timestamp (extra field `0x5455`)
    and Unix modes in the external attributes.
- A module per format, as @std.compress: `@std.archive.tar` (requires
  `@std.compress.gzip` and `.zstd`) and `@std.archive.zip` (requires
  `.deflate` only); `@std.archive` is the convenience over both
  (`extract`, `create`, `list`, `open`, format detection). A program
  that only reads zips carries zlib alone.

## API

```lua
local archive = require("@std.archive")

-- The common case: the format comes from the content (reading) or the
-- extension (writing): .tar, .tar.gz/.tgz, .tar.zst/.tzst, .zip
assert(archive.extract("release.tar.gz", "out"))
assert(archive.extract("site.zip", "public", {strip = 1, overwrite = true}))
assert(archive.create("backup.tar.zst", {"src", "Luna.toml"}))
assert(archive.create("dist.zip", {"build"}, {base = "build", mtime = 0}))
for _, e in ipairs(assert(archive.list("pkg.zip"))) do print(e.name, e.size) end

-- Reading entry by entry: a path, a string, or (tar) any object with read(n)
local r = assert(archive.open("pkg.zip"))
for entry in r:entries() do              -- in a task: while r:next() …
    if entry.name == "README.md" then print(assert(entry:read_all())) end
end
r:close()

local r = assert(require("@std.archive.tar").reader(res, {compression = "gzip"}))  -- an HTTP body
local entry = r:next()                   -- the next entry, nil at the end, or nil, message, code
local piece = entry:read(65536)          -- a piece of its data, nil at its end

local zr = assert(require("@std.archive.zip").reader(data))   -- zip: random access
local manifest = assert(zr:find("META-INF/MANIFEST.MF")):read_all()

-- Writing entry by entry: a path, any object with write(data), or memory
local w = assert(archive.writer("out.tar.gz"))
w:add("hello.txt", "Hello\n", {mode = "644", mtime = 0})
w:add("big.iso", assert(fs.open("big.iso")), {size = 734003200})  -- a reader (tar needs its size)
w:add_file("docs/README.md", "README.md")        -- from disk: data, mode, mtime
w:add_dir("empty/")
w:add_symlink("latest", "v1.2.0")
assert(w:finish())

local z = require("@std.archive.zip").writer()   -- memory: finish() returns the bytes
z:add("report.csv", csv)
c:set_header("content-type", "application/zip")
c:send(assert(z:finish()))
```

`@std.archive.tar` and `@std.archive.zip` have `reader`, `writer`,
`extract`, `create` and `list` of their own format; `@std.archive`'s pick
the format. Readers detect a tar's compression from its first bytes
(gzip, zstd, none; bzip2 and xz are recognized and refused as
`"unsupported"`).

### Entries

| Field | Meaning |
|---|---|
| `name` | the path inside the archive, `/`-separated, as stored (a directory's ends with `/`) |
| `kind` | `"file"`, `"dir"`, `"symlink"`, `"hardlink"` (tar) or `"other"` (devices, FIFOs) |
| `size` | the data's size in bytes (0 for everything but files) |
| `mode` | the permission bits, as @std.fs: `"644"` |
| `mtime` | seconds since the epoch (UTC) |
| `link` | a link's target |

`entry:read(n)` returns up to `n` bytes of its data and `nil` at its end;
`entry:read_all(opts?)` the whole data, at most `max` bytes (64 MiB by
default, `false` for no limit). A tar entry can be read only before the
reader moves to the next one; a zip entry at any time.

### Options

| Option | Where | Default | Meaning |
|---|---|---|---|
| `format` | writer, create | from the extension | `"tar"`, `"tar.gz"`, `"tar.zst"`, `"zip"` |
| `compression` | tar reader | detected | `"gzip"`, `"zstd"`, `"none"` |
| `level` | writer, create | the compressor's | compression level (zip: deflate's 0–9) |
| `mode`, `mtime` | `add*` | `"644"`/`"755"`, now | an entry's permissions and time |
| `size` | `add` with a reader | — | the data's size; required by tar (its header comes first) |
| `base` | create | `"."` | names are the paths relative to it |
| `mtime` | create | each file's | one time for every entry (reproducible archives) |
| `follow` | create, `add_file` | `false` | store what a symlink points to instead of the link |
| `filter` | extract, create | — | `function(entry or path) → boolean`, what goes in |
| `strip` | extract | 0 | leading path components removed from each name |
| `overwrite` | extract | `false` | replace existing files (never through a link) |
| `max` | extract, `read_all` | 1 GiB / 64 MiB | bytes it may write or return; `false`: no limit |
| `entries` | readers, extract | 100 000 | entries it may read; `false`: no limit |

Errors: `nil, message, code`: `"invalid"` (a damaged header, a wrong
checksum or CRC, a zip whose local header disagrees with its directory),
`"truncated"` (the data ends inside an entry), `"too_long"` (past `max`
or `entries`), `"unsafe"` (extraction refused an entry, below),
`"unsupported"` (an encrypted zip entry, another zip method, GNU sparse
files, bzip2 or xz), and @std.fs's codes for the disk (`"exists"`…).
Wrong arguments (an unknown option, an unknown format, a name that is
not a string) raise. `r:entries()` yields an entry carrying `err` and
`code` when the archive fails in the middle, then ends.

## Behavior

### Extraction is fail-closed

An entry is refused with `"unsafe"`, and extraction stops there, when:

- its name, after `strip`, is absolute, has a `..` component, a NUL, or
  is empty (zip names with `\` are read as `/`, as APPNOTE 4.4.17 says
  old tools wrote them);
- a directory on its way (within the destination) is a symlink whose
  real path leaves the destination: checked with the real path of the
  parent before every entry;
- it is a symlink whose target, resolved from its own directory, leaves
  the destination, or an absolute one;
- it is a hard link (tar) to a name that is not an entry already
  extracted in this run.

Devices and FIFOs (`"other"`) are skipped. Modes keep the permission
bits only: never setuid, setgid or sticky; ownership is never set (the
files belong to whoever extracts). An existing file is `"exists"` unless
`overwrite`; with it, the old file or link is removed first, so a link
is never written through. Directories are created as needed (`755`, then
the entry's mode). What was extracted before a failure stays: extraction
is not a transaction (decision 6). Another process changing the
destination during extraction is out of scope.

### Writing

- tar: ustar while a name and its link fit (`prefix` + `name`, 155 + 100
  bytes), a pax header otherwise and for sizes past 8 GiB or times
  before 1970 or past 2242; numbers in octal. Ownership is written as
  uid/gid 0 with no user or group names (decision 4). The end is two
  zero blocks, padded to 10240 bytes as POSIX says.
- zip: deflate, or store when deflate does not make an entry smaller;
  Unix modes in the external attributes ("made by" Unix), the UTF-8 flag
  for non-ASCII names, the DOS time in UTC plus the extended timestamp;
  zip64 records when a size, an offset or the entry count needs them. A
  reader of unknown size is written with a data descriptor.
- `create` walks directories in name order and writes nothing but what
  the options say: with `mtime`, the same tree gives the same bytes on
  every target. The output file is written to a temporary next to it and
  renamed: a failed `create` leaves no partial archive.

### Reading

- tar: headers checked (checksum, octal or base-256 numbers, sizes);
  pax `x` and `g` records (`path`, `linkpath`, `size`, `mtime`) and GNU
  `L`/`K` long names applied; a pax record set is at most 1 MiB and a
  name 64 KiB. The end is two zero blocks or the end of the data at a
  block boundary; the end inside an entry is `"truncated"`.
- zip: the end-of-central-directory record found within the last 64 KiB
  + 22 bytes, zip64's when present; entries from the central directory;
  each local header checked against it when its data is read; CRC-32
  checked at the end of an entry's data (`"invalid"`). Data before the
  first entry (a self-extracting stub) is allowed.
- Readers never raise for what the archive holds, and every loop moves
  forward or ends: damaged or truncated data is an error, never a hang.
- Memory stays bounded: data moves in pieces of at most 64 KiB, and the
  only things held whole are a zip's central directory (bounded by
  `entries`) and one header.

## Commands

```
xmake                                   # builds luna (nothing to fetch)
sh tests/run.sh std:archive             # the tests, also as a binary
sh tests/run.sh cross:archive           # as arm64 and rv64 binaries under qemu
sh tests/std/archive_data/make.sh       # regenerates the fixtures (GNU tar, bsdtar, Info-ZIP, in Alpine; by hand)
sh tests/std/archive_data/interop/interop.sh   # the real tools read what luna writes (in a container)
```

## Project structure

```
src/std/archive/archive.lua   @std.archive: format detection, extract, create, list, open, writer
src/std/archive/tar.lua       @std.archive.tar: tar reader and writer, over a stream
src/std/archive/zip.lua       @std.archive.zip: zip reader and writer
src/std/archive/internal/extract.lua  @std.archive.internal.extract: the safe extraction both formats share
tests/std/archive_test.lua    the tests
tests/std/archive_data/       fixtures made by the real tools (make.sh, committed), interop/
```

## Code style

As the other Lua modules of @std (compress.lua, the HTTP modules): one
local table per module, LuaLS annotations and an example on every public
function, `nil, message, code` with messages
`archive.<function>: <subject>: <reason>`, options checked against a
list of known keys.

```lua
---Extracts `source` (a path or a string) into `dir`.
---@param source string
---@param dir string
---@param opts? std.archive.extract_options
---@return true|nil ok
---@return string? message
---@return string? code
function archive.extract(source, dir, opts)
```

## Testing strategy

`tests/std/archive_test.lua`:

- Round trips of both formats (and tar's three compressions): empty
  archives, empty files, large entries (several MiB, read in pieces of
  odd sizes), long and non-ASCII names, directories, symlinks, hard
  links, modes and times; in memory, to a file, to a stream.
- Fixtures made by the real tools (GNU tar in each format: v7, ustar,
  pax, GNU long names; bsdtar; Info-ZIP zip with deflate, store, zip64,
  data descriptors, a Windows-style name; a zip with a stub before it)
  read to the right entries and bytes; the tools read what luna writes
  (interop.sh).
- Every hostile case is refused before it writes anything outside: a
  name with `..`, an absolute one, a symlink out followed by a file
  through it, a symlink to `/`, a hard link to `/etc/passwd`, a setuid
  file, a device, a file over an existing link with `overwrite`; a bomb
  stopped at `max`; too many entries.
- Every error and its code: damaged checksums and CRCs, truncated at
  every position of a small archive (each one an error, none a raise or a
  hang), a zip whose local header disagrees with its directory, an
  encrypted entry, bzip2/xz.
- Reproducible output (`create` with `mtime` twice, at two paths).
- Runs as a binary on the three targets.

## Boundaries

- Always: extraction fail-closed with limits on by default; damaged or
  truncated data is an error; output written whole or not at all
  (`create`).
- Ask first: zip encryption (reading or writing), more zip methods
  (zstd, bzip2, LZMA), xz or bzip2 tars, sparse files, ownership on
  extraction.
- Never: writing outside the destination, following a link out of it,
  or setting setuid bits; a limit off by default.

## Success criteria

1. Both formats round-trip, and luna and the real tools read each
   other's archives (GNU tar, bsdtar, Info-ZIP, Python's zipfile).
2. No archive can make extraction write outside the destination, follow
   a link out of it, or write more than `max`; no input makes a reader
   raise or hang.
3. `create` with `mtime` is reproducible across paths and targets.

## Decisions

1. Formats: tar (plain, gzip, zstd) and zip (store, deflate, zip64);
   no zip encryption (the user's choice).
2. A high-level API (`extract`, `create`, `list`) and readers and
   writers of entries (the user's choice).
3. Strict protections on extraction by default, each with an option
   (the user's choice).
4. Ownership is neither kept nor restored: archives carry uid/gid 0 and
   no names, extraction never changes owners. Packaging and backups
   wanting more ask for it later.
5. tar reads from and writes to any object with `read(n)`/`write(data)`
   (a @std.net connection, an HTTP body); zip needs random access and
   takes a path or a string (the user's choice).
6. Extraction is not a transaction: undoing would need a temporary tree
   on the same file system, and a refusal happens before the refused
   entry writes anything.
7. A module per format, as @std.compress (decision 7 there): a zip-only
   program carries zlib alone.

8. Two new error codes (the user's approval, as the conventions ask):
   `"unsafe"`, an entry extraction refuses, so a program tells a hostile
   archive from a damaged one (`"invalid"`); `"unsupported"`, a valid
   archive using what the module does not implement.

## Open questions

- None.
