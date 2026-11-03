---
title: Concurrency
order: 60
---

# Concurrency

Luna runs tasks with [`@std.async`]. A task is a function that can wait for something, such as a timer, a file, a socket or another program, while other tasks keep running. Tasks run on one thread, unless you start a thread on purpose with [`async.thread`]. You write code that reads from top to bottom, and a wait looks like a normal call.

The design has three parts. Each one answers a problem that other systems solve in another way.

## The waits run the other tasks

A function that waits keeps its ordinary signature, inside a task and outside one. `time.sleep` is one example, and [`@std.process`] and [`@std.net`] wait in the same way. When your main code waits, luna runs the other tasks until the wait ends. You do not write an event loop. Some languages mark such functions with a keyword such as `async`. Lua has no such keyword, so luna keeps the function as it is.

## Groups end their tasks

[`@std.async`]'s `group` starts tasks and waits until all of them end. It returns their results in the order you started them, not the order they finished:

```lua
local async = require("@std.async")
local time = require("@std.time")

local results = async.group(function(g)
  g:spawn(function() time.sleep(0.2) return "slow" end)
  g:spawn(function() time.sleep(0.05) return "fast" end)
end)
results[1] --> "slow"
results[2] --> "fast"
```

When one task fails, the group cancels the others and raises the error. A sibling that waits for five seconds does not hold up the failure. The same rule keeps a task from outliving the code that started it.

[`async.timeout`] runs one function with a time limit. It returns `nil`, a message and the code `timeout` when the time runs out:

```lua
local async = require("@std.async")
local time = require("@std.time")

local value, message, code = async.timeout(0.05, function() time.sleep(1) return "late" end)
value --> nil
code --> "timeout"
```

## Where a wait can happen

A wait works inside a task, inside a coroutine and inside `pcall`. Luna's runtime lets a wait pass through `pcall` and `coroutine.wrap`, so a `pcall` around a wait does not stop it:

```lua
local async = require("@std.async")
local time = require("@std.time")

local results = async.group(function(g)
  g:spawn(function()
    local ok, value = pcall(function()
      time.sleep(0.05)
      return "waited"
    end)
    return value
  end)
end)
results[1] --> "waited"
```

A wait cannot happen inside a generic `for` loop's iterator, or inside a metamethod. Lua 5.1 calls those from C, and a C call cannot yield. Luna reports the problem with a clear message:

```lua
local async = require("@std.async")
local time = require("@std.time")

local function next_item()
  time.sleep(0.01)
  return nil
end

async.group(function(g)
  g:spawn(function()
    for _ in next_item do end
  end)
end) --> error: cannot wait inside a for iterator
```

The fix is to call the iterator yourself, in a `while` loop, so the wait happens in plain code.

See also: [Coroutines](../tour/coroutines.md) for the mechanism underneath, and [Waits through pcall](../curiosities/yields.md) for how luna lets a wait pass through `pcall`.
