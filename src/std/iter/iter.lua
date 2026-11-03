-- Lazy iterators that chain: map, filter and take over long or infinite
-- sequences, without building the intermediate tables.
--
-- A source ([`range`], [`values`], [`split`], ...) makes an iterator. Each
-- step ([`Iter:map`], [`Iter:filter`], ...) returns another one, and nothing
-- runs until a consumer ([`Iter:collect`], [`Iter:sum`], ...) or a `for` loop
-- pulls values. An iterator is single-use, as Lua's own iterators are.
--
-- # Examples
--
-- ```lua
-- local squares = iter.range(1, math.huge)
--   :map(function(x) return x * x end)
--   :filter(function(x) return x % 3 == 0 end)
--   :take(3)
--   :collect()
-- squares --> {9, 36, 81}
-- ```
--
-- # Topics
--
-- ## Sources
-- - [`range`]
-- - [`values`]
-- - [`ipairs`]
-- - [`pairs`]
-- - [`chars`]
-- - [`bytes`]
-- - [`split`]
-- - [`from`]
--
-- ## Combining sources
-- - [`rep`]
-- - [`cycle`]
-- - [`chain`]
-- - [`zip`]

-- (Developer notes: a Lua module with no native core. Each step is a closure
-- over its source, with no coroutines; internals/specs/std-iter.md.)

---@class std.iter
local iter = {}

--- A lazy iterator: a step function behind a `for` loop, or a chain of steps.
---
--- Calling an iterator returns its next step, so `for` works with it directly.
---
--- # Examples
---
--- ```lua
--- local out = {}
--- for i, x in iter.values({"a", "b"}):enumerate() do out[#out + 1] = i .. x end
--- out --> {"1a", "2b"}
--- ```
---@class std.iter.iterator
---@field private _next fun(): ...
---@overload fun(): ...
local Iter = {}
Iter.__index = Iter

--- Returns the next step of the iterator: its values, or nothing at the end.
---
--- # Examples
---
--- ```lua
--- local it = iter.values({"a"})
--- it() --> "a"
--- it() --> nil
--- ```
Iter.__call = function(self) return self._next() end

local function new(step)
  return setmetatable({ _next = step }, Iter --[[@as table]])
end

local function check_function(value, n, func)
  if type(value) ~= "function" then
    error(("bad argument #%d to '%s' (function expected, got %s)"):format(n, func, type(value)), 3)
  end
end

local function check_count(value, n, func)
  if type(value) ~= "number" or value < 0 or value ~= math.floor(value) then
    error(("bad argument #%d to '%s' (non-negative integer expected)"):format(n, func), 3)
  end
end

-- An iterator from a list, an iterator or a function (a step).
local function as_iter(x, n, func)
  if getmetatable(x) == Iter then return x end
  if type(x) == "table" then return iter.values(x) end
  if type(x) == "function" then return new(x) end
  error(("bad argument #%d to '%s' (iterator, list or function expected, got %s)"):format(n, func, type(x)), 3)
end

-- --- sources ------------------------------------------------------------------

--- Numbers from `a` to `b`, inclusive, by `step`.
---
--- `b` defaults to infinity, and a negative `step` counts down. `step` is 1
--- when it is not given.
---
--- # Examples
---
--- ```lua
--- iter.range(1, 5):collect() --> {1, 2, 3, 4, 5}
--- iter.range(10, 1, -3):collect() --> {10, 7, 4, 1}
--- ```
---
--- Without `b`, the range never ends, so it needs [`Iter:take`]:
---
--- ```lua
--- iter.range(1):take(3):collect() --> {1, 2, 3}
--- ```
---
--- # Raises
---
--- Raises if `a` is not a number, or `step` is 0.
---
--- ```lua should-raise
--- iter.range(1, 5, 0)
--- ```
---@param a number the first number
---@param b? number the last number; infinity when omitted
---@param step? number the difference between numbers; 1 when omitted
---@return std.iter.iterator iterator the lazy iterator
function iter.range(a, b, step)
  if type(a) ~= "number" then error("bad argument #1 to 'range' (number expected)", 2) end
  step = step or 1
  if step == 0 then error("bad argument #3 to 'range' (step cannot be 0)", 2) end
  b = b or (step > 0 and math.huge or -math.huge)
  local x = a - step ---@type number?
  return new(function()
    if x == nil then return nil end
    x = x + step
    if (step > 0 and x > b) or (step < 0 and x < b) then
      x = nil
      return nil
    end
    return x
  end)
