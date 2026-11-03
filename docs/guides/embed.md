---
title: Ship files inside the binary
order: 100
---

# Ship files inside the binary

[`@std.embed`] puts files into a binary. A program that `luna build` makes can read a schema, a template or a web page from inside itself, so the binary runs with no other file next to it. This guide embeds one file and a set of files, and reads them.

The examples below need files next to the script. Their blocks do not run in the tests, so they are shown as they are written.

## Embed one file

[`embed.file`] declares one file and returns its contents. Give it a literal path, a string written in the code, so that `luna build` finds the file. With `schema.sql` next to the script:

```lua no-run
local embed = require("@std.embed")

local schema = embed.file("schema.sql")
print(#schema > 0)
```

Under `luna run`, the file is read from the disk when the call runs. In a binary, the file is inside the program, and the disk is not read.

## Embed a set of files

[`embed.files`] declares every file that matches its patterns. It returns a read-only file system with the functions `read`, `list`, `exists` and `size`. The patterns use the rules of [`pattern.match`]. With the files `static/index.html` and `static/style.css` next to the script:

```lua no-run
local embed = require("@std.embed")

local site = embed.files("static/*")
print(site:read("static/index.html"))
print(site:exists("static/missing.html"))
```

## Build a binary with the files

`luna build` finds the calls of `embed.file` and `embed.files` in the program, and it reads the files at build time. A binary that is built this way runs anywhere, even after the directory is removed:

```sh
luna build app.lua -o app
```

The arguments of `embed` must be literal strings. A path that is built at run time, such as `embed.file(dir .. "/x.sql")`, is not found by `luna build`, and the binary fails when the call runs.

## What can go wrong

- A pattern with no matching file is an error. `luna build` reports it, and under `luna run` the call raises an error.
- The lint `embed-unresolved` (`L1052`) reports a call that `luna build` cannot resolve, such as a path that is not a literal. A correctness lint stops the build until you fix the call.
- A file that changes after the build is not in the binary. Build again to embed the changed text.

## See also

- [Make a binary smaller](size.md): what each file adds to the binary.
- [Read, write and watch files](files.md): reading files at run time, from the disk.
