---
title: Run things at the same time
order: 180
---

# Run things at the same time

[`@std.async`] runs functions as tasks. A task runs while the code that started it waits, so a program can wait for several network calls or timers at the same time. Waiting is explicit: a call such as [`async.sleep`] or `task:wait` lets the other tasks run. This guide starts a task, runs several functions together, sets a time limit and passes values between tasks.

## Start a task and wait for it

[`async.spawn`] starts a function as a task and returns at once. `task:wait` waits for the task to end and returns what the function returned:

```lua
local async = require("@std.async")

local task = async.spawn(function()
  async.sleep(0.01)
  return 42
end)

task:wait() --> 42
```

## Run several functions together

[`async.all`] runs its functions at the same time, and it returns their results in the order of the functions. If one of them raises an error, the others are cancelled and the error is raised:

```lua
local async = require("@std.async")

local a, b = async.all(
  function() async.sleep(0.02) return "first" end,
  function() return "second" end
)
a --> "first"
b --> "second"
```

[`async.settle`] waits for all of them too, but it never raises. It gives one outcome for each function, so the program can decide what to do with the failures.

## Set a time limit

[`async.timeout`] runs a function with a limit in seconds. When the limit passes first, it returns `nil`, a message and the code `timeout`. Everything that the function started is cancelled:

```lua
local async = require("@std.async")

local result, message, code = async.timeout(0.05, function()
  async.sleep(5)
  return "done"
end)

result --> nil
code --> "timeout"
```

## Pass values between tasks

[`async.channel`] is a queue between tasks. A producer sends values, and a consumer receives them in order. `channel:close` tells the consumer that no more values come. `channel:receive` then returns `nil` with the code `closed`:

```lua
local async = require("@std.async")

local ch = async.channel()
async.spawn(function()
  for i = 1, 3 do ch:send(i) end
  ch:close()
end)

local total = 0
while true do
  local value = ch:receive()
  if value == nil then break end
  total = total + value
end
total --> 6
```

## Wait for a group of tasks

[`async.group`] runs a function that starts tasks with `g:spawn`. The group returns when all of its tasks have ended. Use it when the tasks belong to one job and must all finish before the job ends:

```lua
local async = require("@std.async")

local done = {}
async.group(function(g)
  g:spawn(function() async.sleep(0.01) done[#done + 1] = "a" end)
  g:spawn(function() done[#done + 1] = "b" end)
end)
#done --> 2
```

## What can go wrong

- `cannot wait inside a for iterator` (`E0220`): a task waits inside the iterator of a generic `for`. Lua 5.1 cannot pause there. Call the iterator by hand, in a `while` loop.
- A task that raises an error and that nobody waits for prints its error on stderr. Wait for the tasks that matter.
- A task that never ends keeps the program running. Give it a [`async.timeout`] or a way to stop.

## See also

- [Use a database](database.md): sharing a database between tasks.
- [Run other programs](processes.md): waiting for programs that run at the same time.