end

--- The items of `list`, in order.
---
--- The iterator ends at the first `nil` item.
---
--- # Examples
---
--- ```lua
--- iter.values({"a", "b"}):collect() --> {"a", "b"}
--- ```
---
--- # Raises
---
--- Raises if `list` is not a table.
---
--- ```lua should-raise
--- iter.values("ab")
--- ```
---@param list any[] the items
---@return std.iter.iterator iterator the lazy iterator
function iter.values(list)
  if type(list) ~= "table" then error("bad argument #1 to 'values' (table expected)", 2) end
  local i = 0
  return new(function()
    i = i + 1
    return list[i]
  end)
end

--- The index and the item of each element of `list`.
---
--- The iterator ends at the first `nil` item.
---
--- # Examples
---
--- ```lua
--- iter.ipairs({"x", "y"}):map(function(i, v) return v .. i end):collect() --> {"x1", "y2"}
--- ```
---@param list any[] the items
---@return std.iter.iterator iterator the lazy iterator
function iter.ipairs(list)
  if type(list) ~= "table" then error("bad argument #1 to 'ipairs' (table expected)", 2) end
  local i = 0
  return new(function()
    i = i + 1
    local v = list[i]
    if v == nil then return nil end
    return i, v
  end)
end

--- The key and the value of each entry of `t`.
---
--- The order is the one of `next`, which Lua does not specify.
---
--- # Examples
---
--- ```lua
--- iter.pairs({ a = 1 }):to_map() --> {a = 1}
--- ```
---
--- # Raises
---
--- Raises if `t` is not a table.
---
--- ```lua should-raise
--- iter.pairs(nil)
--- ```
---@param t table the table to walk
---@return std.iter.iterator iterator the lazy iterator
function iter.pairs(t)
  if type(t) ~= "table" then error("bad argument #1 to 'pairs' (table expected)", 2) end
  local k
  local done = false
  return new(function()
    if done then return nil end
    local v
    k, v = next(t, k)
    if k == nil then done = true end
    return k, v
  end)
end

--- The UTF-8 characters of `s`, one per step.
---
--- An invalid byte is a step of its own.
---
--- # Examples
---
--- ```lua
--- iter.chars("héllo"):count() --> 5
--- iter.chars("aé"):collect() --> {"a", "é"}
--- ```
---
--- # Raises
---
--- Raises if `s` is not a string.
---
--- ```lua should-raise
--- iter.chars(1)
--- ```
---@param s string the text
---@return std.iter.iterator iterator the lazy iterator
function iter.chars(s)
  if type(s) ~= "string" then error("bad argument #1 to 'chars' (string expected)", 2) end
  local pos = 1
  return new(function()
    if pos > #s then return nil end
    local char = s:match("^[\194-\244][\128-\191]+", pos) or s:sub(pos, pos)
    pos = pos + #char
    return char
  end)
end

--- The bytes of `s`, as numbers, one per step.
---
--- # Examples
---
--- ```lua
--- iter.bytes("AB"):collect() --> {65, 66}
--- ```
---
--- # Raises
---
--- Raises if `s` is not a string.
---
--- ```lua should-raise
--- iter.bytes(nil)
--- ```
---@param s string the bytes to walk
---@return std.iter.iterator iterator the lazy iterator
function iter.bytes(s)
  if type(s) ~= "string" then error("bad argument #1 to 'bytes' (string expected)", 2) end
  local i = 0
  return new(function()
    i = i + 1
    return s:byte(i)
  end)
end

