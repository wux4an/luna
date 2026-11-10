---
title: Control flow
order: 50
---

# Control flow

By the end of this page you can branch and loop in every form Lua 5.1 has, write your own iterators, and leave a loop early. Every block ends with `end`, except `repeat`, which ends with `until`.

## Conditions

`if` runs the first block whose condition is true. Use `elseif` for more cases and `else` for the rest. Only `nil` and `false` are false:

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

grade(95) --> "A"
grade(81) --> "B"
grade(42) --> "C"
```

## While

`while` checks its condition before each pass:

```lua
local n, steps = 27, 0
while n ~= 1 do
  if n % 2 == 0 then n = n / 2 else n = 3 * n + 1 end
  steps = steps + 1
end
steps --> 111
```

## Repeat until

`repeat` runs its body first and checks the condition after it. The loop ends when the condition is true. The condition can use the local variables of the body:

```lua
local count = 0
repeat
  count = count + 1
  local done = count >= 3
until done
count --> 3
```

## Numeric for

`for i = first, last, step` counts from `first` to `last`. The step is optional and defaults to 1. Lua evaluates the three expressions once, before the loop starts. The loop variable is a fresh local on each pass: changing it does not change the count, and it does not exist after the loop.

```lua
local out = {}
for i = 10, 1, -3 do out[#out + 1] = i end
table.concat(out, " ") --> "10 7 4 1"
```

The step can be a fraction. The loop does not run at all if `first` is already past `last`:

```lua
local out = {}
for x = 0, 1, 0.25 do out[#out + 1] = x end
table.concat(out, " ") --> "0 0.25 0.5 0.75 1"

local runs = 0
for i = 5, 1 do runs = runs + 1 end
runs --> 0
```

Changing the loop variable only changes the copy:

```lua
local seen = {}
for i = 1, 3 do
  seen[#seen + 1] = i
  i = i * 10
end
table.concat(seen, " ") --> "1 2 3"
```

## Generic for

`for k, v in explist do ... end` evaluates `explist` to three values: an iterator function, a state and a first control value. Each pass calls `iterator(state, control)`. The first result becomes the new control value. The loop ends when it is `nil`.

`pairs(t)` returns `next, t, nil`. This iterator needs no memory of its own, because the state and the control value carry everything:

```lua
local function evens(limit, last)
  local n = last + 2
  if n <= limit then return n end
end

local out = {}
for n in evens, 10, 0 do out[#out + 1] = n end
table.concat(out, " ") --> "2 4 6 8 10"
```

A closure can keep the position instead. The function returns a fresh iterator on every call:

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

## Break

`break` leaves the innermost loop. In Lua 5.1, `break` must be the last statement of its block. To break in the middle of a block, wrap it in `do ... end`:

```lua
local found
for i = 1, 100 do
  if i * i > 50 then
    found = i
    break
  end
end
found --> 8

assert(loadstring("while true do break print(1) end")) --> error: 'end' expected near 'print'
```

The same rule holds for `return`: it must be the last statement of a block. Write `do return end` to return early in the middle:

```lua
assert(loadstring("return 1 print(2)")) --> error: '<eof>' expected near 'print'

local function version()
  do return "5.1" end
  print("never reached")
end
version() --> "5.1"
```

## Skipping an iteration

Lua 5.1 has no `continue` and no `goto`. Wrap the rest of the body in an `if`:

```lua
local odd_sum = 0
for i = 1, 6 do
  if i % 2 == 1 then
    odd_sum = odd_sum + i
  end
end
odd_sum --> 9
```

When the body has many early skips, nest it in `repeat ... until true`. A `break` inside it leaves only that inner loop, so it works as `continue`:

```lua
local kept = {}
for _, name in ipairs({"ada", "", "alan", "", "grace"}) do
  repeat
    if name == "" then break end
    kept[#kept + 1] = name
  until true
end
table.concat(kept, ",") --> "ada,alan,grace"
```

Next: [Strings and patterns](strings.md).
