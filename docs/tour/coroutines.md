---
title: Coroutines
order: 100
---

# Coroutines

By the end of this page you can start, pause and resume functions, pass values in both directions, write generators, and read the status of a coroutine. A coroutine is a function that can stop in the middle and continue later. Coroutines run one at a time: nothing runs in parallel.

## Resume and yield

`coroutine.create(f)` makes a coroutine from a function and returns it without running anything. `coroutine.resume(co, ...)` starts or continues it. `coroutine.yield(...)` stops it and sends values back to `resume`:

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
done --> true
text --> "got x"
coroutine.status(co) --> "dead"
```

The first `resume` starts the function with `1` and `2`. The function yields `3`. The second `resume` sends `"x"` as the result of `yield`, and the function returns. The value it returns is the second result of that `resume`.

## Statuses

A coroutine has one of four statuses, which `coroutine.status` returns:

| Status | Meaning |
|---|---|
| `suspended` | created, or stopped at a `yield` |
| `running` | the coroutine that is running now |
| `normal` | it resumed another coroutine and waits for it |
| `dead` | its function returned or raised an error |

```lua
local outer
outer = coroutine.create(function()
  local inner = coroutine.create(function()
    return coroutine.status(outer)
  end)
  local _, status_of_outer = coroutine.resume(inner)
  return status_of_outer, coroutine.status(coroutine.running())
end)
coroutine.resume(outer) --> true, "normal", "running"
coroutine.running() --> nil
```

`coroutine.running()` returns the current coroutine, or `nil` in the main program in Lua 5.1.

## Generators

`coroutine.wrap(f)` returns a function instead of a coroutine. Each call resumes the coroutine, and each `yield` becomes a result. That makes a wrapped function a good iterator for `for`:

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

When the function returns, the last call returns no values, and the `for` loop ends. Another call after that raises an error.

## Passing values both ways

A coroutine can act as a producer that answers each request. The values you give to `resume` come back from `yield`:

```lua
local running_total = coroutine.wrap(function(first)
  local total = first
  while true do
    local n = coroutine.yield(total)
    total = total + n
  end
end)

running_total(10) --> 10
running_total(5) --> 15
running_total(1) --> 16
```

## Errors in a coroutine

An error inside a coroutine stops it. `resume` returns `false` and the error, and the coroutine is dead. A dead coroutine cannot be resumed. A function made by `wrap` does not catch the error: it raises it again in the caller:

```lua
local co = coroutine.create(function() error("failed", 0) end)
coroutine.resume(co) --> false, "failed"
coroutine.resume(co) --> false, "cannot resume dead coroutine"

local gen = coroutine.wrap(function() error("failed", 0) end)
gen() --> error: failed
```

## Yielding through pcall

In stock Lua 5.1, a yield cannot cross a `pcall`, an `xpcall`, a metamethod or an iterator function written in C. It raises "attempt to yield across metamethod/C-call boundary". luna's runtime replaces `pcall`, `xpcall` and `coroutine.resume` so that a yield passes through `pcall` and `xpcall`:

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

A wait inside a task still fails in the iterator function of a generic `for` loop and in a metamethod, because Lua calls both through C. Call such an iterator by hand.

## Waiting without blocking

A coroutine is the mechanism behind waiting in luna. [`@std.async`](../std/concurrency.md) runs tasks that wait for files, sockets and timers, and the other tasks run while one waits. You do not write the scheduler yourself. [Concurrency](../concepts/async.md) explains how tasks work, and where a wait cannot happen.

Next: [Lua 5.1 traps](gotchas.md).