--- The pieces of `s` between the occurrences of `sep`.
---
--- `sep` is plain text, not a pattern. Empty pieces are kept.
---
--- # Examples
---
--- ```lua
--- iter.split("a,b,,c", ","):collect() --> {"a", "b", "", "c"}
--- ```
---
--- # Raises
---
--- Raises if `s` is not a string, or `sep` is not a non-empty string.
---
--- ```lua should-raise
--- iter.split("a,b", "")
--- ```
---@param s string the text to split
---@param sep string the separator, as plain text
---@return std.iter.iterator iterator the lazy iterator
function iter.split(s, sep)
  if type(s) ~= "string" or type(sep) ~= "string" or sep == "" then
    error("bad arguments to 'split' (a string and a non-empty separator expected)", 2)
  end
  local pos = 1 ---@type integer?
  return new(function()
    if pos == nil then return nil end
    local a, b = s:find(sep, pos, true)
    local piece
    if a then
      piece, pos = s:sub(pos, a - 1), b + 1
    else
      piece, pos = s:sub(pos), nil
    end
    return piece
  end)
end

--- Wraps a Lua iterator, such as the three values a generic `for` takes.
---
--- The iterator ends at the first `nil` value of `fn`.
---
--- # Examples
---
--- ```lua
--- iter.from(string.gmatch("a1b22", "%a(%d+)")):collect() --> {"1", "22"}
--- iter.from(pairs({ a = 1 })):to_map() --> {a = 1}
--- ```
---@param fn function the iterator function
---@param state? any the state it is called with
---@param control? any the first control value
---@return std.iter.iterator iterator the lazy iterator
function iter.from(fn, state, control)
  check_function(fn, 1, "from")
  local done = false
  local function step(...)
    control = ...
    if control == nil then done = true end
    return ...
  end
  return new(function()
    if done then return nil end
    return step(fn(state, control))
  end)
end

--- `value` repeated `n` times, or forever when `n` is not given.
---
--- A `nil` value ends the iterator at once.
---
--- # Examples
---
--- ```lua
--- iter.rep("-", 3):join() --> "---"
--- ```
---
--- # Raises
---
--- Raises if `n` is not a non-negative integer.
---
--- ```lua should-raise
--- iter.rep("-", -1)
--- ```
---@param value any the value to repeat
---@param n? integer how many times; forever when omitted
---@return std.iter.iterator iterator the lazy iterator
function iter.rep(value, n)
  if n ~= nil then check_count(n, 2, "rep") end
  local i = 0
  return new(function()
    i = i + 1
    if n and i > n then return nil end
    return value
  end)
end

--- The items of `list`, over and over.
---
--- An empty list gives nothing.
---
--- # Examples
---
--- ```lua
--- iter.cycle({1, 2}):take(5):collect() --> {1, 2, 1, 2, 1}
--- ```
---@param list any[] the items to repeat
---@return std.iter.iterator iterator the lazy iterator
function iter.cycle(list)
  if type(list) ~= "table" then error("bad argument #1 to 'cycle' (table expected)", 2) end
  local i = 0
  return new(function()
    if #list == 0 then return nil end
    i = i % #list + 1
    return list[i]
  end)
end

--- The values of each source, one source after the other.
---
--- A source is an iterator or a list.
---
--- # Examples
---
--- ```lua
--- iter.chain({1, 2}, iter.range(3, 4)):collect() --> {1, 2, 3, 4}
--- ```
---
--- # Raises
---
--- Raises if a source is neither an iterator, a list nor a function.
---
--- ```lua should-raise
--- iter.chain(1)
--- ```
---@param ... std.iter.iterator|any[] the sources, in order
---@return std.iter.iterator iterator the lazy iterator
function iter.chain(...)
  local sources = { ... }
  for i = 1, select("#", ...) do sources[i] = as_iter(sources[i], i, "chain") end
  local current = 1
  local pull
  local function forward(...)
    if (...) == nil then
      current = current + 1
      return pull()
    end
    return ...
  end
  pull = function()
    local source = sources[current]
    if not source then return nil end
    return forward(source._next())
  end
  return new(pull)
end

