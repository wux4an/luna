---
title: Errors
order: 70
---

# Errors

By the end of this page you can raise and catch errors, attach your own data to them, and follow luna's convention for failures that are expected. Lua has no exceptions as a language feature: an error is a call to `error`, and `pcall` is the `try`.

## Raising an error

`error(value)` stops the current function and unwinds the stack. The value can be any Lua value, but it is usually a string. `pcall(f, ...)` calls `f` in protected mode. It returns `true` and the results of `f`, or `false` and the error value:

```lua
local ok, err = pcall(error, "disk full", 0)
ok --> false
err --> "disk full"

pcall(function(a, b) return a + b end, 1, 2) --> true, 3
```

Lua itself raises errors for wrong operations, with a message that names the problem:

```lua
local config
local ok, err = pcall(function() return config.port end)
ok --> false
err:match("attempt to index upvalue 'config' %(a nil value%)") ~= nil --> true
```

An error that no `pcall` catches stops the script. luna prints the message and a traceback and exits with a non-zero code.

## Where the message points

For a string message, `error` adds the file and line of a place in the call stack, which the second argument chooses. Level `1`, the default, is the line that called `error`. Level `2` is the line that called your function. Use `2` in a function that checks its arguments, so the message points at the caller's mistake. Level `0` adds nothing:

```lua
local function check_port(port)
  if type(port) ~= "number" then
    error("port must be a number", 2)
  end
end

local ok, err = pcall(function() check_port("80") end)
err:match(":%d+: (.*)$") --> "port must be a number"
```

## Checking with assert

`assert(value, message)` returns all its arguments when `value` is true. Otherwise it raises `message`, or `"assertion failed!"` if you give none. Use it to turn a failed check into an error:

```lua
assert(tonumber("42")) --> 42
assert(1 == 1, "never shown") --> true, "never shown"
assert(tonumber("x"), "not a number") --> error: not a number
assert(false) --> error: assertion failed!
```

## Errors that carry data

When the error is a table, the handler can read its fields and decide what to do. `pcall` does not change the value, and Lua adds no position to it:

```lua
local function fetch(id)
  if id > 100 then error({code = 404, message = "no such user"}) end
  return "user " .. id
end

local ok, e = pcall(fetch, 500)
ok --> false
e.code --> 404
type(e) --> "table"
```

Give the table a `__tostring` metamethod, as [Metatables and objects](objects.md) shows, so that `tostring(e)` gives a readable message.

## Handlers and tracebacks

`xpcall(f, handler)` calls `handler` at the place of the error, before the stack unwinds, and returns its result. Pass `debug.traceback` to get the stack in the message. In Lua 5.1, `xpcall` takes no extra arguments for `f`, so wrap the call in a function:

```lua
local function load_config() error("config.toml is missing", 0) end

local ok, trace = xpcall(load_config, debug.traceback)
ok --> false
trace:find("config.toml is missing", 1, true) ~= nil --> true
trace:find("stack traceback:", 1, true) ~= nil --> true

local ok2, msg = xpcall(function() error("boom", 0) end, function(e) return "handled: " .. e end)
msg --> "handled: boom"
```

## Raising an error again

To handle an error only in some cases, catch it with `pcall` and raise it again. Pass level `0` so the message does not get a second position:

```lua
local function parse(text)
  local ok, err = pcall(function()
    if text == "" then error("empty input", 0) end
    return text
  end)
  if not ok then error("parse failed: " .. err, 0) end
  return err
end

parse("ada") --> "ada"
parse("") --> error: parse failed: empty input
```

## Expected failures return a code

Functions that fail for a normal reason, such as a missing file, do not raise. They return `nil`, a message and a stable code. luna calls this the error convention, and every [`@std`](../std/index.md) module follows it. The code tells your program what to do, and the message is for people:

```lua
local fs = require("@std.fs")

local text, err, code = fs.read("does-not-exist.txt")
text --> nil
code --> "not_found"
err:match("^[^:]+") --> "fs.read"
```

When you do not want to handle the case, `assert` turns the failure into an error. It works because `assert` takes the message as its second argument:

```lua
local fs = require("@std.fs")
assert(fs.read("does-not-exist.txt")) --> error: fs.read: does-not-exist.txt
```

A wrong argument, such as a number where a path belongs, is a bug in your code. The function raises an error for that. [The standard library](../concepts/std.md) explains the convention in full.

Next: [Modules and require](modules.md).
