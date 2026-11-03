-- Data structures that Lua does not have: sets, ordered maps, double-ended
-- queues, priority queues, LRU caches, counters and tables with defaults.
--
-- Every structure iterates in a defined order (insertion order, or front to
-- back), so the output of a program is the same on every run. Each type is a
-- class of [`@std.class`]: call it to make one, and call its methods with `:`.
-- A `nil` item or key raises, and so does NaN.
--
-- # Examples
--
-- ```lua
-- local seen = collections.Set({"a", "b"})
-- seen:add("a"):add("c")
-- seen:len() --> 3
-- seen:to_list() --> {"a", "b", "c"}
-- ```
--
-- # Topics
--
-- ## Sets and maps
-- - [`Set`]
-- - [`OrderedMap`]
-- - [`Counter`]
--
-- ## Queues
-- - [`Deque`]
-- - [`Heap`]
--
-- ## Caches and defaults
-- - [`LRUCache`]
-- - [`DefaultTable`]

-- (Developer notes: each type is a class of @std.class; ordered keys are a
-- doubly linked list kept in three tables, so removal is O(1). The spec is
-- internals/specs/std-collections.md.)

local class = require("@std.class")

---@class std.collections
local collections = {}

local function check_key(x, what)
  if x == nil then error(("collections: a %s cannot be nil"):format(what), 3) end
  if x ~= x then error(("collections: a %s cannot be NaN"):format(what), 3) end
end

-- --- an ordered set of keys (shared by Set, OrderedMap, LRUCache, Counter) ---

local function keys_new()
  return { n = 0, first = nil, last = nil, next = {}, prev = {}, has = {} }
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

--- A set: each element once, in insertion order. [`Set:add`], [`Set:remove`]
--- and [`Set:has`] take constant time.
---
--- # Examples
---
--- ```lua
--- local tags = collections.Set({"lua", "std", "lua"})
--- tags:len() --> 2
--- tags:has("std") --> true
--- ```
---@class std.collections.Set: std.class.Class
---@overload fun(items?: any[]): std.collections.Set
local Set = class("Set")
--- The set class: `collections.Set(items)` makes a set.
collections.Set = Set

--- Fills the set with `items`, in order. Call the class instead: `Set(items)`.
---
--- # Examples
---
--- ```lua
--- collections.Set({"b", "a", "b"}):to_list() --> {"b", "a"}
--- ```
---@param items? any[] the elements to add
function Set:init(items)
  self._keys = keys_new()
  for _, x in ipairs(items or {}) do self:add(x) end
end

--- Adds `x`, unless it is already in the set. Returns the set.
---
--- # Examples
---
--- ```lua
--- local seen = collections.Set({"a"})
--- seen:add("b"):add("a")
--- seen:len() --> 2
--- ```
---
--- # Raises
---
--- Raises if `x` is `nil` or NaN.
---
--- ```lua should-raise
--- collections.Set():add(nil)
--- ```
---@param x any the element to add
---@return std.collections.Set set the same set
function Set:add(x)
  check_key(x, "set element")
  keys_add(self._keys, x)
  return self
end

--- Removes `x`. Returns `true` if it was in the set.
---
--- # Examples
---
--- ```lua
--- local seen = collections.Set({"a"})
--- seen:remove("a") --> true
--- seen:remove("a") --> false
--- ```
---@param x any the element to remove
---@return boolean removed whether `x` was in the set
function Set:remove(x) return keys_remove(self._keys, x) end

--- Returns `true` if `x` is in the set.
---
--- # Examples
---
--- ```lua
--- collections.Set({"a"}):has("a") --> true
--- collections.Set({"a"}):has("b") --> false
--- ```
---@param x any the element to look for
---@return boolean
function Set:has(x) return x ~= nil and self._keys.has[x] == true end

--- Returns the number of elements.
---
--- # Examples
---
--- ```lua
--- collections.Set({"a", "b"}):len() --> 2
--- ```
---@return integer count the number of elements
function Set:len() return self._keys.n end