--- Tuples of the first value of each source, until one of them ends.
---
--- ```lua
--- iter.zip({"x", "y"}, {1, 2}):to_map() --> {x = 1, y = 2}
--- ```
---
--- # Raises
---
--- Raises if a source is neither an iterator, a list nor a function.
---
--- ```lua should-raise
--- iter.zip({1}, 2)
--- ```
---@param ... std.iter.iterator|any[] the sources
---@return std.iter.iterator iterator the lazy iterator
function iter.zip(...)
  local n = select("#", ...)
  local sources = { ... }
  for i = 1, n do sources[i] = as_iter(sources[i], i, "zip") end
  local done = false
  return new(function()
    if done or n == 0 then return nil end
    local values = {}
    for i = 1, n do
      local v = sources[i]._next()
      if v == nil then
        done = true
        return nil
      end
      values[i] = v
    end
    return unpack(values, 1, n)
  end)
end

-- --- steps --------------------------------------------------------------------

--- Each step's values through `fn`, which may return several values.
---
--- ```lua
--- iter.values({1, 2}):map(function(x) return x * 10 end):collect() --> {10, 20}
--- ```
---
--- # Raises
---
--- Raises if `fn` is not a function.
---
--- ```lua should-raise
--- iter.values({1}):map(1)
--- ```
---@param fn fun(...): ... the function to apply to each step
---@return std.iter.iterator iterator the lazy iterator
function Iter:map(fn)
  check_function(fn, 1, "map")
  local nxt = self._next
  local function apply(...)
    if (...) == nil then return nil end
    return fn(...)
  end
  return new(function() return apply(nxt()) end)
end

--- Keeps the steps for which `fn(...)` is true.
---
--- ```lua
--- iter.range(1, 6):filter(function(x) return x % 2 == 0 end):collect() --> {2, 4, 6}
--- ```
---
--- # Raises
---
--- Raises if `fn` is not a function.
---
--- ```lua should-raise
--- iter.values({1}):filter("even")
--- ```
---@param fn fun(...): any the test of each step
---@return std.iter.iterator iterator the lazy iterator
function Iter:filter(fn)
  check_function(fn, 1, "filter")
  local nxt = self._next
  local pull
  local function keep(...)
    if (...) == nil then return nil end
    if fn(...) then return ... end
    return pull()
  end
  pull = function() return keep(nxt()) end
  return new(pull)
end

--- Yields the values of what `fn` returns for each step: an iterator, a list,
--- or nothing for `nil`.
---
--- ```lua
--- local words = iter.values({"a b", "c"}):flat_map(function(s) return iter.split(s, " ") end):collect()
--- words --> {"a", "b", "c"}
--- ```
---
--- # Raises
---
--- Raises if `fn` is not a function.
---
--- ```lua should-raise
--- iter.values({1}):flat_map(1)
--- ```
---@param fn fun(...): (std.iter.iterator|any[]|nil) the function that gives the values of each step
---@return std.iter.iterator iterator the lazy iterator
function Iter:flat_map(fn)
  check_function(fn, 1, "flat_map")
  local nxt = self._next
  local inner
  local pull
  local function open(...)
    if (...) == nil then return nil end
    local result = fn(...)
    inner = result ~= nil and as_iter(result, 1, "flat_map") or nil
    return pull()
  end
  local function forward(...)
    if (...) == nil then
      inner = nil
      return pull()
    end
    return ...
  end
  pull = function()
    if inner then return forward(inner._next()) end
    return open(nxt())
  end
  return new(pull)
end

--- Yields the first `n` steps. The source is not pulled after them.
---
--- ```lua
--- iter.range(1):take(3):collect() --> {1, 2, 3}
--- ```
---
--- # Raises
---
--- Raises if `n` is not a non-negative integer.
---
--- ```lua should-raise
--- iter.range(1):take(-1)
--- ```
---@param n integer how many steps to keep
---@return std.iter.iterator iterator the lazy iterator
function Iter:take(n)
  check_count(n, 1, "take")
  local nxt, count = self._next, 0
  return new(function()
    if count >= n then return nil end
    count = count + 1
    return nxt()
  end)
end

--- Skips the first `n` steps and yields the rest.
---
--- ```lua
--- iter.range(1, 5):skip(3):collect() --> {4, 5}
--- ```
---
--- # Raises
---
--- Raises if `n` is not a non-negative integer.
---
--- ```lua should-raise
--- iter.range(1):skip(-1)
--- ```
---@param n integer how many steps to skip
---@return std.iter.iterator iterator the lazy iterator
function Iter:skip(n)
  check_count(n, 1, "skip")
  local nxt, skipped = self._next, false
  return new(function()
    if not skipped then
      skipped = true
      for _ = 1, n do
        if nxt() == nil then return nil end
      end
    end
    return nxt()
  end)
