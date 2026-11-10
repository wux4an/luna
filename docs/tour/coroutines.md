---
title: Coroutines
order: 100
---

# Coroutines

By the end of this page you can pause and resume functions, pass values both ways, and write generators. A coroutine is a function that can stop in the middle and continue later. Coroutines run one at a time: nothing runs in parallel.

## Resume and yield

`coroutine.create(f)` makes a coroutine without running it. `coroutine.resume(co, ...)` starts or continues it. `coroutine.yield(...)` stops it and sends values to `resume`. The values of the next `resume` come back from `yield`, and the final return value is the last result of `resume`:

```lua
local co = coroutine.create(function(a, b)
  local c = coroutine.yield(a + b)
  return "got " .. c
end)

coroutine.resume(co, 1, 2) --> true, 3
coroutine.status(co) --> "suspended"
coroutine.resume(co, "x") --> true, "got x"
coroutine.status(co) --> "dead"
```

## Statuses

`coroutine.status` returns `suspended` (created, or stopped at a `yield`), `running`, `normal` (it resumed another coroutine and waits) or `dead` (it returned or raised an error). `coroutine.running()` returns the current coroutine, or `nil` in the main program:

```lua
local outer
outer = coroutine.create(function()
  local inner = coroutine.create(function() return coroutine.status(outer) end)
  local _, status_of_outer = coroutine.resume(inner)
  return status_of_outer, coroutine.status(coroutine.running())
end)
coroutine.resume(outer) --> true, "normal", "running"
coroutine.running() --> nil
```

## Generators

`coroutine.wrap(f)` returns a function instead of a coroutine. Each call resumes it, and each `yield` becomes a result. That makes a good iterator for `for`:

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

## Errors in a coroutine

An error stops the coroutine. `resume` returns `false` and the error, and the coroutine is dead. A function made by `wrap` raises the error again in the caller:

```lua
local co = coroutine.create(function() error("failed", 0) end)
coroutine.resume(co) --> false, "failed"
coroutine.resume(co) --> false, "cannot resume dead coroutine"

local gen = coroutine.wrap(function() error("failed", 0) end)
gen() --> error: failed
```

## Yielding through pcall

In stock Lua 5.1, a yield cannot cross a `pcall`, an `xpcall` or a metamethod: it raises "attempt to yield across metamethod/C-call boundary". luna's runtime replaces `pcall`, `xpcall` and `coroutine.resume` so that a yield passes through `pcall` and `xpcall`:

```lua no-run
local co = coroutine.wrap(function()
  local ok, value = pcall(function()
    local answer = coroutine.yield("waiting")
    return answer * 2
  end)
  return ok, value
end)

print(co()) --> waiting
print(co(21)) --> true 42
```

A wait inside the iterator function of a generic `for`, or inside a metamethod, still fails, because Lua calls both through C. Call such an iterator by hand.

## Waiting without blocking

Coroutines are the mechanism behind waiting in luna. [`@std.async`](../std/concurrency.md) runs tasks that wait for files, sockets and timers, and the other tasks run while one waits. [Concurrency](../concepts/async.md) explains how.

Next: [Lua 5.1 traps](gotchas.md).
