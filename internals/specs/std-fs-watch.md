# Spec: `fs.watch`

Status: **implemented**. Plan and tasks: `tasks/archive/watch/`. Map: [`watch.md`](watch.md) (id `fs-watch`, depends on
`std-fs`).

## Objective

Know when files change, reliably: atomic saves, files deleted and
created again, directories that appear, and bursts of writes all come out
as a short, deduplicated list of what changed, the same with inotify and
with polling.

## API

```lua
local fs = require("@std.fs")

local watcher = assert(fs.watch({"src", "Luna.toml"}, {recursive = true}))
while true do
    local events = assert(watcher:wait())        -- blocks until something changed
    for _, event in ipairs(events) do
        print(event.kind, event.path)             --> modify  src/greet.lua
    end
end
```

| Function / method | Result |
|---|---|
| `fs.watch(paths?, opts?)` | A watcher over `paths` (a string or an array; none is fine, add later) |
| `watcher:add(path, opts?)` | `true`; `opts.recursive` per path |
| `watcher:remove(path)` | `true` (removing a path not watched is fine) |
| `watcher:wait(timeout?)` | The events of one batch, as an array; `{}` when `timeout` (seconds) passes first; without it, blocks until there are events |
| `watcher:events()` | An iterator over events, one at a time, forever (or until closed) |
| `watcher:close()` | `true`; closing twice is fine. A collected watcher closes itself. |
| `watcher.backend` | `"inotify"` or `"poll"` |

Options of `fs.watch`: `recursive` (default for every path, `false`),
`debounce` (seconds a batch waits for quiet, default `0.05`), `poll`
(`true` or an interval in seconds: use polling; default interval
`0.25`).

### Events

```lua
{path = "src/greet.lua", kind = "modify"}   -- "create" | "modify" | "remove"
```

- **Watching a file**: events for that path only. It may not exist yet
  (its directory must): its creation is reported.
- **Watching a directory**: events for its direct entries, and `remove`
  for the directory itself. With `recursive`, for everything below,
  directories created later included (files created inside a new
  directory before it was watched are reported too).
- `path` is the watched path joined with the entry's relative path
  (`path.join`), so it looks like what the caller passed.
- **One event per path per batch, from the states before and after**:
  existed and still exists → `modify` (an atomic save — write a temporary,
  rename it over — is a `modify`); did not exist and does → `create`;
  existed and does not → `remove`; neither → nothing. Events are sorted
  by path.
- A batch ends when nothing changed for `debounce` seconds (at most 1 s
  after its first change, so a constant stream of writes still yields).

### Errors

- `fs.watch`/`add`: the path's directory must exist (`not_found`,
  `not_dir`, `permission` as `fs.stat` reports them).
- A watched directory that disappears produces its `remove` events and
  stops being watched (re-`add` it to watch it again).
- `wait` returns `nil, message, code` only if the backend itself fails.

## Technical design

- **inotify** (`src/std/fs/native.c`: `inotify_init1`,
  `inotify_add_watch`, reading events): watches are put on
  **directories** only — the directory of each watched file, each watched
  directory and, with `recursive`, every directory below — with
  `IN_CREATE | IN_DELETE | IN_MOVED_FROM | IN_MOVED_TO | IN_CLOSE_WRITE |
  IN_MODIFY | IN_ATTRIB | IN_DELETE_SELF | IN_MOVE_SELF`, and names are
  filtered in Lua. A watch on a file would be lost when an editor replaces
  its inode; one on its directory is not.
- **Before/after states**: the watcher keeps a snapshot (`lstat`: type,
  size, mtime, inode) of every watched path and of the entries of watched
  directories, and **rescans everything it watches** on each wake-up: the
  backend only says *something may have changed* (inotify: an event
  arrived; polling: the interval passed). Both backends therefore report
  exactly the same events, and an inotify overflow needs no special case.
  For what luna watches (the files a program loaded) a rescan costs
  microseconds.
- **Polling**: the same snapshots, rebuilt every interval; used when
  asked or when inotify is unavailable (`EMFILE`, `ENOSPC` from the watch
  limits, `ENOSYS`).
- The bookkeeping (paths, snapshots, batching) is Lua in `fs.lua`; the
  core only exposes the inotify calls and a `poll(2)` on its descriptor
  with a timeout.

## Testing strategy

`tests/std/fs_test.lua`, for each backend (`poll = 0.02` and the
default): create, modify, remove of a watched file; a file watched before
it exists; an atomic save (write `.x.tmp`, rename over) is one `modify`;
remove + create of the same path in one batch is a `modify`; a burst of
writes is one event; a directory's entries; `recursive` with a new
subdirectory and a file created in it; `remove` of a watched directory;
`add`/`remove`/`close`; `wait` with a timeout and nothing changed; the
backend name. The same file runs as a binary under qemu.

## Success criteria

1. The same events for the same changes with inotify and with polling.
2. Atomic saves and bursts yield exactly one `modify`.
3. No event is lost when a directory is created and filled quickly.

## Decisions

1. Directory watches plus snapshots, not file watches: correct for
   atomic saves, and the same model for both backends.
2. Batches are reduced to one event per path from the before and after
   states, so callers never see `remove`+`create` for a save.

### Taken during implementation

3. **A directory is only created or removed, never modified**: its mtime
   changes with its entries, and with polling that would report the
   directory when a file inside it changes, which inotify on the parent
   would not. Its entries are watched (or not) on their own.
4. The core gets two small primitives (`clock`, `pause`) instead of
   requiring `@std.time`, so a program using `fs` does not link `time`.
5. A change with the same size within the same mtime (nanoseconds) is not
   seen by the snapshot; inotify cannot help it either, since events are
   only a wake-up.
6. The inotify watches follow every rescan (`_sync`): new subdirectories
   of a recursive watch are added during a batch, so a directory created
   and filled quickly loses nothing (the rescan lists it anyway).
7. If adding a watch fails for any reason other than the path being gone
   (`ENOSPC`/`EMFILE` from the watch limits), the watcher switches to
   polling on the spot and `backend` says so. That path is not covered by
   a test: the limits cannot be reached without changing the system.
8. **`add` and `remove` keep pending changes**: they rebuild what is
   watched but keep the recorded state of every path still covered,
   removed ones included, so a change made between two `wait`s is
   reported even if `add` runs in between (found by `luna test --watch`,
   which adds traced files while tests edit them).
