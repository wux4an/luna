# Spec: `@std.archive`

Status: **done** (2026-10-13), after two adversarial reviews (decisions
9 and 12). Plan and tasks: `tasks/archive/std-archive/`. Decided with the user: tar and zip with
the common methods (tar plain, gzip or zstd; zip store and deflate,
zip64), a high-level API and a streaming one, strict protections on
extraction by default, tar also over streams. Round 4 (map:
tasks/archive/std-maps/std-4-network.md, id `std-archive`, over `std-compress` and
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
  No new third-party C. @std.compress gains one internal method,
  `stream:_step`, a single bounded call into its core (decision 10).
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

-- The common case. Paths only: the format comes from the content
-- (reading) or the extension (writing): .tar, .tar.gz/.tgz,
-- .tar.zst/.tzst, .zip
local report = assert(archive.extract("release.tar.gz", "out"))
print(report.entries, report.bytes, #report.skipped)
assert(archive.extract("site.zip", "public", {strip = 1, overwrite = true}))
assert(archive.create("backup.tar.zst", {"src", "Luna.toml"}))
assert(archive.create("dist.zip", {"build"}, {base = "build", mtime = 0}))
for _, e in ipairs(assert(archive.list("pkg.zip"))) do print(e.name, e.size) end

-- Reading entry by entry
local r = assert(archive.open("pkg.zip"))          -- a path
for entry in r:entries() do              -- in a task: while r:next() …
    if entry.name == "README.md" then print(assert(entry:read_all())) end
end
r:close()

local tar = require("@std.archive.tar")
local r = assert(tar.reader(res))        -- data: a string, or any object with read(n) (an HTTP body)
local entry = r:next()                   -- the next entry, nil at the end, or nil, message, code
local piece = entry:read(65536)          -- a piece of its data, nil at its end, or nil, message, code

local zip = require("@std.archive.zip")
local zr = assert(zip.reader(data))      -- zip: a string (or zip.open(path)); random access
local manifest = assert(assert(zr:find("META-INF/MANIFEST.MF")):read_all())

-- Writing entry by entry: a path, any object with write(data), or memory
local w = assert(archive.writer("out.tar.gz"))
w:add("hello.txt", "Hello\n", {mode = "644", mtime = 0})
w:add("big.iso", assert(fs.open("big.iso")), {size = 734003200})  -- a reader (tar needs its size)
w:add_file("docs/README.md", "README.md")        -- from disk: data, mode, mtime
w:add_dir("empty/")
w:add_symlink("latest", "v1.2.0")
assert(w:finish())

local z = zip.writer()                   -- memory: finish() returns the bytes
z:add("report.csv", csv)
c:set_header("content-type", "application/zip")
c:send(assert(z:finish()))
```

`@std.archive.tar` and `@std.archive.zip` each have `open(path)`,
`reader(data)`, `writer(target)`, `extract(path, dir)`, `create(path,
paths)` and `list(path)` of their own format; `@std.archive`'s
`open`, `extract`, `list` pick the format from the content, `writer` and
`create` from the extension (or `format`). A high-level function or
`open` takes a path, never an archive's bytes: data goes to a format's
`reader` (decision 11).

### Entries

| Field | Meaning |
|---|---|
| `name` | the path inside the archive, `/`-separated, as stored (a directory's ends with `/`) |
| `kind` | `"file"`, `"dir"`, `"symlink"`, `"hardlink"` (tar) or `"other"` (devices, FIFOs) |
| `size` | the data's size in bytes (0 for everything but files) |
| `mode` | the permission bits, as @std.fs: `"644"` |
| `mtime` | seconds since the epoch (UTC), an integer |
| `link` | a link's target |

`entry:read(n)` returns up to `n` bytes of its data, `nil` at its end, or
`nil, message, code`; `entry:read_all(opts?)` the whole data, at most
`max` bytes (64 MiB by default, `false` for no limit; an entry declaring
more is `"too_long"` before anything is read). A tar entry can be read
only before the reader moves to the next one (reading it later raises); a
zip entry at any time. A zip entry's data is checked against its
declared size and CRC-32: different is `"invalid"`.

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
| `strip` | extract | 0 | leading components removed from each normalized name |
| `overwrite` | extract | `false` | replace files that existed before the run (never through a link) |
| `links` | extract | `"inside"` | `"inside"`: links must stay in the destination; `"any"`: any target (a root file system); `false`: skip links |
| `skip_unsafe` | extract | `false` | skip refused entries (listed in the report) instead of stopping |
| `max` | readers, extract | 1 GiB | bytes of entry data a reader may go through (read or skipped) and extraction may write; `false`: no limit |
| `entries` | readers, extract | 100 000 | headers a reader may read (meta headers count); `false`: no limit |

Errors: `nil, message, code`: `"invalid"` (a damaged header, a wrong
checksum or CRC, a zip whose local header disagrees with its directory,
overlapping zip entries, duplicate zip names), `"truncated"` (the data
ends inside an entry or before a tar's end blocks), `"too_long"` (past
`max` or `entries`), `"unsafe"` (extraction refused an entry, below),
`"unsupported"` (an encrypted zip entry, another zip method, a
multi-disk zip, GNU sparse files, bzip2 or xz, a number past 2^53), and
@std.fs's codes for the disk (`"exists"`…). Wrong arguments (an unknown
option, an unknown format, a writer's name that is absolute, has a `..`
component or a NUL) raise. `r:entries()` yields an entry carrying `err`
and `code` when the archive fails in the middle, then ends. Names in
messages are quoted with `%q`, so control characters never reach a
terminal raw.

## Behavior

### Extraction is fail-closed

Names are first **normalized**: `\` becomes `/` in zip entries made by
DOS or NTFS ("made by" 0 or 10; elsewhere `\` is a name character), empty
and `.` components are dropped, then `strip` drops leading components.
An entry left with no name (`./`, the top directory under `strip`) is
skipped. `filter` sees the entry with its normalized name, and the checks
below still apply to what it lets through.

An entry is refused with `"unsafe"` (extraction stops, or with
`skip_unsafe` the entry is skipped and reported) when:

- its normalized name is absolute, has a `..` component or a NUL;
- the real path of its parent leaves the destination, checked before
  every entry, and a link already on disk on its way is checked before
  anything is made through it (a directory on disk that is a link out);
- it is a symlink (with `links = "inside"`) whose target has a NUL, is absolute, or
  leaves the destination when joined to the link's directory and
  normalized as text, or has a `..` right after a component that is a
  symlink (in the archive, in any order, or on disk): the one way a
  textual check can be fooled (`p -> .` then `p/l -> ../etc`);
- it is a hard link (tar) whose target, normalized and stripped as names
  are, is not a regular file this run extracted (checked with `lstat`:
  still a regular file). A target that `strip` or `filter` left out
  skips the link.

**Links come last**: symlinks are created after every file and
directory, in archive order (their targets held until then, at most 64
MiB in all: `"too_long"`), each checked then against the whole
archive's set of links; a later entry of the same name replaces a link; while extraction runs, a link's name is held by
nothing, so an entry going through it fails (`"not_dir"` or creates a
real directory, never following a link). Hard links are made when met.

Files are written to a temporary created exclusively next to their
place (named `.archive-<random>`, so long names still fit), given their mode and time, checked (zip: size and CRC-32; tar:
size), then renamed over the name: a failed entry leaves no file, and the
rename replaces a link instead of writing through it. An entry declaring
more than what is left of `max` is `"too_long"` before anything is
written. A name that existed **before the run** is `"exists"` unless
`overwrite` (a directory there is never removed: a file over it is
`"exists"`); a name written **earlier in the run** is replaced (later
entries win, as tar appends).

Modes keep the permission bits only, without setuid, setgid or sticky,
and without write for group and others (`& 0755`); ownership is never
set. Times are restored for files and created directories. Directories
are created `700` and get their mode and time at the end, deepest first
(read-only directories still receive their children); an existing
directory keeps its own. Devices and FIFOs (`"other"`) are skipped and
listed in the report.

`extract` returns a report: `{entries = n, bytes = n, skipped =
{{name = …, reason = …}…}}`. It is not a transaction: what was extracted
before a failure stays (decision 6).

The guarantee assumes nothing else writes to the destination during the
run, and a file system that is case-sensitive and does not normalize
names (on others, `README` and `readme` collide, which only fails the
run). Checks are on paths (@std.fs has no directory descriptors).

### Writing

- Names are checked (no absolute name, `..` component or NUL; raise).
- tar: ustar while a name and its link fit (`prefix` + `name`, 155 + 100
  bytes), a pax header otherwise and for sizes past 8 GiB or times
  before 1970 or past 2242; numbers in octal; the pax header's own name
  fixed (`PaxHeaders/<name>`, no PID). Ownership is written as uid/gid 0
  with no user or group names (decision 4). A reader added with `size`
  must give exactly that many bytes (`"invalid"` otherwise). The end is
  two zero blocks, padded to 10240 bytes as POSIX says.
- zip: string data is deflated, or stored when deflate does not make it
  smaller, with its sizes and CRC in the local header; a reader is
  deflated a piece at a time with a data descriptor and a zip64 local
  extra field (sizes unknown when the header goes out), so any size works
  without holding it. Unix modes in the external attributes ("made by"
  Unix), the UTF-8 flag for non-ASCII names that are valid UTF-8
  (Python refuses a whole archive whose flagged name is not), the extended timestamp
  (`0x5455`, the time in UTC) and the DOS time also in UTC (clamped to
  1980–2107; Info-ZIP and Python read the DOS time as local time); zip64
  records when a size, an offset or the entry count needs them.
- `create` walks directories in byte order of names and writes nothing
  but what the options say: with `mtime`, the same tree gives the same
  bytes on every target (modes are as on disk). It skips its own output
  (by device and inode, however its path is spelled) and the walk's
  FIFOs, sockets and devices (never opening them); a path
  outside `base` raises; a file whose size changes while read fails
  (`"invalid"`). The output is written to a temporary next to it and
  renamed: a failed `create` leaves no partial archive.

### Reading

- Numbers are parsed by hand from the digits the formats define (octal,
  decimal for pax): no `tonumber`, so nothing like `nan`, `0x10` or
  `-1` gets in; a value past 2^53 is `"unsupported"`.
- tar: a header's checksum must match (unsigned or signed sums); the
  ustar `prefix` joins the name only with POSIX's magic (`ustar\0` `00`),
  never GNU's (`ustar  \0`, whose prefix area holds times). Records:
  pax `x` (`path`, `linkpath`, `size`, `mtime`) apply to the next entry,
  `g` only `mtime` (never names), GNU `L`/`K` set the next name and link;
  when both, pax wins. A pax record's length must cover its own header
  and stay within the data; a pax set is at most 1 MiB, a name 64 KiB.
  `GNU.sparse.*` keys or type `S` are `"unsupported"`. Types: `0`, `\0`,
  `7` and unknown ones are files (a v7 file whose name ends in `/` is a
  directory), `1` hard link, `2` symlink, `5` directory, `3`, `4`, `6`
  other, `V` (a label) skipped, `D` a directory (its listing skipped),
  `M` and `N` `"unsupported"`. A negative size is `"invalid"`; pax and
  long-name data count toward `max`. The size that decides how much data
  follows is the pax `size` if any, else the header's, for every type
  (data of a non-file entry is skipped). Meta headers left with no entry
  after them are `"invalid"`. The archive ends at a zero block; data that
  ends before one is `"truncated"`. A compressed tar's stream is
  decompressed to its own end after the archive's (counted in `max`), so
  a damaged trailer or data after the stream is an error.
- zip: the end record is the last candidate within the last 64 KiB + 22
  bytes whose comment ends at the end of the data and whose central
  directory checks out; zip64's when present. Offsets are adjusted for
  data before the archive (a stub), as Info-ZIP does. The directory's
  size must fit in the data and in `entries × 46` bytes at least; entries
  are counted as read. Local headers are checked against the directory
  when the reader opens (name byte for byte, method, flags, and CRC and
  sizes unless a data descriptor follows); entries whose data ranges
  overlap, or run into the directory, are `"invalid"`; so are duplicate
  names. The zip64 extra holds only the fields that are `0xFFFFFFFF`, in
  APPNOTE's order. Flags 0 (encryption), 5, 6 and 13 and other methods
  are `"unsupported"`. A directory is a name ending in `/` (or Unix
  S_IFDIR, read only when "made by" Unix); a symlink is S_IFLNK made by
  Unix, its target its data (at most 4096 bytes, CRC checked). Bytes
  after the end of a deflate stream within the compressed size are
  `"invalid"`. Info-ZIP's Unicode path field (`0x7075`) is ignored: names
  are the header's bytes. At most 3 end records are tried, from the end
  (each may parse a whole directory). A symlink's target is read when
  `entry.link` is first asked for (opening a reader reads no data); one
  with a NUL is `"invalid"`.
- Readers never raise for what the archive holds, and every loop moves
  forward or ends: damaged or truncated data is an error, never a hang.
- Memory stays bounded: data moves in pieces of at most 64 KiB (a
  decompressor is driven one bounded step at a time, so a small input
  never expands at once), and the only things held whole are a zip's
  central directory (bounded by `entries`) and one header.
- Format detection: a tar if the first block is a valid tar header (or
  the data starts with gzip's or zstd's magic), else a zip if an end
  record is found; bzip2 (`BZh`) and xz are `"unsupported"`.

## Commands

```
xmake                                   # builds luna (nothing to fetch)
sh tests/run.sh std:archive             # the tests, also as a binary
sh tests/run.sh cross:archive           # as arm64 and rv64 binaries under qemu
sh tests/std/archive_data/make.sh       # regenerates the fixtures (GNU tar, bsdtar, Info-ZIP, Python; in Alpine, by hand)
sh tests/std/archive_data/interop/interop.sh   # the real tools read what luna writes (in a container)
```

## Project structure

```
src/std/archive/archive.lua   @std.archive: format detection, extract, create, list, open, writer
src/std/archive/tar.lua       @std.archive.tar: tar reader and writer, over a stream
src/std/archive/zip.lua       @std.archive.zip: zip reader and writer
src/std/archive/internal/extract.lua  @std.archive.internal.extract: the safe extraction both formats share
src/std/archive/internal/source.lua   @std.archive.internal.source: buffered input, decompression in bounded steps, numbers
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
---Extracts the archive at `path` into `dir`: a report, or nil, message, code.
---@param path string
---@param dir string
---@param opts? std.archive.extract_options
---@return std.archive.report|nil report
---@return string? message
---@return string? code
function archive.extract(path, dir, opts)
```

## Testing strategy

`tests/std/archive_test.lua`:

- Round trips of both formats (and tar's three compressions): empty
  archives, empty files, large entries (several MiB, read in pieces of
  odd sizes), long and non-ASCII names, directories, symlinks, hard
  links, modes and times; in memory, to a file, to a stream.
- Fixtures made by the real tools (GNU tar in each format: v7, ustar,
  pax, GNU long names, base-256; bsdtar; Info-ZIP zip with deflate,
  store, zip64, data descriptors, extended timestamps, a stub before it
  with and without adjusted offsets; Python's zip) read to the entries of
  `manifest.json`; the tools read what luna writes (interop.sh).
- Every hostile case is refused before it writes anything outside: the
  fixtures (`..`, absolute names, links out, through links, chains, a
  hard link to /etc/passwd, setuid, devices), and built in the test: `p
  -> .` then `p/l -> ../etc`, `q -> p/..` before `p -> .`, a hard link to
  a symlink, a directory entry over a link out, a file over a dangling
  link with `overwrite`; a bomb stopped at `max` before writing (its
  declared size) and at reading; too many entries and endless meta
  headers.
- `strip` on release-style archives, `./` entries, duplicates, read-only
  directories with children, `skip_unsafe` and the report, `links`.
- Every error and its code: damaged checksums and CRCs, truncated at
  every position of a small archive (each one an error, none a raise or a
  hang), pax numbers like `nan`, `0x10`, `-1`, a zero-length pax record,
  a zip whose local header disagrees with its directory, overlapping
  entries, a fake end record in the comment, an encrypted entry, other
  methods, bzip2/xz.
- Reproducible output (`create` with `mtime` twice, at two paths).
- Runs as a binary on the three targets.

## Boundaries

- Always: extraction fail-closed with limits on by default; damaged or
  truncated data is an error; output written whole or not at all
  (`create`, each extracted file).
- Ask first: zip encryption (reading or writing), more zip methods
  (zstd, bzip2, LZMA), xz or bzip2 tars, sparse files, ownership on
  extraction, directory-descriptor operations in @std.fs.
- Never: writing outside the destination, following a link out of it,
  or setting setuid bits; a limit off by default.

## Success criteria

1. Both formats round-trip, and luna and the real tools read each
   other's archives (GNU tar, bsdtar, Info-ZIP, Python's zipfile).
2. No archive can make extraction write outside the destination, follow
   a link out of it, or write more than `max`; no input makes a reader
   raise, hang, or hold more than its bounds.
3. `create` with `mtime` is reproducible across paths and targets.

## Decisions

1. Formats: tar (plain, gzip, zstd) and zip (store, deflate, zip64);
   no zip encryption (the user's choice).
2. A high-level API (`extract`, `create`, `list`) and readers and
   writers of entries (the user's choice).
3. Strict protections on extraction by default, each relaxed by an
   option (`overwrite`, `links`, `skip_unsafe`, `max`, `entries`) (the
   user's choice). Names that are absolute or have `..` are never
   written: a program wanting them reads the entries itself.
4. Ownership is neither kept nor restored: archives carry uid/gid 0 and
   no names, extraction never changes owners. Packaging and backups
   wanting more ask for it later.
5. tar reads from and writes to any object with `read(n)`/`write(data)`
   (a @std.net connection, an HTTP body). A zip reader needs random
   access and takes a path or a string; a zip writer streams to any
   object with `write` (data descriptors) (the user's choice).
6. Extraction is not a transaction: undoing would need a temporary tree
   on the same file system, and a refusal happens before the refused
   entry writes anything; each file is whole or absent.
7. A module per format, as @std.compress (decision 7 there): a zip-only
   program carries zlib alone.
8. Two new error codes (the user's approval, as the conventions ask):
   `"unsafe"`, an entry extraction refuses, so a program tells a hostile
   archive from a damaged one (`"invalid"`); `"unsupported"`, a valid
   archive using what the module does not implement. `"truncated"` and
   `"too_long"` (already @std.compress's) join the conventions' table.
9. An adversarial review of the first draft found two escapes (a link
   textually inside that resolves outside through another link; a hard
   link to a symlink) and gaps in limits, number parsing, tar and zip
   corner cases, `strip`, metadata calls that follow links, and the zip
   writer over a stream. This version answers each: links last and the
   `..`-after-a-link rule, hard links only to regular files of the run,
   normalization before `strip`, files through exclusive temporaries,
   `max` for readers, numbers parsed by hand, the format rules above.
10. A decompressor is driven through `stream:_step` (internal to @std,
    added to @std.compress): one call into the core, at most 64 KiB out.
    A write of a 64 KiB zstd piece may otherwise expand to gigabytes at
    once.
11. High-level functions take paths only: a string that could be either
    a path or an archive's bytes lets whoever sent the bytes name a local
    file.

12. A second adversarial review, of the code, found a zip link target
    with a NUL that C cut to `..`, directories made through a link on
    disk before its check, negative tar sizes (a hang, `max` bypassed),
    end-record candidates costing an hour of CPU, link targets held in
    memory at open, temporaries too long for long names, `create`
    holding its own temporary under another spelling or leaving one when
    a writer raised, the UTF-8 flag on invalid names, and smaller gaps.
    Each has a test in `tests/std/archive_test.lua` ("review") that
    failed before its fix.

## Open questions

- None.
