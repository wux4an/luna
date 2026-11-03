---
title: Run other programs
order: 190
---

# Run other programs

[`@std.process`] runs other programs and reads what they print, or starts them and talks to them while they run. Give the program and its arguments as a list. The examples below run `luna` itself, which is always there, so they can run in the tests. Other programs follow the same pattern.

## Run a program and read its output

[`process.run`] runs a program to its end and returns the result. The result has the exit status in `code`, the output in `stdout` and `stderr`, and the `ok` flag, which is `true` for the status `0`:

```lua
local process = require("@std.process")
local env = require("@std.env")

local result = assert(process.run({ env.executable(), "version" }))
result.ok --> true
result.stdout:match("^luna ") --> "luna "
```

A program that ends with another status is not an error for [`process.run`]. Check `ok` or `code`:

```lua
local process = require("@std.process")
local env = require("@std.env")

local result = assert(process.run({ env.executable(), "no-such-command" }))
result.ok --> false
result.code --> 2
```

[`process.output`] is the short form for a program that must succeed. It returns the output, or `nil` with a message and a code when the program fails.

## Set the directory and a time limit

Pass `cwd` to run the program in another directory. Pass `timeout` in seconds, and the program is stopped when the time is over. The result then has `timed_out` set:

```lua no-run
local process = require("@std.process")

local result = assert(process.run({ "make", "-j4" }, { cwd = "build", timeout = 600 }))
if result.timed_out then
  print("the build took longer than 10 minutes")
end
```

## Talk to a running program

[`process.spawn`] starts the program and returns at once. With `stdin = "pipe"` and `stdout = "pipe"`, the program's input and output are pipes that the program can read and write while it runs. Wait for the program with `child:wait`:

```lua no-run
local process = require("@std.process")

local child = assert(process.spawn({ "sort" }, { stdin = "pipe", stdout = "pipe" }))
child:write("pear\napple\n")
child:close_stdin()
for line in child:lines() do print(line) end
child:wait()
```

## What can go wrong

- `not_found`: the program is not on `PATH`. Give its full path, or check the spelling.
- `permission`: the file is not executable. Check its mode with [`fs.stat`].
- A program that waits for input does not end. Give `stdin` a value, or close it, or give a `timeout`.

```lua
local process = require("@std.process")

local result, message, code = process.run({ "no-such-program-xyz" })
result --> nil
code --> "not_found"
```

## See also

- [Run things at the same time](tasks.md): waiting for several programs at once.
- [Read, write and watch files](files.md): the files that a program reads and writes.