--- Returns an iterator over the elements, in insertion order.
---
--- # Examples
---
--- ```lua
--- local out = {}
--- for x in collections.Set({"b", "a"}):values() do out[#out + 1] = x end
--- out --> {"b", "a"}
--- ```
---@return fun(): any iterator the elements, one per call
function Set:values() return keys_iter(self._keys) end

--- Returns the elements as a list, in insertion order.
---
--- # Examples
---
--- ```lua
--- collections.Set({"b", "a"}):to_list() --> {"b", "a"}
--- ```
---@return any[] elements the elements, in order
function Set:to_list()
  local out = {}
  for x in self:values() do out[#out + 1] = x end
  return out
end

--- Returns a set with the elements of this set and of every other set. This
--- set's elements come first.
---
--- # Examples
---
--- ```lua
--- collections.Set({"a"}):union(collections.Set({"b"}), collections.Set({"a", "c"})):to_list()
---  --> {"a", "b", "c"}
--- ```
---@param ... std.collections.Set the other sets
---@return std.collections.Set union the elements of all the sets
function Set:union(...)
  local out = Set(self:to_list())
  for i = 1, select("#", ...) do
    for x in select(i, ...):values() do out:add(x) end
  end
  return out
end

--- Returns a set with the elements that are in this set and in every other set.
---
--- # Examples
---
--- ```lua
--- collections.Set({"a", "b"}):intersection(collections.Set({"b", "c"})):to_list() --> {"b"}
--- ```
---@param ... std.collections.Set the other sets
---@return std.collections.Set intersection the elements in all the sets
function Set:intersection(...)
  local others = { ... }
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

--- Returns a set with the elements that are in this set and in none of the
--- other sets.
---
--- # Examples
---
--- ```lua
--- collections.Set({"a", "b"}):difference(collections.Set({"b"})):to_list() --> {"a"}
--- ```
---@param ... std.collections.Set the other sets
---@return std.collections.Set difference the elements of this set that the others lack
function Set:difference(...)
  local others = { ... }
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

--- Returns a set with the elements that are in exactly one of the two sets.
---
--- # Examples
---
--- ```lua
--- collections.Set({"a", "b"}):symmetric_difference(collections.Set({"b", "c"})):to_list()
---  --> {"a", "c"}
--- ```
---@param other std.collections.Set the other set
---@return std.collections.Set difference the elements in one set or the other, not both
function Set:symmetric_difference(other)
  return self:difference(other):union(other:difference(self))
end

--- Returns `true` if every element of this set is in `other`.
---
--- # Examples
---
--- ```lua
--- collections.Set({"a"}):is_subset(collections.Set({"a", "b"})) --> true
--- ```
---@param other std.collections.Set the set to test against
---@return boolean
function Set:is_subset(other)
  for x in self:values() do
    if not other:has(x) then return false end
  end
  return true
end

--- Returns `true` if every element of `other` is in this set.
---
--- # Examples
---
--- ```lua
--- collections.Set({"a", "b"}):is_superset(collections.Set({"a"})) --> true
--- ```
---@param other std.collections.Set the set to test
---@return boolean
function Set:is_superset(other) return other:is_subset(self) end

--- Returns `true` if both sets have the same elements, in any order.
---
--- # Examples
---
--- ```lua
--- collections.Set({"a", "b"}) == collections.Set({"b", "a"}) --> true
--- ```
function Set.__eq(a, b) return a:len() == b:len() and a:is_subset(b) end

--- Returns the set as text, such as `Set{"a", "b"}`.
---
--- # Examples
---
--- ```lua
--- tostring(collections.Set({"a", "b"})) --> 'Set{"a", "b"}'
--- ```
---@return string
function Set:__tostring()
  local parts = {}
  for x in self:values() do parts[#parts + 1] = type(x) == "string" and ("%q"):format(x) or tostring(x) end
  return "Set{" .. table.concat(parts, ", ") .. "}"
end

-- --- OrderedMap -----------------------------------------------------------------

--- A map that keeps the order its keys were first set in. [`OrderedMap:set`],
--- [`OrderedMap:get`] and [`OrderedMap:delete`] take constant time.
---
--- # Examples
---
--- ```lua
--- local map = collections.OrderedMap()
--- map:set("b", 1):set("a", 2)
--- local k, v = map:first()
--- k --> "b"
--- ```
---@class std.collections.OrderedMap: std.class.Class
---@overload fun(): std.collections.OrderedMap
local OrderedMap = class("OrderedMap")
--- The ordered map class: `collections.OrderedMap()` makes an empty map.
collections.OrderedMap = OrderedMap

--- Makes an empty map. Call the class instead: `OrderedMap()`.
---
--- # Examples
---
--- ```lua
--- collections.OrderedMap():len() --> 0
--- ```
function OrderedMap:init()
  self._keys, self._values = keys_new(), {}
end

--- Sets `key` to `value`. A key that is not there yet goes last. Setting `nil` deletes the key.
--- Returns the map.
---
--- # Examples
---
--- ```lua
--- local map = collections.OrderedMap()
--- map:set("b", 1):set("a", 2):set("b", 3)
--- local k, v = map:first()
--- k --> "b"
--- v --> 3
--- ```
---
--- # Raises
---
--- Raises if `key` is `nil` or NaN.
---
--- ```lua should-raise
--- collections.OrderedMap():set(nil, 1)
--- ```
---@param key any the key
---@param value any the value; `nil` deletes the key
---@return std.collections.OrderedMap map the same map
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

--- Returns the value of `key`, or `default` when `key` is missing.
---
--- # Examples
---
--- ```lua
--- collections.OrderedMap():get("x", 0) --> 0
--- ```
---@param key any the key to look up
---@param default? any the value when `key` is missing
---@return any value the value, or `default`
function OrderedMap:get(key, default)
  if key == nil then return default end
  local v = self._values[key]
  if v == nil then return default end
  return v
end

--- Returns `true` if `key` is present.
---
--- # Examples
---
--- ```lua
--- local map = collections.OrderedMap()
--- map:set("a", 1)
--- map:has("a") --> true
--- ```
---@param key any the key to look up
---@return boolean
function OrderedMap:has(key) return key ~= nil and self._keys.has[key] == true end

--- Removes `key` and returns its value, or `nil` when `key` was missing.
---
--- # Examples
---
--- ```lua
--- local map = collections.OrderedMap()
--- map:set("a", 1)
--- map:delete("a") --> 1
--- map:delete("a") --> nil
--- ```
---@param key any the key to remove
---@return any value the removed value
function OrderedMap:delete(key)
  if key == nil or not keys_remove(self._keys, key) then return nil end
  local v = self._values[key]
  self._values[key] = nil
  return v
end

--- Returns the number of keys.
---
--- # Examples
---
--- ```lua
--- local map = collections.OrderedMap()
--- map:set("a", 1):set("b", 2)
--- map:len() --> 2
--- ```
---@return integer count the number of keys
function OrderedMap:len() return self._keys.n end

--- Returns an iterator over the keys, in order.
---
--- # Examples
---
--- ```lua
--- local map = collections.OrderedMap()
--- map:set("b", 1):set("a", 2)
--- local out = {}
--- for k in map:keys() do out[#out + 1] = k end
--- out --> {"b", "a"}
--- ```
---@return fun(): any iterator the keys, one per call
function OrderedMap:keys() return keys_iter(self._keys) end

--- Returns an iterator over the keys and their values, in order.
---
--- # Examples
---
--- ```lua
--- local map = collections.OrderedMap()
--- map:set("b", 1):set("a", 2)
--- local out = {}
--- for k, v in map:pairs() do out[#out + 1] = k .. v end
--- out --> {"b1", "a2"}
--- ```
---@return fun(): any, any iterator the keys and values, one pair per call
function OrderedMap:pairs()
  local nxt = keys_iter(self._keys)
  return function()
    local k = nxt()
    if k == nil then return nil end
    return k, self._values[k]
  end
end

--- Moves `key` to the end, or to the front when `last` is `false`.
---
--- # Examples
---
--- ```lua
--- local map = collections.OrderedMap()
--- map:set("a", 1):set("b", 2)
--- map:move_to_end("a")
--- map:last() --> "a", 1
--- ```
---
--- # Raises
---
--- Raises if `key` is missing.
---
--- ```lua should-raise
--- collections.OrderedMap():move_to_end("x")
--- ```
---@param key any the key to move
---@param last? boolean `false` moves it to the front; the end by default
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

--- Returns the first key and its value, or `nil` when the map is empty.
---
--- # Examples
---
--- ```lua
--- local map = collections.OrderedMap()
--- map:first() --> nil
--- map:set("a", 1)
--- map:first() --> "a", 1
--- ```
---@return any key the first key
---@return any value the value of the first key
function OrderedMap:first()
  local k = self._keys.first
  if k == nil then return nil end
  return k, self._values[k]
end

--- Returns the last key and its value, or `nil` when the map is empty.
---
--- # Examples
---
--- ```lua
--- local map = collections.OrderedMap()
--- map:set("a", 1):set("b", 2)
--- map:last() --> "b", 2
--- ```
---@return any key the last key
---@return any value the value of the last key
function OrderedMap:last()
  local k = self._keys.last
  if k == nil then return nil end
  return k, self._values[k]
end

-- --- Deque ------------------------------------------------------------------------

--- A double-ended queue: items are added and removed at both ends in constant
--- time.
---
--- # Examples
---
--- ```lua
--- local queue = collections.Deque({"b"})
--- queue:push_front("a"):push_back("c")
--- queue:pop_front() --> "a"
--- ```
---@class std.collections.Deque: std.class.Class
---@overload fun(items?: any[]): std.collections.Deque
local Deque = class("Deque")
--- The double-ended queue class: `collections.Deque(items)` makes a deque.
collections.Deque = Deque

--- Makes a deque holding `items`, in order. Call the class instead: `Deque(items)`.
---
--- # Examples
---
--- ```lua
--- collections.Deque({1, 2}):peek_back() --> 2
--- ```
---@param items? any[] the items, front first
function Deque:init(items)
  self._items, self._head, self._tail = {}, 1, 0
  for _, x in ipairs(items or {}) do self:push_back(x) end
end

--- Adds `x` at the back. Returns the deque.
---
--- # Examples
---
--- ```lua
--- local queue = collections.Deque()
--- queue:push_back(1):push_back(2)
--- queue:len() --> 2
--- ```
---
--- # Raises
---
--- Raises if `x` is `nil` or NaN.
---
--- ```lua should-raise
--- collections.Deque():push_back(nil)
--- ```
---@param x any the item to add
---@return std.collections.Deque deque the same deque
function Deque:push_back(x)
  check_key(x, "deque item")
  self._tail = self._tail + 1
  self._items[self._tail] = x
  return self
end

--- Adds `x` at the front. Returns the deque.
---
--- # Examples
---
--- ```lua
--- local queue = collections.Deque({"b"})
--- queue:push_front("a"):peek_front() --> "a"
--- ```
---
--- # Raises
---
--- Raises if `x` is `nil` or NaN.
---
--- ```lua should-raise
--- collections.Deque():push_front(0 / 0)
--- ```
---@param x any the item to add
---@return std.collections.Deque deque the same deque
function Deque:push_front(x)
  check_key(x, "deque item")
  self._head = self._head - 1
  self._items[self._head] = x
  return self
end

--- Removes and returns the back item, or `nil` when the deque is empty.
---
--- # Examples
---
--- ```lua
--- local queue = collections.Deque({"a", "b"})
--- queue:pop_back() --> "b"
--- ```
---@return any item the removed item
function Deque:pop_back()
  if self._tail < self._head then return nil end
  local x = self._items[self._tail]
  self._items[self._tail], self._tail = nil, self._tail - 1
  return x
end

--- Removes and returns the front item, or `nil` when the deque is empty.
---
--- # Examples
---
--- ```lua
--- local queue = collections.Deque({"a", "b"})
--- queue:pop_front() --> "a"
--- ```
---@return any item the removed item
function Deque:pop_front()
  if self._tail < self._head then return nil end
  local x = self._items[self._head]
  self._items[self._head], self._head = nil, self._head + 1
  return x
end

--- Returns the front item without removing it, or `nil` when the deque is empty.
---
--- # Examples
---
--- ```lua
--- collections.Deque({"a", "b"}):peek_front() --> "a"
--- ```
---@return any item the front item
function Deque:peek_front() return self._items[self._head] end

--- Returns the back item without removing it, or `nil` when the deque is empty.
---
--- # Examples
---
--- ```lua
--- collections.Deque({"a", "b"}):peek_back() --> "b"
--- ```
---@return any item the back item
function Deque:peek_back() return self._tail >= self._head and self._items[self._tail] or nil end

--- Returns the number of items.
---
--- # Examples
---
--- ```lua
--- collections.Deque({"a", "b", "c"}):len() --> 3
--- ```
---@return integer count the number of items
function Deque:len() return self._tail - self._head + 1 end

--- Returns an iterator over the items, from the front to the back.
---
--- # Examples
---
--- ```lua
--- local out = {}
--- for x in collections.Deque({"a", "b"}):values() do out[#out + 1] = x end
--- out --> {"a", "b"}
--- ```
---@return fun(): any iterator the items, one per call
function Deque:values()
  local i = self._head - 1
  return function()
    i = i + 1
    if i > self._tail then return nil end
    return self._items[i]
  end
end

--- Removes every item.
---
--- # Examples
---
--- ```lua
--- local queue = collections.Deque({"a"})
--- queue:clear()
--- queue:len() --> 0
--- ```
function Deque:clear()
  self._items, self._head, self._tail = {}, 1, 0
end

-- --- Heap -------------------------------------------------------------------------

--- A priority queue: the smallest item comes out first. [`Heap:push`] and
--- [`Heap:pop`] take logarithmic time.
---
--- # Examples
---
--- ```lua
--- local jobs = collections.Heap(function(a, b) return a.priority < b.priority end)
--- jobs:push({priority = 2, name = "later"}):push({priority = 1, name = "first"})
--- jobs:pop().name --> "first"
--- ```
---@class std.collections.Heap: std.class.Class
---@overload fun(less?: fun(a: any, b: any): boolean): std.collections.Heap
local Heap = class("Heap")
--- The priority queue class: `collections.Heap(less)` makes an empty heap.
collections.Heap = Heap

--- Makes an empty heap. `less(a, b)` is true when `a` comes before `b`; without
--- it, the heap is a min-heap of numbers and strings. Call the class instead.
---
--- # Examples
---
--- ```lua
--- local largest = collections.Heap(function(a, b) return a > b end)
--- largest:push(1):push(3):push(2)
--- largest:pop() --> 3
--- ```
---
--- # Raises
---
--- Raises if `less` is given and is not a function.
---
--- ```lua should-raise
--- collections.Heap(1)
--- ```
---@param less? fun(a: any, b: any): boolean the order of two items
function Heap:init(less)
  if less ~= nil and type(less) ~= "function" then error("bad argument #1 to 'Heap' (function expected)", 3) end
  self._items, self._less = {}, less or function(a, b) return a < b end
end

--- Adds `x` and returns the heap.
---
--- # Examples
---
--- ```lua
--- local heap = collections.Heap()
--- heap:push(5):push(2)
--- heap:peek() --> 2
--- ```
---
--- # Raises
---
--- Raises if `x` is `nil` or NaN.
---
--- ```lua should-raise
--- collections.Heap():push(nil)
--- ```
---@param x any the item to add
---@return std.collections.Heap heap the same heap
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

--- Removes and returns the smallest item, or `nil` when the heap is empty.
---
--- # Examples
---
--- ```lua
--- local heap = collections.Heap()
--- heap:push(5):push(2)
--- heap:pop() --> 2
--- heap:pop() --> 5
--- heap:pop() --> nil
--- ```
---@return any item the smallest item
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

--- Returns the smallest item without removing it, or `nil` when the heap is empty.
---
--- # Examples
---
--- ```lua
--- local heap = collections.Heap()
--- heap:push(5):push(2)
--- heap:peek() --> 2
--- heap:len() --> 2
--- ```
---@return any item the smallest item
function Heap:peek() return self._items[1] end

--- Returns the number of items.
---
--- # Examples
---
--- ```lua
--- collections.Heap():push(1):push(2):len() --> 2
--- ```
---@return integer count the number of items
function Heap:len() return #self._items end

-- --- LRUCache -------------------------------------------------------------------------

--- A cache of at most `capacity` entries. When it is full, the entry that was
--- used least recently is evicted. [`LRUCache:get`] and [`LRUCache:set`] take
--- constant time.
---
--- # Examples
---
--- ```lua
--- local cache = collections.LRUCache(2)
--- cache:set("a", 1):set("b", 2)
--- cache:get("a") --> 1
--- cache:set("c", 3)
--- cache:has("b") --> false
--- ```
---@class std.collections.LRUCache: std.class.Class
---@overload fun(capacity: integer, opts?: {on_evict?: fun(key: any, value: any)}): std.collections.LRUCache
local LRUCache = class("LRUCache")
--- The LRU cache class: `collections.LRUCache(capacity)` makes an empty cache.
collections.LRUCache = LRUCache

--- The options of [`LRUCache`].
---@class std.collections.lru_cache_options
---@field on_evict? fun(key: any, value: any) called with the key and value of each evicted entry

--- Makes an empty cache of at most `capacity` entries. Call the class instead.
---
--- `opts.on_evict(key, value)` is called for each entry that is evicted.
---
--- # Examples
---
--- ```lua
--- local evicted = {}
--- local cache = collections.LRUCache(1, { on_evict = function(key) evicted[#evicted + 1] = key end })
--- cache:set("a", 1):set("b", 2)
--- evicted --> {"a"}
--- ```
---
--- # Raises
---
--- Raises if `capacity` is not a positive integer.
---
--- ```lua should-raise
--- collections.LRUCache(0)
--- ```
---@param capacity integer the most entries the cache keeps
---@param opts? std.collections.lru_cache_options
function LRUCache:init(capacity, opts)
  if type(capacity) ~= "number" or capacity < 1 or capacity ~= math.floor(capacity) then
    error("bad argument #1 to 'LRUCache' (positive integer expected)", 3)
  end
  self._capacity, self._map = capacity, OrderedMap()
  self._on_evict = opts and opts.on_evict
end

--- Returns the value of `key` and makes `key` the most recent entry, or `nil`
--- when `key` is not cached.
---
--- # Examples
---
--- ```lua
--- local cache = collections.LRUCache(2)
--- cache:set("a", 1)
--- cache:get("a") --> 1
--- cache:get("b") --> nil
--- ```
---@param key any the key to look up
---@return any value the cached value, or `nil`
function LRUCache:get(key)
  if not self._map:has(key) then return nil end
  self._map:move_to_end(key)
  return self._map:get(key)
end

--- Returns the value of `key` without changing which entry is the most recent.
---
--- # Examples
---
--- ```lua
--- collections.LRUCache(2):set("a", 1):peek("a") --> 1
--- ```
---@param key any the key to look up
---@return any value the cached value, or `nil`
function LRUCache:peek(key) return self._map:get(key) end

--- Sets `key` to `value` as the most recent entry, evicting the least recent
--- entry when the cache is full. Returns the cache.
---
--- # Examples
---
--- ```lua
--- local cache = collections.LRUCache(2)
--- cache:set("a", 1):set("b", 2):set("c", 3)
--- cache:len() --> 2
--- cache:has("a") --> false
--- ```
---
--- # Raises
---
--- Raises if `key` is `nil` or NaN.
---
--- ```lua should-raise
--- collections.LRUCache(1):set(nil, 1)
--- ```
---@param key any the key
---@param value any the value to cache
---@return std.collections.LRUCache cache the same cache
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

--- Removes `key` and returns its value, or `nil` when `key` is not cached.
---
--- # Examples
---
--- ```lua
--- local cache = collections.LRUCache(2)
--- cache:set("a", 1)
--- cache:delete("a") --> 1
--- ```
---@param key any the key to remove
---@return any value the removed value
function LRUCache:delete(key) return self._map:delete(key) end

--- Returns `true` if `key` is cached.
---
--- # Examples
---
--- ```lua
--- collections.LRUCache(2):set("a", 1):has("a") --> true
--- ```
---@param key any the key to look up
---@return boolean
function LRUCache:has(key) return self._map:has(key) end

--- Returns the number of entries.
---
--- # Examples
---
--- ```lua
--- collections.LRUCache(5):set("a", 1):set("b", 2):len() --> 2
--- ```
---@return integer count the number of entries
function LRUCache:len() return self._map:len() end

--- Returns an iterator over the keys, from the least to the most recently used.
---
--- # Examples
---
--- ```lua
--- local cache = collections.LRUCache(3):set("a", 1):set("b", 2)
--- cache:get("a")
--- local out = {}
--- for k in cache:keys() do out[#out + 1] = k end
--- out --> {"b", "a"}
--- ```
---@return fun(): any iterator the keys, one per call
function LRUCache:keys() return self._map:keys() end

--- Removes every entry without calling `on_evict`.
---
--- # Examples
---
--- ```lua
--- local cache = collections.LRUCache(2):set("a", 1)
--- cache:clear()
--- cache:len() --> 0
--- ```
function LRUCache:clear() self._map = OrderedMap() end

-- --- Counter ----------------------------------------------------------------------

--- Counts of items that can be table keys, in the order each item is first seen.
---
--- # Examples
---
--- ```lua
--- local words = collections.Counter({"a", "b", "a"})
--- words:count("a") --> 2
--- words:most_common(1) --> {{"a", 2}}
--- ```
---@class std.collections.Counter: std.class.Class
---@overload fun(items?: any[]): std.collections.Counter
local Counter = class("Counter")
--- The counter class: `collections.Counter(items)` counts the items.
collections.Counter = Counter

--- Makes a counter with one count for each of `items`. Call the class instead.
---
--- # Examples
---
--- ```lua
--- collections.Counter({"x", "x"}):count("x") --> 2
--- ```
---@param items? any[] the items to count
function Counter:init(items)
  self._counts = OrderedMap()
  for _, x in ipairs(items or {}) do self:add(x) end
end

--- Adds `n` (1 by default) to the count of `x`. Returns the counter.
---
--- # Examples
---
--- ```lua
--- local counter = collections.Counter()
--- counter:add("a"):add("a", 3)
--- counter:count("a") --> 4
--- ```
---
--- # Raises
---
--- Raises if `x` is `nil` or NaN.
---
--- ```lua should-raise
--- collections.Counter():add(nil)
--- ```
---@param x any the item to count
---@param n? number how much to add; 1 by default
---@return std.collections.Counter counter the same counter
function Counter:add(x, n)
  check_key(x, "counted item")
  self._counts:set(x, self._counts:get(x, 0) + (n or 1))
  return self
end

--- Subtracts `n` (1 by default) from the count of `x`. A count may go to zero or
--- below.
---
--- # Examples
---
--- ```lua
--- local counter = collections.Counter({"a"})
--- counter:subtract("a"):count("a") --> 0
--- ```
---@param x any the item to count
---@param n? number how much to subtract; 1 by default
---@return std.collections.Counter counter the same counter
function Counter:subtract(x, n) return self:add(x, -(n or 1)) end

--- Returns the count of `x`, or 0 when `x` was never counted.
---
--- # Examples
---
--- ```lua
--- collections.Counter({"a"}):count("b") --> 0
--- ```
---@param x any the item to look up
---@return number count how many times `x` was counted
function Counter:count(x) return self._counts:get(x, 0) end

--- Returns the sum of the counts.
---
--- # Examples
---
--- ```lua
--- collections.Counter({"a", "b", "a"}):total() --> 3
--- ```
---@return number total the sum of the counts
function Counter:total()
  local total = 0
  for _, n in self._counts:pairs() do total = total + n end
  return total
end

--- Returns the `n` most common items as `{item, count}` pairs, most common first.
--- Ties keep the order in which the items were first seen. Without `n`, every
--- item is returned.
---
--- # Examples
---
--- ```lua
--- local words = collections.Counter({"b", "a", "a", "c", "c"})
--- words:most_common(2) --> {{"a", 2}, {"c", 2}}
--- ```
---@param n? integer how many items to return; all of them when omitted
---@return {[1]: any, [2]: number}[] pairs the items and their counts
function Counter:most_common(n)
  local list, order = {}, {}
  for x, c in self._counts:pairs() do
    list[#list + 1] = { x, c }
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

--- Returns an iterator over the items and their counts, in the order they were
--- first seen.
---
--- # Examples
---
--- ```lua
--- local out = {}
--- for x, n in collections.Counter({"b", "a", "b"}):pairs() do out[#out + 1] = x .. n end
--- out --> {"b2", "a1"}
--- ```
---@return fun(): any, number iterator the items and their counts, one pair per call
function Counter:pairs() return self._counts:pairs() end

--- Returns the number of distinct items.
---
--- # Examples
---
--- ```lua
--- collections.Counter({"a", "b", "a"}):len() --> 2
--- ```
---@return integer count the number of distinct items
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

--- Returns the counts of two counters added together. Only positive counts are kept.
---
--- # Examples
---
--- ```lua
--- local sum = collections.Counter({"a"}) + collections.Counter({"a", "b"})
--- sum:count("a") --> 2
--- ```
---@param a std.collections.Counter the first counter
---@param b std.collections.Counter the second counter
---@return std.collections.Counter counter the sum
function Counter.__add(a, b) return combine(a, b, 1) end

--- Returns the counts of the second counter subtracted from the first. Only
--- positive counts are kept.
---
--- # Examples
---
--- ```lua
--- local rest = collections.Counter({"a", "a", "b"}) - collections.Counter({"a"})
--- rest:count("a") --> 1
--- rest:count("b") --> 1
--- ```
---@param a std.collections.Counter the counter to subtract from
---@param b std.collections.Counter the counter to subtract
---@return std.collections.Counter counter the difference
function Counter.__sub(a, b) return combine(a, b, -1) end

-- --- DefaultTable -------------------------------------------------------------------

--- Returns a table whose missing keys are created by `factory(key)` when they are
--- read. The value is stored, so `factory` runs once per key.
---
--- # Examples
---
--- ```lua
--- local groups = collections.DefaultTable(function() return {} end)
--- table.insert(groups.lua, "a.lua")
--- groups.lua --> {"a.lua"}
--- ```
---
--- # Raises
---
--- Raises if `factory` is not a function.
---
--- ```lua should-raise
--- collections.DefaultTable(1)
--- ```
---@param factory fun(key: any): any the function that makes the value of a missing key
---@return table defaults the table
function collections.DefaultTable(factory)
  if type(factory) ~= "function" then error("bad argument #1 to 'DefaultTable' (function expected)", 2) end
  return setmetatable({}, {
    __index = function(t, key)
      local value = factory(key)
      rawset(t, key, value)
      return value
    end,
  })
end

return collections
