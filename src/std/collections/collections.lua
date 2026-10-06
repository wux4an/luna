-- @std.collections: data structures (docs/specs/std-collections.md). Every
-- one iterates in a defined order (insertion order, or front to back), so
-- output is deterministic. Ordered structures keep a doubly linked list in
-- tables: removal is O(1), nothing is shifted.
local class = require("@std.class")

---@class std.collections
local collections = {}

local function check_key(x, what)
    if x == nil then error(("collections: a %s cannot be nil"):format(what), 3) end
    if x ~= x then error(("collections: a %s cannot be NaN"):format(what), 3) end
end

-- --- an ordered set of keys (shared by Set, OrderedMap, LRUCache, Counter) ---

local function keys_new()
    return {n = 0, first = nil, last = nil, next = {}, prev = {}, has = {}}
end

local function keys_add(k, key)
    if k.has[key] then return false end
    k.has[key] = true
    k.prev[key] = k.last
    if k.last == nil then k.first = key else k.next[k.last] = key end
    k.last = key
    k.n = k.n + 1
    return true
end

local function keys_remove(k, key)
    if not k.has[key] then return false end
    local p, n = k.prev[key], k.next[key]
    if p == nil then k.first = n else k.next[p] = n end
    if n == nil then k.last = p else k.prev[n] = p end
    k.has[key], k.prev[key], k.next[key] = nil, nil, nil
    k.n = k.n - 1
    return true
end

local function keys_iter(k)
    local key, started = nil, false
    return function()
        if not started then
            started, key = true, k.first
        elseif key ~= nil then
            key = k.next[key]
        end
        return key
    end
end

-- --- Set ------------------------------------------------------------------

--- A set: `add`, `remove` and `has` in O(1), iteration in insertion order.
---@class std.collections.Set: std.class.Class
---@overload fun(items?: any[]): std.collections.Set
local Set = class("Set")
collections.Set = Set

function Set:init(items)
    self._keys = keys_new()
    for _, x in ipairs(items or {}) do self:add(x) end
end

--- Adds `x` (no effect if present); returns the set.
---@return std.collections.Set
function Set:add(x)
    check_key(x, "set element")
    keys_add(self._keys, x)
    return self
end

--- Removes `x`; returns whether it was there.
---@return boolean
function Set:remove(x) return keys_remove(self._keys, x) end

--- Whether `x` is in the set.
---@return boolean
function Set:has(x) return x ~= nil and self._keys.has[x] == true end

--- The number of elements.
---@return integer
function Set:len() return self._keys.n end

--- The elements, in insertion order.
---@return fun(): any
function Set:values() return keys_iter(self._keys) end

