-- Helpers for tables: keys and values, functional operations over lists and
-- maps, deep copies and equality, merging, slicing, grouping and a stable
-- sort, all of them pure (see below).
--
-- A list is a table whose keys are exactly 1 to n; any other table is a map.
-- Functions return tables of their own and never change their arguments, except
-- [`set`]. An argument of the wrong type raises.
--
-- # Examples
--
-- ```lua
-- local people = {
--   { name = "Ana", age = 30, city = "Lima" },
--   { name = "Bo", age = 25, city = "Quito" },
-- }
-- tablex.map(tablex.sort_by(people, "age"), function(p) return p.name end) --> {"Bo", "Ana"}
-- ```
--
-- # Topics
--
-- ## Keys and values
-- - [`keys`]
-- - [`values`]
-- - [`items`]
-- - [`size`]
-- - [`is_empty`]
-- - [`is_list`]
--
-- ## Functional operations
-- - [`map`]
-- - [`filter`]
-- - [`reduce`]
-- - [`find`]
-- - [`any`]
-- - [`all`]
-- - [`count`]
--
-- ## Copying and comparing
-- - [`copy`]
-- - [`equal`]
-- - [`merge`]
-- - [`deep_merge`]
--
-- ## Lists
-- - [`slice`]
-- - [`reverse`]
-- - [`flatten`]
-- - [`unique`]
-- - [`zip`]
-- - [`chunk`]
-- - [`partition`]
--
-- ## Grouping and sorting
-- - [`group_by`]
-- - [`index_by`]
-- - [`count_by`]
-- - [`sort_by`]
--
-- ## Maps and paths
-- - [`invert`]
-- - [`pick`]
-- - [`omit`]
-- - [`get`]
-- - [`set`]

-- (Developer notes: a Lua module with no native core; internals/specs/std-tablex.md.)

---@class std.tablex
local tablex = {}

local function check_table(value, n, func)
  if type(value) ~= "table" then
    error(("bad argument #%d to '%s' (table expected, got %s)"):format(n, func, type(value)), 3)
  end
end

local function check_function(value, n, func)
  if type(value) ~= "function" then
    error(("bad argument #%d to '%s' (function expected, got %s)"):format(n, func, type(value)), 3)
  end
end

-- A key function from a field name or a function.
local function key_of(key, n, func)
  if type(key) == "function" then return key end
  if key == nil then return function(v) return v end end
  if type(key) ~= "string" and type(key) ~= "number" then
    error(("bad argument #%d to '%s' (field name or function expected, got %s)"):format(n, func, type(key)), 3)
  end
  return function(v) return v[key] end
end

-- --- keys and shape -----------------------------------------------------------

local RANK = { number = 1, string = 2, boolean = 3 }

-- The order of keys: numbers, strings, booleans, then others by type and
-- tostring (as fmt.inspect).
local function key_less(a, b)
  local ta, tb = type(a), type(b)
  if ta ~= tb then
    local ra, rb = RANK[ta] or 4, RANK[tb] or 4
    if ra ~= rb then return ra < rb end
    return ta < tb
  end
  if ta == "number" or ta == "string" then return a < b end
  if ta == "boolean" then return not a and b end
  return tostring(a) < tostring(b)
end

