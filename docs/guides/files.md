---
title: Read, write and watch files
order: 120
---

# Read, write and watch files

[`@std.fs`] reads and writes files, lists directories and watches changes. [`@std.path`] builds and splits the paths that it uses. Every function that can fail returns `nil`, a message and a code, so check the result before you use it.

## Read a file

[`fs.read`] returns the whole file as a string. Check the first result, which is `nil` on a failure:

```lua
local fs = require("@std.fs")
assert(fs.write("notes.txt", "buy milk\n"))

local text, err, code = fs.read("notes.txt")
text --> "buy milk\n"
```

A missing file gives `nil`, a message and the code `not_found`:

```lua
local fs = require("@std.fs")

local text, err, code = fs.read("missing.txt")
text --> nil
code --> "not_found"
```

## Write and append

[`fs.write`] creates the file or replaces its contents. [`fs.append`] adds to the end. With `parents = true`, `fs.write` creates the missing directories above the file:

```lua
local fs = require("@std.fs")
assert(fs.write("logs/app.log", "started\n", { parents = true }))
assert(fs.append("logs/app.log", "stopped\n"))
fs.read("logs/app.log") --> "started\nstopped\n"
```

With `atomic = true`, `fs.write` writes a temporary file and renames it over the target. A reader then sees the old text or the changed text, never a part of each.

## Read a file line by line

[`fs.lines`] returns an iterator over the lines, without their line breaks. A last line without a line break is included:

```lua
local fs = require("@std.fs")
assert(fs.write("todo.txt", "write docs\nship it\n"))

local count = 0
for line in fs.lines("todo.txt") do
  count = count + 1
end
count --> 2
```

## List a directory

[`fs.list`] returns the names in a directory, sorted. [`fs.walk`] returns every entry below a directory, depth first, and [`fs.glob`] returns the paths that match a pattern:

```lua
local fs = require("@std.fs")
assert(fs.write("site/index.html", "<h1>Hi</h1>", { parents = true }))
assert(fs.write("site/about.html", "<h1>About</h1>"))

fs.list("site") --> {"about.html", "index.html"}
```

## Check a path

[`fs.exists`] tells whether a path exists. [`fs.is_file`] and [`fs.is_dir`] tell what it is. [`fs.stat`] returns the size in bytes, the modification time and the type of a path:

```lua
local fs = require("@std.fs")
assert(fs.write("data.bin", "12345"))

fs.exists("data.bin") --> true
fs.is_dir("data.bin") --> false
fs.stat("data.bin").size --> 5
```

## Build paths

[`path.join`] joins its parts with `/` and cleans the result. [`path.basename`], [`path.dirname`] and [`path.ext`] split a path:

```lua
local path = require("@std.path")

path.join("src", "lib/", "../main.lua") --> "src/main.lua"
path.basename("src/main.lua") --> "main.lua"
path.ext("src/main.lua") --> ".lua"
```

## Use a temporary directory

[`fs.temp_dir`] creates a directory that only this user can read. Remove it with [`fs.remove`] and `recursive = true` when the work ends:

```lua
local fs = require("@std.fs")
local dir = assert(fs.temp_dir({ prefix = "work-" }))
assert(fs.write(dir .. "/scratch.txt", "temporary"))
assert(fs.remove(dir, { recursive = true }))
fs.exists(dir) --> false
```

## Watch for changes

[`fs.watch`] reports the files and directories that change. Its `events` iterator waits for the next batch of changes, so the loop below runs until the program stops:

```lua no-run
local fs = require("@std.fs")
local watcher = assert(fs.watch({ "src", "Luna.toml" }, { recursive = true }))
for event in watcher:events() do
  print(event.kind, event.path)
end
```

Each event has a `kind` of `create`, `modify` or `remove`, and the `path` that changed. An atomic save is a `modify`.

## What can go wrong

- `not_found`: the path does not exist. Check the path before you read it.
- `permission`: the program may not read or write the path. Check the permissions with [`fs.stat`].
- `exists`: [`fs.mkdir`] found a path that already exists. Use `parents = true` to skip existing directories.

## See also

- [Read configuration files](settings.md): the formats of configuration files.
- [Restart on every save](watch.md): how `luna run --watch` uses the same watcher.
