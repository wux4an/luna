# Spec: `@std.fs`

Status: **implemented**. Plan and tasks: `tasks/archive/std-system/`. Map: [`std-system.md`](std-system.md) (id `std-fs`,
depends on `std-conventions`, `std-path`).

## Objective

Everything a script does with files and directories, in one module that is
hard to misuse: whole-file reads and writes (atomic when asked), open files
and the standard streams, metadata, listing, walking, globbing, creating,
copying, moving and removing, with the error convention of
[`std-conventions.md`](std-conventions.md).

`@std.fs` **replaces Lua's `io` library** as the recommended API: nothing a
program needs from `io` is missing, and every failure comes with a code.
`io` stays available, unchanged, so existing Lua code keeps working.

## API

```lua
local fs = require("@std.fs")

local text = assert(fs.read("config.toml"))
assert(fs.write("out/report.txt", text, {parents = true, atomic = true}))

for entry in fs.walk("src") do
    if entry.type == "file" and entry.name:match("%.lua$") then
        print(entry.path, entry.size)
    end
end

for _, file in ipairs(assert(fs.glob("tests/**/*_test.lua"))) do
    print(file)
end
```

### Contents

| Function | Result |
|---|---|
| `fs.read(path)` | The whole contents as a string (bytes) |
| `fs.write(path, data, opts?)` | `true`. Creates or truncates. |
| `fs.append(path, data, opts?)` | `true`. Creates if missing. |

`write`/`append` options:

- `parents = true`: create missing parent directories (`777` minus the
  umask, like `mkdir -p`).
- `mode = "600"`: permissions of a **new** file, applied exactly (the
  default is `666` minus the umask). An existing file keeps its mode.
- `atomic = true` (`write` only): write to a temporary file in the same
  directory, flush it to disk (`fsync`), then rename it over `path`:
  readers see the old or the new contents, never a mix, and a crash leaves
  the old file. It keeps an existing file's mode. Not allowed with
  `append` (raises).

### Open files and standard streams

```lua
local log = assert(fs.open("app.log", "a"))
log:write("started at ", os.time(), "\n")
log:close()

for line in assert(fs.lines("data.csv")) do
    print(line)
end

fs.stdout:write("no newline")
local answer = fs.stdin:read_line()
```

| Function | Result |
|---|---|
| `fs.open(path, how?, opts?)` | A file object |
| `fs.lines(path)` | An iterator over the lines of the file (without the line ending; a final line without `\n` is included); the file closes at the end |
| `fs.stdin`, `fs.stdout`, `fs.stderr` | File objects for the standard streams |

`how`:

| `how` | Opens for | If missing | If it exists |
|---|---|---|---|
| `"r"` (default) | reading | `not_found` | — |
| `"w"` | writing | created | truncated |
| `"a"` | appending | created | writes go to the end |
| `"rw"` | reading and writing | `not_found` | kept |
| `"x"` | writing, a new file only | created | `exists` |

`opts`: `mode` (permissions of a created file, as in `write`) and
`parents = true`.

File methods (all failures `nil, message, code`, except as noted):

| Method | Result |
|---|---|
| `f:read(n)` | Up to `n` bytes; `nil` (and no message) at end of file |
| `f:read_line()` | The next line without its ending; `nil` at end of file |
| `f:read_all()` | The rest of the file (`""` at end of file) |
| `f:lines()` | Iterator over the remaining lines (raises on a read error, as iterators of plain values do) |
| `f:write(...)` | `true`; strings and numbers, like `io.write` |
| `f:seek(offset?, whence?)` | The new position; `whence` is `"set"` (default), `"current"` or `"end"` |
| `f:flush()` | `true` |
| `f:sync()` | `true` once the data is on disk (`fsync`) |
| `f:stat()` | Like `fs.stat`, for the open file |
| `f:close()` | `true`; closing twice is fine. The standard streams cannot be closed (`invalid`). |
| `f:is_terminal()` | Whether it is a terminal (`fs.stderr:is_terminal()`) |
| `f.path` | The path it was opened with (`"<stdin>"`… for the streams) |

