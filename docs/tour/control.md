---
title: Control flow
order: 50
---

# Control flow

By the end of this page you can branch and loop in every form Lua 5.1 has, write iterators, and leave a loop early. Every block ends with `end`, except `repeat`, which ends with `until`.

## Conditions and while

`if` runs the first block whose condition is true. `while` checks its condition before each pass:

```lua
local function grade(score)
  if score >= 90 then
    return "A"
  elseif score >= 80 then
    return "B"
  else
    return "C"
  end
end
grade(81) --> "B"

local n, steps = 27, 0
while n ~= 1 do
  if n % 2 == 0 then n = n / 2 else n = 3 * n + 1 end
  steps = steps + 1
end
steps --> 111
```

## Repeat until

`repeat` runs its body first and ends when the `until` condition is true. The condition can use the locals of the body:

```lua
local count = 0
repeat
  count = count + 1
  local done = count >= 3
until done
count --> 3
```

## Numeric for

`for i = first, last, step` evaluates its three expressions once. The step defaults to 1 and can be a fraction. The loop variable is a local copy: changing it does not change the count, and it does not exist after the loop. The loop does not run if `first` is already past `last`:

```lua
local out = {}
for x = 0, 1, 0.25 do out[#out + 1] = x end
table.concat(out, " ") --> "0 0.25 0.5 0.75 1"

local seen = {}
for i = 1, 3 do
  seen[#seen + 1] = i
  i = i * 10
end
table.concat(seen, " ") --> "1 2 3"
```

## Generic for

`for k, v in explist do` evaluates `explist` to three values: an iterator function, a state and a first control value. Each pass calls `iterator(state, control)`. The first result is the next control value, and the loop ends when it is `nil`. `pairs(t)` returns `next, t, nil`.

An iterator that needs no memory of its own keeps everything in the state and the control value:

```lua
local function evens(limit, last)
  local n = last + 2
  if n <= limit then return n end
end

local out = {}
for n in evens, 10, 0 do out[#out + 1] = n end
table.concat(out, " ") --> "2 4 6 8 10"
```

A closure can keep the position instead:

```lua
local function words(text)
  local position = 1
  return function()
    local first, last = text:find("%a+", position)
    if not first then return nil end
    position = last + 1
    return text:sub(first, last)
  end
end

local out = {}
for word in words("one two three") do out[#out + 1] = word end
table.concat(out, ",") --> "one,two,three"
```

## Break and return

`break` leaves the innermost loop. In Lua 5.1, `break` and `return` must be the last statement of their block. To use one in the middle, wrap it in `do ... end`:

```lua
assert(loadstring("while true do break print(1) end")) --> error: 'end' expected near 'print'

local function version()
  do return "5.1" end
  print("never reached")
end
version() --> "5.1"
```

## Skipping an iteration

Lua 5.1 has no `continue` and no `goto`. Wrap the rest of the body in an `if`, or nest the body in `repeat ... until true`, where `break` works as `continue`:

```lua
local kept = {}
for _, name in ipairs({"ada", "", "alan", "grace"}) do
  repeat
    if name == "" then break end
    kept[#kept + 1] = name
  until true
end
table.concat(kept, ",") --> "ada,alan,grace"
```

Next: [Strings and patterns](strings.md).