--- The elements as a list, in insertion order.
---@return any[]
function Set:to_list()
    local out = {}
    for x in self:values() do out[#out + 1] = x end
    return out
end

--- Elements in this set or any other (order: this set's, then new ones).
---@param ... std.collections.Set
---@return std.collections.Set
function Set:union(...)
    local out = Set(self:to_list())
    for i = 1, select("#", ...) do
        for x in select(i, ...):values() do out:add(x) end
    end
    return out
end

--- Elements in this set and in every other.
---@param ... std.collections.Set
---@return std.collections.Set
function Set:intersection(...)
    local others = {...}
    local out = Set()
    for x in self:values() do
        local all = true
        for _, o in ipairs(others) do
            if not o:has(x) then
                all = false
                break
            end
        end
        if all then out:add(x) end
    end
    return out
end

--- Elements in this set and in none of the others.
---@param ... std.collections.Set
---@return std.collections.Set
function Set:difference(...)
    local others = {...}
    local out = Set()
    for x in self:values() do
        local found = false
        for _, o in ipairs(others) do
            if o:has(x) then
                found = true
                break
            end
        end
        if not found then out:add(x) end
    end
    return out
end

--- Elements in exactly one of the two sets.
---@param other std.collections.Set
---@return std.collections.Set
function Set:symmetric_difference(other)
    return self:difference(other):union(other:difference(self))
end

--- Whether every element is in `other`.
---@param other std.collections.Set
---@return boolean
function Set:is_subset(other)
    for x in self:values() do
        if not other:has(x) then return false end
    end
    return true
end

--- Whether every element of `other` is in this set.
---@param other std.collections.Set
---@return boolean
function Set:is_superset(other) return other:is_subset(self) end

function Set.__eq(a, b) return a:len() == b:len() and a:is_subset(b) end

function Set:__tostring()
    local parts = {}
    for x in self:values() do parts[#parts + 1] = type(x) == "string" and ("%q"):format(x) or tostring(x) end
    return "Set{" .. table.concat(parts, ", ") .. "}"
end

-- --- OrderedMap -----------------------------------------------------------------

--- A map that remembers insertion order: `set`, `get`, `delete` in O(1).
---@class std.collections.OrderedMap: std.class.Class
---@overload fun(): std.collections.OrderedMap
local OrderedMap = class("OrderedMap")
collections.OrderedMap = OrderedMap

function OrderedMap:init()
    self._keys, self._values = keys_new(), {}
end

--- Sets `key` to `value` (a new key goes last); returns the map.
---@return std.collections.OrderedMap
function OrderedMap:set(key, value)
    check_key(key, "key")
    if value == nil then
        self:delete(key)
        return self
    end
    keys_add(self._keys, key)
    self._values[key] = value
    return self
end

--- The value of `key`, or `default`.
function OrderedMap:get(key, default)
    if key == nil then return default end
    local v = self._values[key]
    if v == nil then return default end
    return v
end

--- Whether `key` is present.
---@return boolean
function OrderedMap:has(key) return key ~= nil and self._keys.has[key] == true end

--- Removes `key`; returns its value.
function OrderedMap:delete(key)
    if key == nil or not keys_remove(self._keys, key) then return nil end
    local v = self._values[key]
    self._values[key] = nil
    return v
end

--- The number of keys.
---@return integer
function OrderedMap:len() return self._keys.n end

--- The keys, in order.
---@return fun(): any
function OrderedMap:keys() return keys_iter(self._keys) end

--- Keys and values, in order.
---@return fun(): any, any
function OrderedMap:pairs()
    local nxt = keys_iter(self._keys)
    return function()
        local k = nxt()
        if k == nil then return nil end
        return k, self._values[k]
    end
end

--- Moves `key` to the end (or to the front with `last = false`).
---@param key any
---@param last? boolean
function OrderedMap:move_to_end(key, last)
    if not self:has(key) then error("OrderedMap:move_to_end: no such key", 2) end
    local k = self._keys
    keys_remove(k, key)
    if last == false and k.first ~= nil then
        k.has[key], k.next[key], k.prev[k.first] = true, k.first, key
        k.first, k.n = key, k.n + 1
    else
        keys_add(k, key)
    end
end

--- The first key and value, or nil.
function OrderedMap:first()
    local k = self._keys.first
    if k == nil then return nil end
    return k, self._values[k]
end

--- The last key and value, or nil.
function OrderedMap:last()
    local k = self._keys.last
    if k == nil then return nil end
    return k, self._values[k]
end

-- --- Deque ------------------------------------------------------------------------

--- A double-ended queue: push and pop at both ends in O(1).
---@class std.collections.Deque: std.class.Class
---@overload fun(items?: any[]): std.collections.Deque
local Deque = class("Deque")
collections.Deque = Deque

function Deque:init(items)
    self._items, self._head, self._tail = {}, 1, 0
    for _, x in ipairs(items or {}) do self:push_back(x) end
end

--- Adds `x` at the back; returns the deque.
function Deque:push_back(x)
    check_key(x, "deque item")
    self._tail = self._tail + 1
    self._items[self._tail] = x
    return self
end

--- Adds `x` at the front; returns the deque.
function Deque:push_front(x)
    check_key(x, "deque item")
    self._head = self._head - 1
    self._items[self._head] = x
    return self
end

--- Removes and returns the back item (nil when empty).
function Deque:pop_back()
    if self._tail < self._head then return nil end
    local x = self._items[self._tail]
    self._items[self._tail], self._tail = nil, self._tail - 1
    return x
end

--- Removes and returns the front item (nil when empty).
function Deque:pop_front()
    if self._tail < self._head then return nil end
    local x = self._items[self._head]
    self._items[self._head], self._head = nil, self._head + 1
    return x
end

--- The front item, or nil.
function Deque:peek_front() return self._items[self._head] end

--- The back item, or nil.
function Deque:peek_back() return self._tail >= self._head and self._items[self._tail] or nil end

--- The number of items.
---@return integer
function Deque:len() return self._tail - self._head + 1 end

--- The items from front to back.
---@return fun(): any
function Deque:values()
    local i = self._head - 1
    return function()
        i = i + 1
        if i > self._tail then return nil end
        return self._items[i]
    end
end

--- Removes every item.
function Deque:clear()
    self._items, self._head, self._tail = {}, 1, 0
end

-- --- Heap -------------------------------------------------------------------------

--- A priority queue (binary heap): `push`/`pop` in O(log n). A min-heap
--- by default; `less(a, b)` sets the order.
---@class std.collections.Heap: std.class.Class
---@overload fun(less?: fun(a: any, b: any): boolean): std.collections.Heap
local Heap = class("Heap")
collections.Heap = Heap

function Heap:init(less)
    if less ~= nil and type(less) ~= "function" then error("bad argument #1 to 'Heap' (function expected)", 3) end
    self._items, self._less = {}, less or function(a, b) return a < b end
end

--- Adds `x`; returns the heap.
function Heap:push(x)
    check_key(x, "heap item")
    local items, less = self._items, self._less
    local i = #items + 1
    items[i] = x
    while i > 1 do
        local parent = math.floor(i / 2)
        if not less(items[i], items[parent]) then break end
        items[i], items[parent] = items[parent], items[i]
        i = parent
    end
    return self
end

--- Removes and returns the smallest item (by `less`), or nil.
function Heap:pop()
    local items, less = self._items, self._less
    local n = #items
    if n == 0 then return nil end
    local top = items[1]
    -- Two plain assignments: with n == 1 a multiple assignment would set
    -- the same key twice, in an order Lua leaves undefined.
    items[1] = items[n]
    items[n] = nil
    n = n - 1
    local i = 1
    while true do
        local l, r, best = 2 * i, 2 * i + 1, i
        if l <= n and less(items[l], items[best]) then best = l end
        if r <= n and less(items[r], items[best]) then best = r end
        if best == i then break end
        items[i], items[best] = items[best], items[i]
        i = best
    end
    return top
end

--- The smallest item without removing it, or nil.
function Heap:peek() return self._items[1] end

--- The number of items.
---@return integer
function Heap:len() return #self._items end

-- --- LRUCache -------------------------------------------------------------------------

--- A cache of at most `capacity` entries that evicts the least recently
--- used one: `get`, `set` in O(1). `opts.on_evict(key, value)` is called
--- for each eviction.
---@class std.collections.LRUCache: std.class.Class
---@overload fun(capacity: integer, opts?: {on_evict?: fun(key: any, value: any)}): std.collections.LRUCache
local LRUCache = class("LRUCache")
collections.LRUCache = LRUCache

function LRUCache:init(capacity, opts)
    if type(capacity) ~= "number" or capacity < 1 or capacity ~= math.floor(capacity) then
        error("bad argument #1 to 'LRUCache' (positive integer expected)", 3)
    end
    self._capacity, self._map = capacity, OrderedMap()
    self._on_evict = opts and opts.on_evict
end

--- The value of `key` (it becomes the most recent), or nil.
function LRUCache:get(key)
    if not self._map:has(key) then return nil end
    self._map:move_to_end(key)
    return self._map:get(key)
end

--- The value of `key` without touching its recency.
function LRUCache:peek(key) return self._map:get(key) end

--- Sets `key` (the most recent), evicting the least recent entry when
--- full; returns the cache.
function LRUCache:set(key, value)
    check_key(key, "key")
    local map = self._map
    if map:has(key) then map:move_to_end(key) end
    map:set(key, value)
    while map:len() > self._capacity do
        local old, v = map:first()
        map:delete(old)
        if self._on_evict then self._on_evict(old, v) end
    end
    return self
end

--- Removes `key`; returns its value.
function LRUCache:delete(key) return self._map:delete(key) end

--- Whether `key` is cached.
---@return boolean
function LRUCache:has(key) return self._map:has(key) end

--- The number of entries.
---@return integer
function LRUCache:len() return self._map:len() end

--- The keys from least to most recently used.
---@return fun(): any
function LRUCache:keys() return self._map:keys() end

--- Removes every entry (without calling `on_evict`).
function LRUCache:clear() self._map = OrderedMap() end

-- --- Counter ----------------------------------------------------------------------

--- Counts of hashable items, in first-seen order.
---@class std.collections.Counter: std.class.Class
---@overload fun(items?: any[]): std.collections.Counter
local Counter = class("Counter")
collections.Counter = Counter

function Counter:init(items)
    self._counts = OrderedMap()
    for _, x in ipairs(items or {}) do self:add(x) end
end

--- Adds `n` (default 1) to the count of `x`; returns the counter.
function Counter:add(x, n)
    check_key(x, "counted item")
    self._counts:set(x, self._counts:get(x, 0) + (n or 1))
    return self
end

--- Subtracts `n` (default 1); counts may go to zero or below.
function Counter:subtract(x, n) return self:add(x, -(n or 1)) end

--- The count of `x` (0 when never seen).
---@return number
function Counter:count(x) return self._counts:get(x, 0) end

--- The sum of the counts.
---@return number
function Counter:total()
    local total = 0
    for _, n in self._counts:pairs() do total = total + n end
    return total
end

--- The `n` most common items (all by default) as `{item, count}`, most
--- common first; ties in first-seen order.
---@param n? integer
---@return {[1]: any, [2]: number}[]
function Counter:most_common(n)
    local list, order = {}, {}
    for x, c in self._counts:pairs() do
        list[#list + 1] = {x, c}
        order[x] = #list
    end
    table.sort(list, function(a, b)
        if a[2] ~= b[2] then return a[2] > b[2] end
        return order[a[1]] < order[b[1]]
    end)
    if n then
        for i = #list, n + 1, -1 do list[i] = nil end
    end
    return list
end

--- Items and counts, in first-seen order.
---@return fun(): any, number
function Counter:pairs() return self._counts:pairs() end

--- The number of distinct items.
---@return integer
function Counter:len() return self._counts:len() end

local function combine(a, b, sign)
    local out = Counter()
    for x, c in a:pairs() do out:add(x, c) end
    for x, c in b:pairs() do out:add(x, sign * c) end
    local result = Counter()
    for x, c in out:pairs() do
        if c > 0 then result:add(x, c) end
    end
    return result
end

--- Counts added (`+`) or subtracted (`-`); only positive counts are kept.
function Counter.__add(a, b) return combine(a, b, 1) end
function Counter.__sub(a, b) return combine(a, b, -1) end

-- --- DefaultTable -------------------------------------------------------------------

--- A plain table whose missing keys are created by `factory(key)` when
--- read.
---
--- ```lua
--- local groups = collections.DefaultTable(function() return {} end)
--- table.insert(groups.lua, "a.lua")
--- ```
---@param factory fun(key: any): any
---@return table
function collections.DefaultTable(factory)
    if type(factory) ~= "function" then error("bad argument #1 to 'DefaultTable' (function expected)", 2) end
    return setmetatable({}, {__index = function(t, key)
        local value = factory(key)
        rawset(t, key, value)
        return value
    end})
end

return collections
