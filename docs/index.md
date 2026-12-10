---
title: luna
order: 0
---

# luna

Luna is a Lua 5.1 runtime and toolchain in one static executable. `luna run` runs a Lua script. `luna build` turns the same script into a standalone binary, with no runtime or shared library to install.

```lua no-run
local server = require("@std.http.server")

local app = server.app()
app:get("/", function(c) return c:text("Hello from one file") end)
app:get("/hello/:name", function(c) return c:json({hello = c:param("name")}) end)
assert(app:listen(":8080"))
```

Build the script into one file, then run that file on any x86_64 Linux machine:

```sh
luna build hello.lua -o hello
./hello
```

Ask the server for a greeting from another terminal:

```sh
curl localhost:8080/hello/Ada
```

```text
{"hello":"Ada"}
```

The binary holds the Lua VM and only the standard modules that the program uses. The `luna` executable also holds a C and C++ compiler, so `luna cc` and `luna c++` build those programs too.

## Four ways in

- **First time with Lua?** Read [Start here](start/index.md), then [A tour of Lua](tour/index.md).
- **Know Lua?** Read [Concepts](concepts/index.md), then [Build a real program](projects/index.md).
- **Need an answer now?** Look in the [How-to guides](guides/index.md), the [cookbook](cookbook/index.md) or the [standard library](std/index.md).
- **Evaluating luna?** Read [luna and other tools](help/compare.md). It says when luna is the wrong choice.

## Status

Luna is in beta. The features listed as done work and have tests, but expect breaking changes. The current release is Lucero (0.2.0): [install it or build luna from source](start/install.md).

Luna runs on x86_64 Linux. It builds programs for `linux/amd64`, `linux/arm64` and `linux/rv64`. Windows (`windows/amd64`) and macOS (`macos/arm64`, `macos/amd64`) programs are built too, with fewer `@std` modules for now (see [Targets](reference/targets.md)). WebAssembly is planned.

## For AI agents

[`llms.txt`](llms.txt) lists every page of this site as Markdown. [`llms-full.txt`](llms-full.txt) holds the whole API reference in one file.
