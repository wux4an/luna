-- @std.iter: lazy iterators (docs/specs/std-iter.md). An iterator wraps a
-- step function that returns the next values (nil first: the end); it is
-- callable, so it works in `for` loops. Steps are closures passing values
-- through varargs and tail calls: no table per element.

---@class std.iter
local iter = {}

---@class std.iter.iterator
---@field private _next fun(): ...
---@overload fun(): ...
local Iter = {}
Iter.__index = Iter
Iter.__call = function(self) return self._next() end

local function new(step)
    return setmetatable({_next = step}, Iter --[[@as table]])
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

--- Numbers from `a` to `b` (inclusive; default infinity) by `step`
--- (default 1; negative counts down).
---
--- ```lua
--- iter.range(1, 5):collect()   --> {1, 2, 3, 4, 5}
--- ```
---@param a number
---@param b? number
---@param step? number
---@return std.iter.iterator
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

--- The items of a list.
---@param list any[]
---@return std.iter.iterator
function iter.values(list)
    if type(list) ~= "table" then error("bad argument #1 to 'values' (table expected)", 2) end
    local i = 0
    return new(function()
        i = i + 1
        return list[i]
    end)
end

--- Index and item of a list.
---@param list any[]
---@return std.iter.iterator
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

--- Key and value of a table, in `next`'s (unspecified) order.
---@param t table
---@return std.iter.iterator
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

--- The UTF-8 characters of a string (invalid bytes one by one).
---@param s string
---@return std.iter.iterator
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

--- The bytes of a string, as numbers.
---@param s string
---@return std.iter.iterator
function iter.bytes(s)
    if type(s) ~= "string" then error("bad argument #1 to 'bytes' (string expected)", 2) end
    local i = 0
    return new(function()
        i = i + 1
        return s:byte(i)
    end)
end

--- The pieces of `s` between occurrences of `sep` (plain text).
---
--- ```lua
--- iter.split("a,b,,c", ","):collect()   --> {"a", "b", "", "c"}
--- ```
---@param s string
---@param sep string
---@return std.iter.iterator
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

--- Wraps a Lua iterator (the three values a generic `for` takes).
---
--- ```lua
--- iter.from(io.lines("notes.txt")):filter(nonempty):count()
--- iter.from(pairs(t)):collect()
--- ```
---@param fn function
---@param state? any
---@param control? any
---@return std.iter.iterator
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

--- `value` repeated `n` times (default forever).
---@param value any
---@param n? integer
---@return std.iter.iterator
function iter.rep(value, n)
    if n ~= nil then check_count(n, 2, "rep") end
    local i = 0
    return new(function()
        i = i + 1
        if n and i > n then return nil end
        return value
    end)
end

--- The items of a list, over and over (an empty list: nothing).
---@param list any[]
---@return std.iter.iterator
function iter.cycle(list)
    if type(list) ~= "table" then error("bad argument #1 to 'cycle' (table expected)", 2) end
    local i = 0
    return new(function()
        if #list == 0 then return nil end
        i = i % #list + 1
        return list[i]
    end)
end

--- The values of each source (iterators or lists) one after the other.
---@param ... std.iter.iterator|any[]
---@return std.iter.iterator
function iter.chain(...)
    local sources = {...}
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

--- Tuples of the first value of each source, until one ends.
---
--- ```lua
--- iter.zip({1, 2, 3}, {"a", "b"}):to_map()   --> {[1] = "a", [2] = "b"}
--- ```
---@param ... std.iter.iterator|any[]
---@return std.iter.iterator
function iter.zip(...)
    local n = select("#", ...)
    local sources = {...}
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

--- Each step's values through `fn` (which may return several).
---@param fn fun(...): ...
---@return std.iter.iterator
function Iter:map(fn)
    check_function(fn, 1, "map")
    local nxt = self._next
    local function apply(...)
        if (...) == nil then return nil end
        return fn(...)
    end
    return new(function() return apply(nxt()) end)
