---
title: Waits through pcall
order: 40
---

# Waits through pcall

Lua 5.1 cannot pause a coroutine inside `pcall`. The reason is that `pcall` is a C function, and a C call cannot be suspended. Luna changes this. Its runtime replaces `pcall`, `xpcall`, `coroutine.resume` and `coroutine.wrap`, so that a pause passes through them. You can call `pcall` around code that waits, and the wait works.

The effect is visible in plain coroutines. A yield in `pcall` passes out to the caller, and the value sent in comes back as the result of the yield:

```lua
local co = coroutine.create(function()
  local ok, value = pcall(coroutine.yield, "passed through pcall")
  return ok, value
end)
select(2, coroutine.resume(co)) --> "passed through pcall"
coroutine.resume(co, "resumed") --> true, true, "resumed"
```

## Why the replacement exists

[`@std.async`] waits by yielding. Its yield carries a mark that the scheduler recognizes. Many libraries wrap a call in `pcall` to catch errors: a web handler, a retry loop, a cleanup step. If a `pcall` stopped the yield, every wait inside such a function would fail. A program would then need to know, at each call, whether some `pcall` lay between it and the scheduler.

Passing the yield through `pcall` removes that question. A function that waits can be called from anywhere, as [Concurrency](../concepts/async.md) describes.

## What is replaced

The replacements behave like the originals for everything except yields. Errors are caught as before, and the results are the same.

The limit that remains is the one of Lua itself: an iterator called by a `for` loop, and a metamethod, are called from C. A wait there cannot pass through, and luna reports that error instead of hanging.

See also: [Coroutines](../tour/coroutines.md) for the basics of yields, and [Concurrency](../concepts/async.md) for the tasks built on them.
