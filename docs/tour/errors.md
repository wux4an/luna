---
title: Errors
order: 50
---

# Errors

`error` stops the program with a value. Most often the value is a message. `pcall` runs a function and catches an error, so the program goes on:

```lua
local ok, err = pcall(error, "disk full", 0)
ok --> false
err --> "disk full"
```

The second argument of `error` says where the message points. `0` adds no position, as above. `1`, the default, adds the file and line where `error` was called. `2` names the caller. The value can be any Lua value, not only a string:

```lua
local ok, e = pcall(error, {code = 404})
ok --> false
e.code --> 404
```

`xpcall` takes a handler instead. The handler runs when the error happens, and its result becomes the error value. In Lua 5.1, `xpcall` passes no extra arguments to the function, so wrap the call in a function:

```lua
local ok, msg = xpcall(function() error("boom", 0) end, function(e) return "handled: " .. e end)
ok --> false
msg --> "handled: boom"
```

## Checking a value with assert

`assert(value, message)` returns `value` when it is true. Otherwise it raises `message`. Use it when a failure should stop the program:

```lua
assert(tonumber("42")) --> 42
assert(tonumber("x"), "not a number") --> error: not a number
```

## Expected failures return a code

Functions that can fail for a normal reason do not raise. They return `nil`, a message and a stable code. luna calls this the error convention, and every [`@std`](../std/index.md) module follows it. The code tells your program what to do, and the message is for people:

```lua
local fs = require("@std.fs")

local text, err, code = fs.read("does-not-exist.txt")
text --> nil
code --> "not_found"
err:match("^[^:]+") --> "fs.read"
```

When you do not want to handle the case, `assert` turns the failure into an error:

```lua
local fs = require("@std.fs")
assert(fs.read("does-not-exist.txt")) --> error: fs.read: does-not-exist.txt
```

A wrong argument, such as a number where a path belongs, is a bug in your code. The function raises an error for that. [The standard library](../concepts/std.md) explains the convention in full.

Next: [Modules and require](modules.md).