end

--- Yields the steps while `fn(...)` is true, and ends at the first false one.
---
--- ```lua
--- iter.range(1):take_while(function(x) return x < 4 end):collect() --> {1, 2, 3}
--- ```
---
--- # Raises
---
--- Raises if `fn` is not a function.
---
--- ```lua should-raise
--- iter.values({1}):take_while(1)
--- ```
---@param fn fun(...): any the test of each step
---@return std.iter.iterator iterator the lazy iterator
function Iter:take_while(fn)
  check_function(fn, 1, "take_while")
  local nxt, done = self._next, false
  local function check(...)
    if (...) == nil or not fn(...) then
      done = true
      return nil
    end
    return ...
  end
  return new(function()
    if done then return nil end
    return check(nxt())
  end)
end

--- Skips the steps while `fn(...)` is true, then yields all the others.
---
--- ```lua
--- iter.values({1, 2, 5, 1}):skip_while(function(x) return x < 3 end):collect() --> {5, 1}
--- ```
---
--- # Raises
---
--- Raises if `fn` is not a function.
---
--- ```lua should-raise
--- iter.values({1}):skip_while(1)
--- ```
---@param fn fun(...): any the test of each step
---@return std.iter.iterator iterator the lazy iterator
function Iter:skip_while(fn)
  check_function(fn, 1, "skip_while")
  local nxt, skipping = self._next, true
  local pull
  local function check(...)
    if (...) == nil then return nil end
    if skipping and fn(...) then return pull() end
    skipping = false
    return ...
  end
  pull = function() return check(nxt()) end
  return new(pull)
end

--- Yields the position of each step (from 1) before its values.
---
--- ```lua
--- local out = {}
--- for i, x in iter.values({"a", "b"}):enumerate() do out[#out + 1] = i .. x end
--- out --> {"1a", "2b"}
--- ```
---@return std.iter.iterator iterator the lazy iterator
function Iter:enumerate()
  local nxt, i = self._next, 0
  local function number(...)
    if (...) == nil then return nil end
    i = i + 1
    return i, ...
  end
  return new(function() return number(nxt()) end)
end

--- Yields lists of `n` steps each; the last list may be shorter.
---
--- ```lua
--- iter.range(1, 5):chunks(2):collect() --> {{1, 2}, {3, 4}, {5}}
--- ```
---
--- # Raises
---
--- Raises if `n` is not a positive integer.
---
--- ```lua should-raise
--- iter.range(1, 5):chunks(0)
--- ```
---@param n integer the size of each list
---@return std.iter.iterator iterator the lazy iterator
function Iter:chunks(n)
  check_count(n, 1, "chunks")
  if n == 0 then error("bad argument #1 to 'chunks' (positive integer expected)", 2) end
  local nxt, done = self._next, false
  return new(function()
    if done then return nil end
    local chunk = {}
    for i = 1, n do
      local v = nxt()
      if v == nil then
        done = true
        break
      end
      chunk[i] = v
    end
    if #chunk == 0 then return nil end
    return chunk
  end)
end

--- Yields lists of `n` consecutive steps, each list one step after the last.
---
--- ```lua
--- iter.range(1, 4):windows(2):collect() --> {{1, 2}, {2, 3}, {3, 4}}
--- ```
---
--- # Raises
---
--- Raises if `n` is not a positive integer.
---
--- ```lua should-raise
--- iter.range(1, 4):windows(0)
--- ```
---@param n integer the size of each window
---@return std.iter.iterator iterator the lazy iterator
function Iter:windows(n)
  check_count(n, 1, "windows")
  if n == 0 then error("bad argument #1 to 'windows' (positive integer expected)", 2) end
  local nxt, window = self._next, nil
  return new(function()
    if window == nil then
      window = {}
      for i = 1, n do
        local v = nxt()
        if v == nil then return nil end
        window[i] = v
      end
    else
      local v = nxt()
      if v == nil then return nil end
      local moved = {}
      for i = 2, n do moved[i - 1] = window[i] end
      moved[n] = v
      window = moved
    end
    return { unpack(window, 1, n) }
  end)
