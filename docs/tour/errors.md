---
title: Errors
order: 70
---

# Errors

By the end of this page you can raise and catch errors, attach data to them, and follow luna's convention for expected failures. An error is a call to `error`, and `pcall` is the `try`.

## Raising and catching

`error(value)` unwinds the stack. The value can be any Lua value. `pcall(f, ...)` returns `true` and the results of `f`, or `false` and the error value. An error that nobody catches stops the script: luna prints the message and a traceback, and exits with a non-zero code.

```lua
pcall(error, "disk full", 0) --> false, "disk full"
pcall(function(a, b) return a + b end, 1, 2) --> true, 3
pcall(error, {code = 404}) --> false, {code = 404}
```

## Where the message points

For a string, `error` adds the position of a place in the call stack, chosen by the second argument. Level `1` (the default) is the line that called `error`. Level `2` is the line that called your function, which is right for argument checks. Level `0` adds nothing:

```lua
local function check_port(port)
  if type(port) ~= "number" then error("port must be a number", 2) end
end

local ok, err = pcall(function() check_port("80") end)
err:match(":%d+: (.*)$") --> "port must be a number"
```

## Assert

`assert(value, message)` returns all its arguments when `value` is true. Otherwise it raises `message`, or `"assertion failed!"`:

```lua
assert(tonumber("42")) --> 42
assert(tonumber("x"), "not a number") --> error: not a number
assert(false) --> error: assertion failed!
```

## Handlers and re-raising

`xpcall(f, handler)` calls `handler` at the place of the error, before the stack unwinds. Pass `debug.traceback` to get the stack. In Lua 5.1, `xpcall` passes no arguments to `f`, so wrap the call. To handle an error only in some cases, catch it and raise it again with level `0`:

```lua
local ok, trace = xpcall(function() error("config.toml is missing", 0) end, debug.traceback)
trace:find("stack traceback:", 1, true) ~= nil --> true

local function parse(text)
  local ok, err = pcall(function()
    if text == "" then error("empty input", 0) end
    return text
  end)
  if not ok then error("parse failed: " .. err, 0) end
  return err
end
parse("") --> error: parse failed: empty input
```

## Expected failures return a code

A function that fails for a normal reason, such as a missing file, does not raise. It returns `nil`, a message and a stable code. luna calls this the error convention, and every [`@std`](../std/index.md) module follows it. The code is for your program, and the message is for people:

```lua
local fs = require("@std.fs")

local text, err, code = fs.read("does-not-exist.txt")
text --> nil
code --> "not_found"
err:match("^[^:]+") --> "fs.read"
```

To stop on a failure, wrap the call in `assert`; it takes the message as its second argument:

```lua
local fs = require("@std.fs")
assert(fs.read("does-not-exist.txt")) --> error: fs.read: does-not-exist.txt
```

A wrong argument, such as a number where a path belongs, is a bug in your code, so the function raises. [The standard library](../concepts/std.md) explains the convention in full.

Next: [Modules and require](modules.md).
