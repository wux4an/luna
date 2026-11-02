-- @std.tablex: table helpers (internals/specs/std-tablex.md). Functions return
-- new tables and never change their arguments (except `set`); a "list" is
-- a table with keys exactly 1..n.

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

--- The keys of a table, sorted: numbers, then strings, then booleans,
--- then others.
---
--- ```lua
--- tablex.keys({b = 1, a = 2})   --> {"a", "b"}
--- ```
---@param t table
---@return any[]
function tablex.keys(t)
  check_table(t, 1, "keys")
  local keys = {}
  for k in pairs(t) do keys[#keys + 1] = k end
  table.sort(keys, key_less)
  return keys
end

--- The values, in the order of `keys`.
---@param t table
---@return any[]
function tablex.values(t)
  check_table(t, 1, "values")
  local out = {}
  for i, k in ipairs(tablex.keys(t)) do out[i] = t[k] end
  return out
end

--- `{key, value}` pairs, in the order of `keys`.
---@param t table
---@return {[1]: any, [2]: any}[]
function tablex.items(t)
  check_table(t, 1, "items")
  local out = {}
  for i, k in ipairs(tablex.keys(t)) do out[i] = { k, t[k] } end
  return out
end

--- The number of keys.
---@param t table
---@return integer
function tablex.size(t)
  check_table(t, 1, "size")
  local n = 0
  for _ in pairs(t) do n = n + 1 end
  return n
end

--- Whether the table has no keys.
---@param t table
---@return boolean
function tablex.is_empty(t)
  check_table(t, 1, "is_empty")
  return next(t) == nil
end

--- Whether the keys are exactly 1..n (an empty table is a list).
---@param t table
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

--- Applies `fn(value, key)`: a list gives a list, a map a map with the
--- same keys.
---
--- ```lua
--- tablex.map({1, 2, 3}, function(x) return x * 2 end)   --> {2, 4, 6}
--- ```
---@param t table
---@param fn fun(value: any, key: any): any
---@return table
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

--- The entries where `fn(value, key)` is true: a list gives a list (in
--- order), a map a map.
---@param t table
---@param fn fun(value: any, key: any): any
---@return table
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

--- Folds the values (in key order) with `fn(acc, value, key)`. Without
--- `init`, the first value starts; an empty table then raises.
---
--- ```lua
--- tablex.reduce({1, 2, 3}, function(acc, x) return acc + x end, 0)   --> 6
--- ```
---@param t table
---@param fn fun(acc: any, value: any, key: any): any
---@param init? any
---@return any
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

--- The first value (in key order) where `fn(value, key)` is true, and its
--- key.
---@param t table
---@param fn fun(value: any, key: any): any
---@return any value
---@return any key
function tablex.find(t, fn)
  check_table(t, 1, "find")
  check_function(fn, 2, "find")
  for _, k in ipairs(ordered(t)) do
    if fn(t[k], k) then return t[k], k end
  end
  return nil
end

--- Whether `fn(value, key)` is true for some entry.
---@param t table
---@param fn fun(value: any, key: any): any
---@return boolean
function tablex.any(t, fn)
  check_table(t, 1, "any")
  check_function(fn, 2, "any")
  for k, v in pairs(t) do
    if fn(v, k) then return true end
  end
  return false
end

--- Whether `fn(value, key)` is true for every entry.
---@param t table
---@param fn fun(value: any, key: any): any
---@return boolean
function tablex.all(t, fn)
  check_table(t, 1, "all")
  check_function(fn, 2, "all")
  for k, v in pairs(t) do
    if not fn(v, k) then return false end
  end
  return true
end

--- The number of entries where `fn(value, key)` is true.
---@param t table
---@param fn fun(value: any, key: any): any
---@return integer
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

--- A copy: shallow, or `opts.deep` (shared tables and cycles are kept as
--- in the original); `opts.metatables` copies metatables too (shared,
--- not copied).
---
--- ```lua
--- # local config = {server = {tls = {cert = "cert.pem"}}}
--- # local people = {{name = "Ana", age = 30, city = "Lima"}, {name = "Bo", age = 25, city = "Quito"}}
--- # local defaults, overrides = {a = {b = 1, c = 2}}, {a = {c = 3}}
--- local copy = tablex.copy(config, {deep = true})
--- ```
---@param t table
---@param opts? {deep?: boolean, metatables?: boolean}
---@return table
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

--- Deep equality: the same keys with equal values, cycles handled,
--- metatables ignored, NaN equal to NaN.
---
--- ```lua
--- tablex.equal({a = {1}}, {a = {1}})   --> true
--- ```
---@param a any
---@param b any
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

-- Merges the tables of `...` into a new one; `deep` merges nested maps.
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

--- A new table with the entries of every argument, later ones winning
--- (nested tables are copied, not shared).
---
--- ```lua
--- tablex.merge({a = 1}, {b = 2})   --> {a = 1, b = 2}
--- ```
---@param ... table
---@return table
function tablex.merge(...)
  return merge("merge", false, ...)
end

--- Like `merge`, but nested maps are merged too (lists and other values
--- are replaced).
---
--- ```lua
--- # local config = {server = {tls = {cert = "cert.pem"}}}
--- # local people = {{name = "Ana", age = 30, city = "Lima"}, {name = "Bo", age = 25, city = "Quito"}}
--- # local defaults, overrides = {a = {b = 1, c = 2}}, {a = {c = 3}}
--- tablex.deep_merge(defaults, overrides)
--- ```
---@param ... table
---@return table
function tablex.deep_merge(...)
  return merge("deep_merge", true, ...)
end

-- --- lists ------------------------------------------------------------------

--- Items `i` to `j` (default the end); negative indexes count from the
--- end.
---
--- ```lua
--- tablex.slice({1, 2, 3, 4}, 2, -2)   --> {2, 3}
--- ```
---@param list any[]
---@param i integer
---@param j? integer
---@return any[]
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

--- The items in reverse order.
---@param list any[]
---@return any[]
function tablex.reverse(list)
  check_table(list, 1, "reverse")
  local out, n = {}, #list
  for i = 1, n do out[i] = list[n - i + 1] end
  return out
end

--- Nested lists made flat, all levels or `depth` of them.
---
--- ```lua
--- tablex.flatten({1, {2, {3}}})   --> {1, 2, 3}
--- ```
---@param list any[]
---@param depth? integer
---@return any[]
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

--- The items without repeats (by value, or by `key`: a field name or a
--- function), first occurrence kept.
---@param list any[]
---@param key? string|fun(item: any): any
---@return any[]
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

--- Lists of the items at each position, as long as the shortest list.
---
--- ```lua
--- tablex.zip({1, 2}, {"a", "b"})   --> {{1, "a"}, {2, "b"}}
--- ```
---@param ... any[]
---@return any[][]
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

--- The items in lists of `n` (the last may be shorter).
---@param list any[]
---@param n integer
---@return any[][]
function tablex.chunk(list, n)
  check_table(list, 1, "chunk")
  if type(n) ~= "number" or n < 1 or n ~= math.floor(n) then
    error("bad argument #2 to 'chunk' (positive integer expected)", 2)
  end
  local out = {}
  for i = 1, #list, n do out[#out + 1] = tablex.slice(list, i, i + n - 1) end
  return out
end

--- Two lists: the items where `fn(item)` is true, and the others.
---@param list any[]
---@param fn fun(item: any, index: integer): any
---@return any[] yes
---@return any[] no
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

--- The items grouped by `key` (a field name or a function), each group in
--- order.
---
--- ```lua
--- # local config = {server = {tls = {cert = "cert.pem"}}}
--- # local people = {{name = "Ana", age = 30, city = "Lima"}, {name = "Bo", age = 25, city = "Quito"}}
--- # local defaults, overrides = {a = {b = 1, c = 2}}, {a = {c = 3}}
--- tablex.group_by(people, "city")   --> {Lima = {…}, Quito = {…}}
--- ```
---@param list any[]
---@param key string|fun(item: any): any
---@return table<any, any[]>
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

--- The items by `key`; for repeated keys the last wins.
---@param list any[]
---@param key string|fun(item: any): any
---@return table<any, any>
function tablex.index_by(list, key)
  check_table(list, 1, "index_by")
  local get = key_of(key, 2, "index_by")
  local out = {}
  for i = 1, #list do out[get(list[i])] = list[i] end
  return out
end

--- How many items have each `key`.
---@param list any[]
---@param key string|fun(item: any): any
---@return table<any, integer>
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

--- A new list sorted by `key` (a field name or a function), stable: items
--- with equal keys keep their order. `opts.reverse` sorts descending
--- (still stable).
---
--- ```lua
--- # local config = {server = {tls = {cert = "cert.pem"}}}
--- # local people = {{name = "Ana", age = 30, city = "Lima"}, {name = "Bo", age = 25, city = "Quito"}}
--- # local defaults, overrides = {a = {b = 1, c = 2}}, {a = {c = 3}}
--- tablex.sort_by(people, "age")
--- ```
---@param list any[]
---@param key string|fun(item: any): any
---@param opts? {reverse?: boolean}
---@return any[]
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

--- Values become keys and keys values.
---@param t table
---@return table
function tablex.invert(t)
  check_table(t, 1, "invert")
  local out = {}
  for k, v in pairs(t) do out[v] = k end
  return out
end

--- Only the given keys (those present).
---@param t table
---@param keys any[]
---@return table
function tablex.pick(t, keys)
  check_table(t, 1, "pick")
  check_table(keys, 2, "pick")
  local out = {}
  for _, k in ipairs(keys) do out[k] = t[k] end
  return out
end

--- Every key but the given ones.
---@param t table
---@param keys any[]
---@return table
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

--- The value at a path (`"a.b.c"`, numbers as indexes, or a list of
--- keys), or `nil` when a step is missing.
---
--- ```lua
--- # local config = {server = {tls = {cert = "cert.pem"}}}
--- # local people = {{name = "Ana", age = 30, city = "Lima"}, {name = "Bo", age = 25, city = "Quito"}}
--- # local defaults, overrides = {a = {b = 1, c = 2}}, {a = {c = 3}}
--- tablex.get(config, "server.tls.cert")
--- ```
---@param t table
---@param path string|any[]
---@return any
function tablex.get(t, path)
  check_table(t, 1, "get")
  local node = t
  for _, k in ipairs(split_path(path, 2, "get")) do
    if type(node) ~= "table" then return nil end
    node = node[k]
  end
  return node
end

--- Sets the value at a path, creating missing tables; raises when a step
--- is not a table. Changes `t` and returns it.
---@param t table
---@param path string|any[]
---@param value any
---@return table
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