end

--- Yields the steps whose first value has not been seen before.
---
--- A `NaN` counts as one value.
---
--- ```lua
--- iter.values({1, 2, 1, 3, 2}):unique():collect() --> {1, 2, 3}
--- ```
---@return std.iter.iterator iterator the lazy iterator
function Iter:unique()
  local seen, nan = {}, false
  return self:filter(function(v)
    if v ~= v then
      if nan then return false end
      nan = true
      return true
    end
    if seen[v] then return false end
    seen[v] = true
    return true
  end)
end

--- Calls `fn(...)` for each step and passes the step on.
---
--- ```lua
--- local seen = {}
--- local total = iter.values({1, 2}):tap(function(x) seen[#seen + 1] = x end):sum()
--- seen --> {1, 2}
--- total --> 3
--- ```
---
--- # Raises
---
--- Raises if `fn` is not a function.
---
--- ```lua should-raise
--- iter.values({1}):tap(1)
--- ```
---@param fn fun(...) the function to call with each step
---@return std.iter.iterator iterator the lazy iterator
function Iter:tap(fn)
  check_function(fn, 1, "tap")
  local nxt = self._next
  local function call(...)
    if (...) == nil then return nil end
    fn(...)
    return ...
  end
  return new(function() return call(nxt()) end)
end

-- --- consumers -------------------------------------------------------------------