A file object that is garbage collected is closed. Reading a file opened
only for writing (or the reverse) raises: it is a programming error.

### Metadata

| Function | Result |
|---|---|
| `fs.stat(path)` | A table (below), following symbolic links |
| `fs.lstat(path)` | The same, for a link itself |
| `fs.exists(path)` | `true` if `stat` succeeds (a broken link: `false`); never fails |
| `fs.is_file(path)`, `fs.is_dir(path)` | Booleans, following links; never fail |

```lua
{
    type = "file",      -- "file" | "dir" | "link" | "fifo" | "socket" | "char" | "block"
    size = 1234,        -- bytes
    mode = "644",       -- permission bits, octal string (setuid/setgid/sticky: 4 digits)
    mtime = 1790000000.123456, atime = …, ctime = …,   -- seconds since the epoch
    uid = 1000, gid = 1000, inode = 123, device = 45, links = 1,
}
```

**Modes** are octal strings (`"755"`, `"0644"`, `"4755"`) because Lua 5.1
has no octal literals: `0644` in Lua is the decimal number 644. An integer
is accepted too and used as the raw value (`tonumber("644", 8)`).

### Directories

| Function | Result |
|---|---|
| `fs.list(dir)` | The names in `dir`, sorted bytewise, without `.` and `..` |
| `fs.walk(dir, opts?)` | An iterator over the tree (below) |
| `fs.glob(pattern, opts?)` | The matching paths, sorted |
| `fs.mkdir(path, opts?)` | `true`. `parents = true` creates missing parents and accepts an existing directory (like `mkdir -p`); without it an existing path is `exists`. `mode` is applied exactly to the directories created (default `777` minus the umask). |
| `fs.remove(path, opts?)` | `true`. A file, a link (never its target) or an empty directory. `recursive = true` removes a whole tree and accepts a missing path (like `rm -rf`). |

**`fs.walk(dir, opts)`** yields one entry per file, directory and link
under `dir` (not `dir` itself), depth first, each directory's entries
sorted by name:

```lua
{name = "util.lua", path = "src/lib/util.lua", type = "file", size = 812, depth = 2}
```