--- Returns the keys of `t`, sorted: numbers, then strings, then booleans,
--- then the other keys.
---
--- # Examples
---
--- ```lua
--- tablex.keys({ b = 1, a = 2 }) --> {"a", "b"}
--- tablex.keys({ "x", "y", extra = true }) --> {1, 2, "extra"}
--- ```
---
--- # Raises
---
--- Raises if `t` is not a table.
---
--- ```lua should-raise
--- tablex.keys("ab")
--- ```
---@param t table the table to read
---@return any[] keys the keys, in order
function tablex.keys(t)
  check_table(t, 1, "keys")
  local keys = {}
  for k in pairs(t) do keys[#keys + 1] = k end
  table.sort(keys, key_less)
  return keys
end

--- Returns the values of `t`, in the order of [`keys`].
---
--- # Examples
---
--- ```lua
--- tablex.values({ b = 1, a = 2 }) --> {2, 1}
--- ```
---@param t table the table to read
---@return any[] values the values, in the order of the keys
function tablex.values(t)
  check_table(t, 1, "values")
  local out = {}
  for i, k in ipairs(tablex.keys(t)) do out[i] = t[k] end
  return out
end

--- Returns the `{key, value}` pairs of `t`, in the order of [`keys`].
---
--- # Examples
---
--- ```lua
--- tablex.items({ b = 1, a = 2 }) --> {{"a", 2}, {"b", 1}}
--- ```
---@param t table the table to read
---@return {[1]: any, [2]: any}[] items the pairs, in the order of the keys
function tablex.items(t)
  check_table(t, 1, "items")
  local out = {}
  for i, k in ipairs(tablex.keys(t)) do out[i] = { k, t[k] } end
  return out
end

--- Returns the number of keys in `t`.
---
--- # Examples
---
--- ```lua
--- tablex.size({ 1, 2, x = 3 }) --> 3
--- ```
---@param t table the table to count
---@return integer count the number of keys
function tablex.size(t)
  check_table(t, 1, "size")
  local n = 0
  for _ in pairs(t) do n = n + 1 end
  return n
end

--- Returns `true` if `t` has no keys.
---
--- # Examples
---
--- ```lua
--- tablex.is_empty({}) --> true
--- tablex.is_empty({ false }) --> false
--- ```
---@param t table the table to test
---@return boolean
function tablex.is_empty(t)
  check_table(t, 1, "is_empty")
  return next(t) == nil
end

--- Returns `true` if the keys of `t` are exactly 1 to n. An empty table is a list.
---
--- # Examples
---
--- ```lua
--- tablex.is_list({ "a", "b" }) --> true
--- tablex.is_list({ a = 1 }) --> false
--- tablex.is_list({}) --> true
--- ```
---@param t table the table to test
---@return boolean
function tablex.is_list(t)
  check_table(t, 1, "is_list")
  local n = 0
  for k in pairs(t) do
    if type(k) ~= "number" or k < 1 or k ~= math.floor(k) then return false end
    n = n + 1
  end
  for i = 1, n do
    if t[i] == nil then return false end
  end
  return true
end

-- --- functional -----------------------------------------------------------------

--- Applies `fn(value, key)` to each entry. A list gives a list, and a map gives
--- a map with the same keys.
---
--- # Examples
---
--- ```lua
--- tablex.map({ 1, 2, 3 }, function(x) return x * 2 end) --> {2, 4, 6}
--- tablex.map({ a = 1 }, function(v, k) return k .. v end) --> {a = "a1"}
--- ```
---
--- # Raises
---
--- Raises if `fn` is not a function.
---
--- ```lua should-raise
--- tablex.map({ 1 }, 1)
--- ```
---@param t table the table to map
---@param fn fun(value: any, key: any): any the function applied to each entry
---@return table mapped the table with the results
function tablex.map(t, fn)
  check_table(t, 1, "map")
  check_function(fn, 2, "map")
  local out = {}
  if tablex.is_list(t) then
    for i = 1, #t do out[i] = fn(t[i], i) end
  else
    for k, v in pairs(t) do out[k] = fn(v, k) end
  end
  return out
end

--- Keeps the entries where `fn(value, key)` is true. A list gives a list, in
--- order, and a map gives a map.
---
--- # Examples
---
--- ```lua
--- tablex.filter({ 1, 2, 3, 4 }, function(x) return x % 2 == 0 end) --> {2, 4}
--- tablex.filter({ a = 1, b = 2 }, function(v) return v > 1 end) --> {b = 2}
--- ```
---@param t table the table to filter
---@param fn fun(value: any, key: any): any the test of each entry
---@return table kept the entries that pass the test
function tablex.filter(t, fn)
  check_table(t, 1, "filter")
  check_function(fn, 2, "filter")
  local out = {}
  if tablex.is_list(t) then
    for i = 1, #t do
      if fn(t[i], i) then out[#out + 1] = t[i] end
    end
  else
    for k, v in pairs(t) do
      if fn(v, k) then out[k] = v end
    end
  end
  return out
end

-- The entries of a table in a defined order: a list's indexes, a map's
-- sorted keys.
local function ordered(t)
  if tablex.is_list(t) then
    local keys = {}
    for i = 1, #t do keys[i] = i end
    return keys
  end
  return tablex.keys(t)
end

--- Folds the values, in key order, with `fn(acc, value, key)`. Without `init`,
--- the first value starts the fold, and an empty table raises.
---
--- # Examples
---
--- ```lua
--- tablex.reduce({ 1, 2, 3 }, function(acc, x) return acc + x end, 0) --> 6
--- tablex.reduce({ 1, 2, 3 }, function(acc, x) return acc * x end) --> 6
--- ```
---
--- # Raises
---
--- Raises if `t` is empty and `init` is not given.
---
--- ```lua should-raise
--- tablex.reduce({}, function(acc, x) return acc + x end)
--- ```
---@param t table the table to fold
---@param fn fun(acc: any, value: any, key: any): any the function that combines the accumulator and an entry
---@param init? any the starting value; the first value of `t` when omitted
---@return any acc the folded value
function tablex.reduce(t, fn, init)
  check_table(t, 1, "reduce")
  check_function(fn, 2, "reduce")
  local keys = ordered(t)
  local acc, start = init, 1
  if init == nil then
    if #keys == 0 then error("tablex.reduce: empty table and no initial value", 2) end
    acc, start = t[keys[1]], 2
  end
  for i = start, #keys do acc = fn(acc, t[keys[i]], keys[i]) end
  return acc
end

--- Returns the first value, in key order, where `fn(value, key)` is true, and
--- its key. Returns `nil` when no entry passes.
---
--- # Examples
---
--- ```lua
--- local value, key = tablex.find({ 5, 8, 9 }, function(x) return x % 2 == 0 end)
--- value --> 8
--- key --> 2
--- ```
---@param t table the table to search
---@param fn fun(value: any, key: any): any the test of each entry
---@return any value the value found
---@return any key the key of the value
function tablex.find(t, fn)
  check_table(t, 1, "find")
  check_function(fn, 2, "find")
  for _, k in ipairs(ordered(t)) do
    if fn(t[k], k) then return t[k], k end
  end
  return nil
end

--- Returns `true` if `fn(value, key)` is true for some entry.
---
--- # Examples
---
--- ```lua
--- tablex.any({ 1, 2 }, function(x) return x > 1 end) --> true
--- tablex.any({}, function() return true end) --> false
--- ```
---@param t table the table to test
---@param fn fun(value: any, key: any): any the test of each entry
---@return boolean
function tablex.any(t, fn)
  check_table(t, 1, "any")
  check_function(fn, 2, "any")
  for k, v in pairs(t) do
    if fn(v, k) then return true end
  end
  return false
end

--- Returns `true` if `fn(value, key)` is true for every entry. An empty table
--- gives `true`.
---
--- # Examples
---
--- ```lua
--- tablex.all({ 2, 4 }, function(x) return x % 2 == 0 end) --> true
--- tablex.all({}, function() return false end) --> true
--- ```
---@param t table the table to test
---@param fn fun(value: any, key: any): any the test of each entry
---@return boolean
function tablex.all(t, fn)
  check_table(t, 1, "all")
  check_function(fn, 2, "all")
  for k, v in pairs(t) do
    if not fn(v, k) then return false end
  end
  return true
end

--- Returns how many entries `fn(value, key)` is true for.
---
--- # Examples
---
--- ```lua
--- tablex.count({ 1, 2, 3, 4 }, function(x) return x > 2 end) --> 2
--- ```
---@param t table the table to count in
---@param fn fun(value: any, key: any): any the test of each entry
---@return integer count the entries that pass the test
function tablex.count(t, fn)
  check_table(t, 1, "count")
  check_function(fn, 2, "count")
  local n = 0
  for k, v in pairs(t) do
    if fn(v, k) then n = n + 1 end
  end
  return n
end

-- --- copy, equal, merge --------------------------------------------------------

--- The options of [`copy`].
---@class std.tablex.copy_options
---@field deep? boolean copies nested tables too; default `false`
---@field metatables? boolean gives the copy the same metatable; default `false`

--- Returns a copy of `t`: shallow, or deep with `opts.deep`.
---
--- With `deep`, a table shared inside `t` is copied once, so the copy keeps
--- the sharing and any cycle. With `metatables`, the copy gets the same
--- metatable, which is shared, not copied.
---
--- # Examples
---
--- ```lua
--- local config = { server = { port = 8080 } }
--- local copy = tablex.copy(config, { deep = true })
--- copy.server.port = 9090
--- config.server.port --> 8080
--- ```
---
--- Without `deep`, the nested tables are shared:
---
--- ```lua
--- local config = { server = { port = 8080 } }
--- tablex.copy(config).server == config.server --> true
--- ```
---
--- # Raises
---
--- Raises if `t` is not a table.
---
--- ```lua should-raise
--- tablex.copy(1)
--- ```
---@param t table the table to copy
---@param opts? std.tablex.copy_options
---@return table copy the copy
function tablex.copy(t, opts)
  check_table(t, 1, "copy")
  local deep = opts and opts.deep
  local metatables = opts and opts.metatables
  local copies = {}
  local function copy(src)
    if copies[src] then return copies[src] end
    local dst = {}
    copies[src] = dst
    for k, v in pairs(src) do
      if deep and type(v) == "table" then v = copy(v) end
      if deep and type(k) == "table" then k = copy(k) end
      dst[k] = v
    end
    if metatables then setmetatable(dst, getmetatable(src)) end
    return dst
  end
  return copy(t)
end

--- Returns `true` if `a` and `b` are deeply equal: the same keys with equal
--- values.
---
--- Cycles are handled, metatables are ignored, and `NaN` equals `NaN`.
---
--- # Examples
---
--- ```lua
--- tablex.equal({ a = { 1 } }, { a = { 1 } }) --> true
--- tablex.equal({ 1 }, { 1, 2 }) --> false
--- tablex.equal(0 / 0, 0 / 0) --> true
--- ```
---@param a any the first value
---@param b any the second value
---@return boolean
function tablex.equal(a, b)
  local seen = {}
  local function equal(x, y)
    if x == y then return true end
    if type(x) == "number" and type(y) == "number" then return x ~= x and y ~= y end
    if type(x) ~= "table" or type(y) ~= "table" then return false end
    seen[x] = seen[x] or {}
    if seen[x][y] then return true end
    seen[x][y] = true
    for k, v in pairs(x) do
      local w = rawget(y, k)
      if w == nil or not equal(v, w) then return false end
    end
    for k in pairs(y) do
      if rawget(x, k) == nil then return false end
    end
    return true
  end
  return equal(a, b)
end

-- Merges the tables of `...` into one table; `deep` merges nested maps.
local function merge(func, deep, ...)
  local function merge_into(dst, src)
    for k, v in pairs(src) do
      local current = dst[k]
      if deep and type(v) == "table" and type(current) == "table"
        and not tablex.is_list(v) and not tablex.is_list(current) then
        dst[k] = merge_into(current, v)
      elseif type(v) == "table" then
        dst[k] = tablex.copy(v, { deep = true })
      else
        dst[k] = v
      end
    end
    return dst
  end
  local out = {}
  for i = 1, select("#", ...) do
    local t = select(i, ...)
    check_table(t, i, func)
    merge_into(out, t)
  end
  return out
end

--- Returns a table with the entries of every argument. Later tables win.
---
--- Nested tables are copied, not shared.
---
--- # Examples
---
--- ```lua
--- tablex.merge({ a = 1 }, { b = 2 }) --> {a = 1, b = 2}
--- tablex.merge({ a = 1 }, { a = 2 }).a --> 2
--- ```
---
--- # Raises
---
--- Raises if an argument is not a table.
---
--- ```lua should-raise
--- tablex.merge({}, 1)
--- ```
---@param ... table the tables to merge, the later ones winning
---@return table merged the table with the entries of all of them
function tablex.merge(...)
  return merge("merge", false, ...)
end

--- Returns a table like [`merge`], but nested maps are merged too. Lists
--- and other values are replaced.
---
--- # Examples
---
--- ```lua
--- local defaults = { server = { host = "localhost", port = 8080 } }
--- local merged = tablex.deep_merge(defaults, { server = { port = 9090 } })
--- merged.server --> {host = "localhost", port = 9090}
--- ```
---
--- A list is replaced, not merged:
---
--- ```lua
--- tablex.deep_merge({ tags = { "a", "b" } }, { tags = { "c" } }).tags --> {"c"}
--- ```
---
--- # Raises
---
--- Raises if an argument is not a table.
---
--- ```lua should-raise
--- tablex.deep_merge({}, "x")
--- ```
---@param ... table the tables to merge, the later ones winning
---@return table merged the table with the entries of all of them
function tablex.deep_merge(...)
  return merge("deep_merge", true, ...)
end

-- --- lists ------------------------------------------------------------------

--- Returns the items from `i` to `j`. `j` defaults to the end. Negative
--- indexes count from the end.
---
--- # Examples
---
--- ```lua
--- tablex.slice({ 1, 2, 3, 4 }, 2, -2) --> {2, 3}
--- tablex.slice({ 1, 2, 3 }, 2) --> {2, 3}
--- ```
---@param list any[] the list to slice
---@param i integer the first index
---@param j? integer the last index; the end of the list when omitted
---@return any[] items the items from `i` to `j`
function tablex.slice(list, i, j)
  check_table(list, 1, "slice")
  local n = #list
  i = i or 1
  j = j or n
  if i < 0 then i = n + i + 1 end
  if j < 0 then j = n + j + 1 end
  if i < 1 then i = 1 end
  if j > n then j = n end
  local out = {}
  for k = i, j do out[#out + 1] = list[k] end
  return out
end

--- Returns the items in reverse order.
---
--- # Examples
---
--- ```lua
--- tablex.reverse({ 1, 2, 3 }) --> {3, 2, 1}
--- ```
---@param list any[] the list to reverse
---@return any[] items the items, last first
function tablex.reverse(list)
  check_table(list, 1, "reverse")
  local out, n = {}, #list
  for i = 1, n do out[i] = list[n - i + 1] end
  return out
end

--- Returns the nested lists of `list` made flat: all levels, or `depth` levels.
---
--- # Examples
---
--- ```lua
--- tablex.flatten({ 1, { 2, { 3 } } }) --> {1, 2, 3}
--- tablex.flatten({ 1, { 2, { 3 } } }, 1) --> {1, 2, {3}}
--- ```
---@param list any[] the list to flatten
---@param depth? integer how many levels to flatten; all of them when omitted
---@return any[] items the flat list
function tablex.flatten(list, depth)
  check_table(list, 1, "flatten")
  local out = {}
  local function walk(t, level)
    for i = 1, #t do
      local v = t[i]
      if type(v) == "table" and (depth == nil or level < depth) and tablex.is_list(v) then
        walk(v, level + 1)
      else
        out[#out + 1] = v
      end
    end
  end
  walk(list, 0)
  return out
end

--- Returns the items without repeats, keeping the first occurrence.
---
--- Items are compared by value, or by `key`: a field name or a function.
---
--- # Examples
---
--- ```lua
--- tablex.unique({ 1, 2, 1, 3 }) --> {1, 2, 3}
--- #tablex.unique({ { id = 1 }, { id = 1 }, { id = 2 } }, "id") --> 2
--- ```
---
--- # Raises
---
--- Raises if `key` is neither a field name nor a function.
---
--- ```lua should-raise
--- tablex.unique({ 1 }, true)
--- ```
---@param list any[] the list to read
---@param key? string|fun(item: any): any the field name, or the function, that gives the key of an item
---@return any[] items the items without repeats
function tablex.unique(list, key)
  check_table(list, 1, "unique")
  local get = key_of(key, 2, "unique")
  local seen, out = {}, {}
  for i = 1, #list do
    local k = get(list[i])
    if k ~= k then k = seen end -- NaN: one entry
    if not seen[k] then
      seen[k] = true
      out[#out + 1] = list[i]
    end
  end
  return out
end

--- Returns rows that pair the items at each position, as long as the shortest
--- list.
---
--- # Examples
---
--- ```lua
--- tablex.zip({ 1, 2 }, { "a", "b" }) --> {{1, "a"}, {2, "b"}}
--- tablex.zip({ 1, 2, 3 }, { "a" }) --> {{1, "a"}}
--- ```
---
--- # Raises
---
--- Raises if an argument is not a table.
---
--- ```lua should-raise
--- tablex.zip({ 1 }, 2)
--- ```
---@param ... any[] the lists to pair
---@return any[][] rows one row per position
function tablex.zip(...)
  local lists = { ... }
  local n = math.huge
  for i, list in ipairs(lists) do
    check_table(list, i, "zip")
    if #list < n then n = #list end
  end
  if #lists == 0 then return {} end
  local out = {}
  for i = 1, n do
    local row = {}
    for j, list in ipairs(lists) do row[j] = list[i] end
    out[i] = row
  end
  return out
end

--- Returns the items in lists of `n` items each. The last list may be shorter.
---
--- # Examples
---
--- ```lua
--- tablex.chunk({ 1, 2, 3 }, 2) --> {{1, 2}, {3}}
--- ```
---
--- # Raises
---
--- Raises if `n` is not a positive integer.
---
--- ```lua should-raise
--- tablex.chunk({ 1 }, 0)
--- ```
---@param list any[] the list to split
---@param n integer the number of items in each list
---@return any[][] chunks the lists, in order
function tablex.chunk(list, n)
  check_table(list, 1, "chunk")
  if type(n) ~= "number" or n < 1 or n ~= math.floor(n) then
    error("bad argument #2 to 'chunk' (positive integer expected)", 2)
  end
  local out = {}
  for i = 1, #list, n do out[#out + 1] = tablex.slice(list, i, i + n - 1) end
  return out
end

--- Returns two lists: the items where `fn(item, index)` is true, and the others.
---
--- # Examples
---
--- ```lua
--- local big, small = tablex.partition({ 1, 2, 3 }, function(x) return x > 1 end)
--- big --> {2, 3}
--- small --> {1}
--- ```
---@param list any[] the list to split
---@param fn fun(item: any, index: integer): any the test of each item
---@return any[] yes the items where the test is true
---@return any[] no the other items
function tablex.partition(list, fn)
  check_table(list, 1, "partition")
  check_function(fn, 2, "partition")
  local yes, no = {}, {}
  for i = 1, #list do
    local target = fn(list[i], i) and yes or no
    target[#target + 1] = list[i]
  end
  return yes, no
end

--- Groups the items by `key`: a field name or a function. Each group keeps the
--- order of the items.
---
--- # Examples
---
--- ```lua
--- local people = {
---  { name = "Ana", city = "Lima" },
---  { name = "Bo", city = "Quito" },
---  { name = "Cy", city = "Lima" },
--- }
--- #tablex.group_by(people, "city").Lima --> 2
--- ```
---
--- # Raises
---
--- Raises if `key` is neither a field name nor a function.
---
--- ```lua should-raise
--- tablex.group_by({}, true)
--- ```
---@param list any[] the items to group
---@param key string|fun(item: any): any the field name, or the function, that gives the key of an item
---@return table<any, any[]> groups the groups, by key
function tablex.group_by(list, key)
  check_table(list, 1, "group_by")
  local get = key_of(key, 2, "group_by")
  local out = {}
  for i = 1, #list do
    local k = get(list[i])
    local group = out[k]
    if not group then
      group = {}
      out[k] = group
    end
    group[#group + 1] = list[i]
  end
  return out
end

--- Returns the items by `key`. For a key that repeats, the last item wins.
---
--- # Examples
---
--- ```lua
--- local people = { { name = "Ana", city = "Lima" }, { name = "Bo", city = "Quito" } }
--- tablex.index_by(people, "name").Bo.city --> "Quito"
--- ```
---@param list any[] the items to index
---@param key string|fun(item: any): any the field name, or the function, that gives the key of an item
---@return table<any, any> index the items, by key
function tablex.index_by(list, key)
  check_table(list, 1, "index_by")
  local get = key_of(key, 2, "index_by")
  local out = {}
  for i = 1, #list do out[get(list[i])] = list[i] end
  return out
end

--- Returns how many items have each `key`.
---
--- # Examples
---
--- ```lua
--- local people = { { city = "Lima" }, { city = "Quito" }, { city = "Lima" } }
--- tablex.count_by(people, "city").Lima --> 2
--- ```
---@param list any[] the items to count
---@param key string|fun(item: any): any the field name, or the function, that gives the key of an item
---@return table<any, integer> counts the number of items for each key
function tablex.count_by(list, key)
  check_table(list, 1, "count_by")
  local get = key_of(key, 2, "count_by")
  local out = {}
  for i = 1, #list do
    local k = get(list[i])
    out[k] = (out[k] or 0) + 1
  end
  return out
end

--- The options of [`sort_by`].
---@class std.tablex.sort_by_options
---@field reverse? boolean sorts from the largest key down; default `false`

--- Returns a list sorted by `key`: a field name or a function. The sort is
--- stable: items with equal keys keep their order.
---
--- With `reverse`, the list is sorted from the largest key down, and the order
--- of equal keys is still kept.
---
--- # Examples
---
--- ```lua
--- local people = { { name = "Ana", age = 30 }, { name = "Bo", age = 25 } }
--- tablex.sort_by(people, "age")[1].name --> "Bo"
--- tablex.sort_by(people, "age", { reverse = true })[1].name --> "Ana"
--- ```
---
--- # Raises
---
--- Raises if `key` is neither a field name nor a function.
---
--- ```lua should-raise
--- tablex.sort_by({}, {})
--- ```
---@param list any[] the items to sort
---@param key string|fun(item: any): any the field name, or the function, that gives the key of an item
---@param opts? std.tablex.sort_by_options
---@return any[] sorted a list with the same items
function tablex.sort_by(list, key, opts)
  check_table(list, 1, "sort_by")
  local get = key_of(key, 2, "sort_by")
  local reverse = opts and opts.reverse
  local n = #list
  local keys, items = {}, {}
  for i = 1, n do
    items[i] = i
    keys[i] = get(list[i])
  end
  local function less(a, b)
    if reverse then return keys[b] < keys[a] end
    return keys[a] < keys[b]
  end
  -- Bottom-up merge sort of indexes: stable.
  local src, dst = items, {}
  local width = 1
  while width < n do
    for lo = 1, n, 2 * width do
      local mid, hi = math.min(lo + width, n + 1), math.min(lo + 2 * width, n + 1)
      local i, j, k = lo, mid, lo
      while i < mid and j < hi do
        if less(src[j], src[i]) then
          dst[k], j = src[j], j + 1
        else
          dst[k], i = src[i], i + 1
        end
        k = k + 1
      end
      while i < mid do dst[k], i, k = src[i], i + 1, k + 1 end
      while j < hi do dst[k], j, k = src[j], j + 1, k + 1 end
    end
    src, dst = dst, src
    width = width * 2
  end
  local out = {}
  for i = 1, n do out[i] = list[src[i]] end
  return out
end

-- --- maps and paths -------------------------------------------------------------

--- Returns a table with the values of `t` as keys and its keys as values.
---
--- # Examples
---
--- ```lua
--- tablex.invert({ a = "x", b = "y" }) --> {x = "a", y = "b"}
--- ```
---@param t table the table to invert
---@return table inverted the table with keys and values swapped
function tablex.invert(t)
  check_table(t, 1, "invert")
  local out = {}
  for k, v in pairs(t) do out[v] = k end
  return out
end

--- Returns a table with the entries of `t` whose keys are in `keys`. Keys that
--- `t` lacks are not added.
---
--- # Examples
---
--- ```lua
--- tablex.pick({ a = 1, b = 2, c = 3 }, { "a", "c", "z" }) --> {a = 1, c = 3}
--- ```
---
--- # Raises
---
--- Raises if `keys` is not a table.
---
--- ```lua should-raise
--- tablex.pick({}, "a")
--- ```
---@param t table the table to read
---@param keys any[] the keys to keep
---@return table picked the table with the entries picked
function tablex.pick(t, keys)
  check_table(t, 1, "pick")
  check_table(keys, 2, "pick")
  local out = {}
  for _, k in ipairs(keys) do out[k] = t[k] end
  return out
end

--- Returns a table with every entry of `t` except those whose keys are in `keys`.
---
--- # Examples
---
--- ```lua
--- tablex.omit({ a = 1, b = 2, c = 3 }, { "b" }) --> {a = 1, c = 3}
--- ```
---
--- # Raises
---
--- Raises if `keys` is not a table.
---
--- ```lua should-raise
--- tablex.omit({}, "a")
--- ```
---@param t table the table to read
---@param keys any[] the keys to leave out
---@return table kept the table with the other entries
function tablex.omit(t, keys)
  check_table(t, 1, "omit")
  check_table(keys, 2, "omit")
  local skip = {}
  for _, k in ipairs(keys) do skip[k] = true end
  local out = {}
  for k, v in pairs(t) do
    if not skip[k] then out[k] = v end
  end
  return out
end

local function split_path(path, n, func)
  if type(path) == "table" then return path end
  if type(path) ~= "string" then
    error(("bad argument #%d to '%s' (path expected, got %s)"):format(n, func, type(path)), 3)
  end
  local keys = {}
  for part in path:gmatch("[^%.]+") do keys[#keys + 1] = tonumber(part) or part end
  return keys
end

--- Returns the value at `path`, or `nil` when a step of the path is missing.
---
--- A path is a string such as `"a.b.c"`, where a number is an index, or a list
--- of keys.
---
--- # Examples
---
--- ```lua
--- tablex.get({ server = { port = 8080 } }, "server.port") --> 8080
--- tablex.get({ "x", "y" }, "2") --> "y"
--- tablex.get({ tags = { "x" } }, { "tags", 1 }) --> "x"
--- tablex.get({}, "a.b") --> nil
--- ```
---
--- # Raises
---
--- Raises if `path` is neither a string nor a list of keys.
---
--- ```lua should-raise
--- tablex.get({}, 1)
--- ```
---@param t table the table to read
---@param path string|any[] the path, such as `"server.port"`, or a list of keys
---@return any value the value at the path, or `nil`
function tablex.get(t, path)
  check_table(t, 1, "get")
  local node = t
  for _, k in ipairs(split_path(path, 2, "get")) do
    if type(node) ~= "table" then return nil end
    node = node[k]
  end
  return node
end

--- Sets the value at `path`, creating the missing tables. Returns `t`, changed.
---
--- It raises when a step of the path is a value that is not a table.
---
--- # Examples
---
--- ```lua
--- local config = {}
--- tablex.set(config, "server.port", 8080)
--- config.server.port --> 8080
--- ```
---
--- # Raises
---
--- Raises if a step of `path` is a value that is not a table.
---
--- ```lua should-raise
--- tablex.set({ server = 80 }, "server.port", 8080)
--- ```
---@param t table the table to change
---@param path string|any[] the path, such as `"server.port"`, or a list of keys
---@param value any the value to set
---@return table t the same table, changed
function tablex.set(t, path, value)
  check_table(t, 1, "set")
  local keys = split_path(path, 2, "set")
  local node = t
  for i = 1, #keys - 1 do
    local k = keys[i]
    if node[k] == nil then node[k] = {} end
    if type(node[k]) ~= "table" then
      error(("tablex.set: %s is not a table"):format(table.concat(keys, ".", 1, i)), 2)
    end
    node = node[k]
  end
  node[keys[#keys]] = value
  return t
end

return tablex