--- Returns the first value of every step, as a list.
---
--- ```lua
--- iter.range(1, 3):collect() --> {1, 2, 3}
--- ```
---@return any[] items the first value of each step, in order
function Iter:collect()
  local out = {}
  for v in self do out[#out + 1] = v end
  return out
end

--- Returns a table from steps of two values: each key and its value.
---
--- ```lua
--- iter.zip({"x", "y"}, {1, 2}):to_map() --> {x = 1, y = 2}
--- ```
---@return table map the table of the steps
function Iter:to_map()
  local out = {}
  for k, v in self do out[k] = v end
  return out
end

--- Folds the steps with `fn(acc, ...)`, starting from `init`.
---
--- Without `init`, the first step starts the fold, so an empty iterator gives
--- `nil`.
---
--- ```lua
--- iter.range(1, 4):reduce(function(a, b) return a * b end) --> 24
--- iter.values({}):reduce(function(a, b) return a + b end, 0) --> 0
--- ```
---
--- # Raises
---
--- Raises if `fn` is not a function.
---
--- ```lua should-raise
--- iter.values({1}):reduce(1)
--- ```
---@param fn fun(acc: any, ...): any the function that combines the accumulator and a step
---@param init? any the starting value
---@return any acc the folded value
function Iter:reduce(fn, init)
  check_function(fn, 1, "reduce")
  local acc = init
  local nxt = self._next
  local function fold(...)
    if (...) == nil then return false end
    if acc == nil then
      acc = ...
    else
      acc = fn(acc, ...)
    end
    return true
  end
  while fold(nxt()) do end
  return acc
end

--- Returns the sum of the first values, or 0 when there are none.
---
--- ```lua
--- iter.range(1, 4):sum() --> 10
--- ```
---@return number total the sum
function Iter:sum()
  local total = 0
  for v in self do total = total + v end
  return total
end

--- Returns the number of steps.
---
--- ```lua
--- iter.chars("héllo"):count() --> 5
--- ```
---@return integer count how many steps there were
function Iter:count()
  local n = 0
  for _ in self do n = n + 1 end
  return n
end

--- Returns the values of the first step, or `nil` when there are none.
---
--- Each call pulls one more step, so `first` after `first` gives the second.
---
--- ```lua
--- iter.values({"a", "b"}):first() --> "a"
--- iter.values({}):first() --> nil
--- ```
---@return ... values the values of the first step, or nothing when there are none
function Iter:first()
  return self._next()
end

--- Returns the first value of the last step, or `nil` when there are none.
---
--- ```lua
--- iter.range(1, 5):last() --> 5
--- ```
---@return any last the first value of the last step
function Iter:last()
  local last
  for v in self do last = v end
  return last
end

--- Returns the values of the `n`-th step (from 1), or `nil` when there are fewer.
---
--- ```lua
--- iter.values({"a", "b", "c"}):nth(2) --> "b"
--- ```
---
--- # Raises
---
--- Raises if `n` is not a non-negative integer.
---
--- ```lua should-raise
--- iter.values({"a"}):nth(-1)
--- ```
---@param n integer the position of the step
---@return ... values the values of the step, or nothing when there are fewer
function Iter:nth(n)
  check_count(n, 1, "nth")
  for _ = 1, n - 1 do
    if self._next() == nil then return nil end
  end
  return self._next()
end

local function extreme(self, key, better)
  local best, best_key
  for v in self do
    local k = key and key(v) or v
    if best_key == nil or better(k, best_key) then best, best_key = v, k end
  end
  return best
end

--- Returns the smallest first value, or the one with the smallest `key(v)`.
---
--- Returns `nil` when there are no steps.
---
--- ```lua
--- iter.values({3, 1, 2}):min() --> 1
--- iter.values({"bb", "a"}):min(function(s) return #s end) --> "a"
--- ```
---@param key? fun(v: any): any the value to compare by; the value itself when omitted
---@return any best the step with the smallest value
function Iter:min(key)
  return extreme(self, key, function(a, b) return a < b end)
end

--- Returns the largest first value, or the one with the largest `key(v)`.
---
--- Returns `nil` when there are no steps.
---
--- ```lua
--- iter.values({3, 1, 2}):max() --> 3
--- iter.values({"bb", "a"}):max(function(s) return #s end) --> "bb"
--- ```
---@param key? fun(v: any): any the value to compare by; the value itself when omitted
---@return any best the step with the largest value
function Iter:max(key)
  return extreme(self, key, function(a, b) return a > b end)
end

--- Returns `true` if `fn(...)` is true for some step. It stops at the first one.
---
--- ```lua
--- iter.range(1):any(function(x) return x > 10 end) --> true
--- ```
---
--- # Raises
---
--- Raises if `fn` is not a function.
---
--- ```lua should-raise
--- iter.values({1}):any(1)
--- ```
---@param fn fun(...): any the test of each step
---@return boolean found true when a step is true
function Iter:any(fn)
  check_function(fn, 1, "any")
  local nxt = self._next
  local function check(...)
    if (...) == nil then return false, true end
    return fn(...) and true or false, false
  end
  while true do
    local found, done = check(nxt())
    if found then return true end
    if done then return false end
  end
end

--- Returns `true` if `fn(...)` is true for every step. It stops at the first
--- false one.
---
--- ```lua
--- iter.range(1, 3):all(function(x) return x > 0 end) --> true
--- iter.range(1):all(function(x) return x < 3 end) --> false
--- ```
---
--- # Raises
---
--- Raises if `fn` is not a function.
---
--- ```lua should-raise
--- iter.values({1}):all(1)
--- ```
---@param fn fun(...): any the test of each step
---@return boolean result true when every step is true
function Iter:all(fn)
  check_function(fn, 1, "all")
  return not self:any(function(...) return not fn(...) end)
end

--- Calls `fn(...)` for every step.
---
--- ```lua
--- local seen = {}
--- iter.range(1, 3):each(function(x) seen[#seen + 1] = x end)
--- seen --> {1, 2, 3}
--- ```
---
--- # Raises
---
--- Raises if `fn` is not a function.
---
--- ```lua should-raise
--- iter.values({1}):each(1)
--- ```
---@param fn fun(...) the function to call with each step
function Iter:each(fn)
  check_function(fn, 1, "each")
  local nxt = self._next
  local function call(...)
    if (...) == nil then return false end
    fn(...)
    return true
  end
  while call(nxt()) do end
end

--- Returns the first value of every step, joined with `sep` (each through `tostring`).
---
--- ```lua
--- iter.range(1, 3):join(", ") --> "1, 2, 3"
--- ```
---@param sep? string the text between two values; empty when omitted
---@return string text the values joined
function Iter:join(sep)
  local parts = {}
  for v in self do parts[#parts + 1] = tostring(v) end
  return table.concat(parts, sep or "")
end

return iter
