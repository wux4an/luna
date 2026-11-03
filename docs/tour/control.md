---
title: Control flow and loops
order: 40
---

# Control flow and loops

Lua has `if`, `while`, `repeat` and `for`. Every block ends with `end`. The comparison "not equal" is written `~=`, not `!=`.

## Conditions

`if` runs the first block whose condition is true. Use `elseif` for more cases and `else` for the rest:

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

## While and repeat

`while` checks its condition before each pass. `repeat` runs its body first and checks the condition after it. The local variables of a `repeat` body can be used in its `until` condition:

```lua
local n, steps = 27, 0
while n ~= 1 do
  if n % 2 == 0 then n = n / 2 else n = 3 * n + 1 end
  steps = steps + 1
end
steps --> 111
```

```lua
local count = 0
repeat
  count = count + 1
  local done = count >= 3
until done
count --> 3
```

## Numeric for

A numeric `for` counts from the first value to the last. The step is optional and defaults to 1. The loop variable exists only inside the loop:

```lua
local out = {}
for i = 10, 1, -3 do out[#out + 1] = i end
table.concat(out, " ") --> "10 7 4 1"
```

## Leaving a loop early

`break` leaves the innermost loop:

```lua
local found
for i = 1, 100 do
  if i * i > 50 then
    found = i
    break
  end
end
found --> 8
```

Lua 5.1 has no `continue` and no `goto` statement. To skip the rest of a loop body, wrap the body in an `if`:

```lua
local odd_sum = 0
for i = 1, 6 do
  if i % 2 == 1 then
    odd_sum = odd_sum + i
  end
end
odd_sum --> 9
```

## Choosing a value

`and` and `or` choose values as well as truth. The idiom `condition and a or b` gives `b` when `a` is false or `nil`. Use it only when `a` can never be false or `nil`:

```lua
local n = 5
(n > 3 and "big" or "small") --> "big"
```

Next: [Errors](errors.md).