end

--- Only the steps where `fn(...)` is true.
---@param fn fun(...): any
---@return std.iter.iterator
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

--- Each value through `fn`, which returns an iterator, a list or nil
--- (nothing); their values are yielded in turn.
---@param fn fun(...): (std.iter.iterator|any[]|nil)
---@return std.iter.iterator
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

--- The first `n` steps (the source is not pulled after them).
---@param n integer
---@return std.iter.iterator
function Iter:take(n)
    check_count(n, 1, "take")
    local nxt, count = self._next, 0
    return new(function()
        if count >= n then return nil end
        count = count + 1
        return nxt()
    end)
end

--- Every step after the first `n`.
---@param n integer
---@return std.iter.iterator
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

--- Steps while `fn(...)` is true; the first false one ends it.
---@param fn fun(...): any
---@return std.iter.iterator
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

--- Skips steps while `fn(...)` is true, then yields everything.
---@param fn fun(...): any
---@return std.iter.iterator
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

--- The step's position (from 1) before its values.
---@return std.iter.iterator
function Iter:enumerate()
    local nxt, i = self._next, 0
    local function number(...)
        if (...) == nil then return nil end
        i = i + 1
        return i, ...
    end
    return new(function() return number(nxt()) end)
end

--- Lists of `n` first values (the last may be shorter).
---@param n integer
---@return std.iter.iterator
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

--- Sliding windows: lists of `n` consecutive first values.
---@param n integer
---@return std.iter.iterator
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
        return {unpack(window, 1, n)}
    end)
end

--- Steps whose first value was not seen before.
---@return std.iter.iterator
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

--- Calls `fn(...)` for each step and passes the values on.
---@param fn fun(...)
---@return std.iter.iterator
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

--- The first value of every step, as a list.
---@return any[]
function Iter:collect()
    local out = {}
    for v in self do out[#out + 1] = v end
    return out
end

--- A table from steps of two values (key, value).
---@return table
function Iter:to_map()
    local out = {}
    for k, v in self do out[k] = v end
    return out
end

--- Folds with `fn(acc, ...)`; without `init`, the first value starts (an
--- empty iterator then gives nil).
---@param fn fun(acc: any, ...): any
---@param init? any
---@return any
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

--- The sum of the first values (0 when empty).
---@return number
function Iter:sum()
    local total = 0
    for v in self do total = total + v end
    return total
end

--- The number of steps.
---@return integer
function Iter:count()
    local n = 0
    for _ in self do n = n + 1 end
    return n
end

--- The values of the first step (nil when empty).
---@return ...
function Iter:first()
    return self._next()
end

--- The first value of the last step.
---@return any
function Iter:last()
    local last
    for v in self do last = v end
    return last
end

--- The values of the `n`-th step.
---@param n integer
---@return ...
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

--- The smallest first value, or the one with the smallest `key(v)`.
---@param key? fun(v: any): any
---@return any
function Iter:min(key)
    return extreme(self, key, function(a, b) return a < b end)
end

--- The largest first value, or the one with the largest `key(v)`.
---@param key? fun(v: any): any
---@return any
function Iter:max(key)
    return extreme(self, key, function(a, b) return a > b end)
end

--- Whether `fn(...)` is true for some step (stops at the first).
---@param fn fun(...): any
---@return boolean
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

--- Whether `fn(...)` is true for every step (stops at the first false).
---@param fn fun(...): any
---@return boolean
function Iter:all(fn)
    check_function(fn, 1, "all")
    return not self:any(function(...) return not fn(...) end)
end

--- Calls `fn(...)` for every step.
---@param fn fun(...)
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

--- The first values joined with `sep` (through `tostring`).
---@param sep? string
---@return string
function Iter:join(sep)
    local parts = {}
    for v in self do parts[#parts + 1] = tostring(v) end
    return table.concat(parts, sep or "")
end

return iter
