---
title: Coroutines
order: 80
---

# Coroutines

A coroutine is a function that can stop in the middle and continue later. It stops with `coroutine.yield`, and it passes values out. `coroutine.resume` continues it and passes values in. Coroutines run one at a time: nothing runs in parallel with them.

```lua
local co = coroutine.create(function(a, b)
  local c = coroutine.yield(a + b)
  return "got " .. c
end)

local ok, sum = coroutine.resume(co, 1, 2)
ok --> true
sum --> 3
coroutine.status(co) --> "suspended"

local done, text = coroutine.resume(co, "x")
text --> "got x"
coroutine.status(co) --> "dead"
```

The first `resume` starts the function with `1` and `2`. The function yields `3`. The second `resume` sends `"x"` back as the result of `yield`, and the function returns.

## Generators

`coroutine.wrap` returns a function instead of a coroutine. Each call resumes the coroutine, and each `yield` becomes a result. When the function ends, the call returns nothing. That makes the wrapped function a good iterator for `for`:

```lua
local function range(n)
  return coroutine.wrap(function()
    for i = 1, n do coroutine.yield(i) end
  end)
end

local out = {}
for i in range(4) do out[#out + 1] = i end
table.concat(out, " ") --> "1 2 3 4"
```

## Errors and dead coroutines

An error inside a coroutine stops it, and `resume` returns `false` with the error. A dead coroutine cannot be resumed:

```lua
local co = coroutine.create(function() error("failed", 0) end)
local ok, err = coroutine.resume(co)
ok --> false
err --> "failed"
select(2, coroutine.resume(co)) --> "cannot resume dead coroutine"
```

## Waiting without blocking

A coroutine is the mechanism behind waiting in luna. [`@std.async`] runs tasks that wait for files, sockets and timers, and the other tasks run while one waits. You do not write the scheduler yourself. [Concurrency](../concepts/async.md) explains how tasks work, and where a wait cannot happen.

Next: [Lua 5.1 traps](gotchas.md).