- `path` is `dir` joined with the relative path (`path.join`).
- Options: `hidden = false` skips names that start with `.` (default:
  included); `max_depth = n` (1 = only `dir`'s entries); `follow = true`
  descends into linked directories (a cycle is detected and reported
  with code `loop` instead of followed).
- `entry:skip()` on a directory entry, before the next iteration, does not
  descend into it.
- A directory that cannot be read is yielded as an entry with `type`
  `"dir"` plus `err` and `code`; the walk continues with its siblings.
  If `dir` itself cannot be read, the first and only entry carries the
  error.

**`fs.glob(pattern, opts)`**: `pattern` is a path whose components are
glob patterns (`*`, `?`, `[…]`, `\` escapes; `{a,b}` alternatives,
which may span components) plus `**` as a whole component,
matching zero or more directories (not following links); as the last
component, `**` matches everything below (`src/**`). Like shells, `*`, `?` and `**` do not
match names that start with `.` unless the pattern component starts with
`.` (`hidden = true` lifts that). A relative pattern is relative to the
current directory and the results are too. No match is an empty array,
not an error; an invalid pattern is `invalid`. Directories that cannot be
read are skipped only with `ignore_errors = true`; otherwise the first one
is the error.

### Moving and copying

| Function | Result |
|---|---|
| `fs.rename(from, to)` | `true`. Atomic within one file system; across file systems `cross_device` (use `copy` + `remove`). Replaces an existing file `to`. |
| `fs.copy(from, to, opts?)` | `true`. A file; a directory tree with `recursive = true` (links are copied as links). `to` must not exist unless `overwrite = true`. `preserve = true` keeps modes and modification times (modes of new files follow the source's by default, minus the umask). |
| `fs.symlink(target, link)` | `true`. `target` is stored as given. |
| `fs.readlink(link)` | The stored target |
| `fs.link(existing, new)` | `true` (hard link) |
| `fs.chmod(path, mode)` | `true` |
| `fs.touch(path, opts?)` | `true`. Creates an empty file if missing; sets the access and modification times to `opts.mtime` (seconds, default now). |

### Paths on disk

| Function | Result |
|---|---|
| `fs.absolute(path)` | `path` joined to the current directory and normalized (no links resolved; fails only if the current directory cannot be read, e.g. it was deleted) |
| `fs.realpath(path)` | The canonical absolute path: links resolved, must exist |
| `fs.temp_file(opts?)` | The path of a new, empty file with mode `600`, created atomically (`mkstemp`). `dir` (default `$TMPDIR` or `/tmp`), `prefix`, `suffix`. |
| `fs.temp_dir(opts?)` | The path of a new directory with mode `700` (`mkdtemp`); same options |

The current directory itself is `env.cwd()`/`env.chdir()` in
[`@std.env`](std-env.md): it is process state, not a file operation.

## Behavior

- Every function that can fail returns `nil, message, code`; the message
  names the function and the path (`fs.remove: build/: directory not
  empty`). `exists`/`is_file`/`is_dir` never fail.
- Paths are passed to the system as given (no normalization), so relative
  paths are relative to the current directory.
- Refusals that protect the user: `remove("/", {recursive = true})`,
  `remove("")` and `remove` of `.` or `..` with `recursive` are `invalid`;
  `copy` of a directory into itself is `invalid`.
- Nothing follows a symbolic link it is about to delete or overwrite:
  `remove` removes the link, `write` with `atomic` replaces the link with
  a file (like `rename`), plain `write` writes through it (like `open`).
- `list` and `walk` sort bytewise, so the output does not depend on the
  file system.
- Integer values (`size`, `uid`, `inode`) are exact up to 2^53.

## Technical design

- **File objects wrap C `FILE *`**, the same buffered streams `print`
  and `io` use: output written with `fs.stdout` and with `print` or
  `io.write` comes out in program order. (A second, unbuffered layer on
  file descriptors would reorder it.)
- **Mixed module** ([`std-conventions.md`](std-conventions.md)):
  `src/std/fs/native.c` exposes the system calls (open/read/write/fsync,
  stat/lstat, opendir, mkdir, unlink/rmdir, rename, link/symlink/readlink,
  chmod, utimensat, mkstemps/mkdtemp, getcwd, realpath); `fs.lua` builds
  the API (options, `walk`, `glob`, `copy`, recursive `remove`, atomic
  writes) on it.
- `luna.internal`'s file helpers (`stat`, `mkdir_p`, `list`, `realpath`)
  are replaced by `@std.fs`'s core, so `luna build`/`luna test` and user
  programs share one implementation.
- `glob` and `walk` are Lua over the core's `list`/`stat`, plus `match`
  (one component with the shared matcher, `src/std/glob.h`; the
  leading-dot rule unless `hidden`), `glob_check`, `glob_expand` (braces)
  and a bytewise `sort`: the rules of `@std.embed` and `@std.pattern`.

## Testing strategy

`tests/std/fs_test.lua`, each case in its own `fs.temp_dir()`:

- read/write/append round trips (binary data with `\0`, empty files, 1 MB);
- `open` with each `how` (missing and existing file, `x` on an existing
  one); `read`/`read_line`/`read_all`/`lines` including a last line
  without `\n`, `\r\n` kept as data, empty files; `seek`; `sync`;
  closing twice; reading a write-only file raises; `fs.lines` closes the
  file; `fs.stdout` and `print` interleaved keep their order (checked
  through a child process's output);
  `parents`; `mode` on new files only; `atomic` (the result, the mode
  kept, no temporary left behind, a failed atomic write keeps the old
  file).
- `stat`/`lstat` on every type the test can create without extra
  privileges (file, dir, link, `/dev/null` as a character device); modes
  as strings, including setuid and sticky; times.
- `list` order; `walk` order, `hidden`, `max_depth`, `skip`, `follow` with
  a cycle, an unreadable directory (`chmod 000`) yielding an error entry.
- `glob` with `*`, `?`, `[…]`, `**` at the start, middle and end, dot
  files, no match, an invalid pattern.
- `mkdir` with and without `parents`; `remove` of each kind, `recursive`,
  the protective refusals; `rename` over an existing file; `copy` of files
  and trees, `overwrite`, `preserve`, links; `symlink`/`readlink`/`link`;
  `touch`; `temp_file`/`temp_dir` modes.
- Every error case checks the **code**: `not_found`, `exists`,
  `permission`, `is_dir`, `not_dir`, `not_empty`, `invalid`.
- The same file runs as a built binary (x86_64, and aarch64/riscv64 under
  qemu); `luna build`, `luna test` and `@std.embed` keep passing on the
  shared code.

Tests run as a normal user; permission cases are skipped (with a note in
the output) when running as root.

## Boundaries

- **Always:** return errors with their code; sort listings.
- **Ask first:** following links in `remove`/`copy`; any recursive
  operation without an explicit option.
- **Never:** delete through a symbolic link; leave a partial file after a
  failed atomic write.

## Success criteria

1. The whole API works in `luna run` and in binaries on the three targets.
2. Every failure returns its code.
3. `luna.internal` no longer has its own file helpers.

## Decisions

1. `fs` covers everything `io` does (whole files, open files, standard
   streams) with the error codes; `io` remains only for compatibility.
   File objects share C's `FILE *` with `io`/`print`.
2. Modes as octal strings (no octal literals in Lua 5.1).
3. `walk` is an iterator with `entry:skip()`; errors are entries.
4. `**` in `glob` only; `@std.embed` keeps Go's rules (no `**`). A final
   `**` matches files too (what `src/**` is expected to mean); elsewhere
   it matches directories only.
5. `remove` with `recursive` accepts a missing path, like `rm -rf` and
   Go's `RemoveAll`; without it a missing path is `not_found`.

### Taken during implementation

6. **An explicit `mode` is exact; defaults follow the umask** (`666` for
   files, `777` for directories, as `open(2)` and `mkdir(1)` do): asking
   for `"600"` gives `600` whatever the umask.
7. `list` sorts in C with `strcmp`: bytewise whatever the locale (Lua's
   `<` on strings uses `strcoll`).
8. Temporary names are 10 characters from `getentropy`, created
   exclusively (`O_EXCL`, `mkdir`), with any prefix and suffix
   (`mkstemps`/`mkdtemp` cannot put a suffix on a directory).
9. Copied directories get the default mode; `preserve` copies the
   source's mode and modification time after the contents. With
   `overwrite`, an existing directory is merged into.
10. File methods name themselves in messages as `file:<method>`
    (`file:write: out.log: no space left on device`), with the path the
    file was opened with.
11. The file object remembers its last operation and inserts the
    `fflush`/`fseek` C requires between reading and writing the same
    stream (`"rw"`), so callers never hit that undefined behavior.
12. `fs.stderr` is unbuffered and `fs.stdout` is line buffered on a
    terminal and fully buffered otherwise, exactly as C's streams (and
    `print`) are: their relative order in a merged capture is C's.
13. `walk` lists a directory when it yields its entry (so an unreadable
    one carries its error on that entry), and keeps the ids
    (device:inode) of the current directory's ancestors to detect cycles
    when `follow` is on. Its internal state lives in weak tables, never in
    the entries the caller sees.
