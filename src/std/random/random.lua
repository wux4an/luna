-- @std.random: random numbers (internals/specs/std-random.md). Seedable,
-- reproducible generators (xoshiro256** seeded through SplitMix64: the same
-- seed gives the same sequence on every target) and the system's CSPRNG,
-- with the everyday helpers. A mixed module: the generators are in the
-- native core (src/std/random/native.c, @std.random.native); the helpers
-- here are methods of every generator. `math.random` is left untouched.
require("@std.int64") -- int returns int64 for int64 bounds: link it in binaries
local core = require("@std.random.native")

--- A generator: `random.new(seed?)` or `random.secure`. Native methods:
--- `float()` (uniform in [0, 1), 53 bits), `int(a, b)` (uniform in [a, b]
--- without modulo bias; int64 bounds give an int64 of their kind),
--- `bytes(n)` and `seed(seed?)` (not on `random.secure`); the helpers
--- below are written in Lua on top of them.
---
--- ```lua
--- local rng = random.new(42)
--- rng:int(1, 6)
--- ```
---@class std.random.generator
---@field float fun(self: std.random.generator): number
---@field int fun(self: std.random.generator, a: integer|std.int64.value, b: integer|std.int64.value): integer|std.int64.value
---@field bytes fun(self: std.random.generator, n: integer): string
---@field seed fun(self: std.random.generator, seed?: integer|std.int64.value|string): std.random.generator
local methods = core.methods

--- `true` with probability `p` (default 0.5).
---
--- ```lua
--- # local rng = random.new(42)
--- # local players = {"ana", "bo", "cy", "di"}
--- if rng:bool(0.1) then print("rare") end
--- ```
---@param p? number
---@return boolean
function methods:bool(p)
  if p == nil then p = 0.5 end
  if type(p) ~= "number" or not (p >= 0 and p <= 1) then
    error("random.bool: the probability must be a number in [0, 1]", 2)
  end
  return self:float() < p
end

--- A number from a normal distribution (Box–Muller), default mean 0 and
--- standard deviation 1.
---
--- ```lua
--- # local rng = random.new(42)
--- # local players = {"ana", "bo", "cy", "di"}
--- local height = rng:normal(170, 10)
--- ```
---@param mean? number
---@param stdev? number
---@return number
function methods:normal(mean, stdev)
  local u1 = 1 - self:float() -- (0, 1]: log(0) is impossible
  local u2 = self:float()
  return (mean or 0) + (stdev or 1) * math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2)
end

--- A random element of `list`, or `nil` when it is empty.
---
--- ```lua
--- # local rng = random.new(42)
--- # local players = {"ana", "bo", "cy", "di"}
--- rng:choice({"red", "green", "blue"})
--- ```
---@generic T
---@param list T[]
---@return T?
function methods:choice(list)
  local n = #list
  if n == 0 then return nil end
  return list[self:int(1, n)]
end

--- Shuffles `list` in place (Fisher–Yates) and returns it.
---
--- ```lua
--- # local rng = random.new(42)
--- # local players = {"ana", "bo", "cy", "di"}
--- local deck = rng:shuffle({1, 2, 3, 4})
--- ```
---@generic T
---@param list T[]
---@return T[]
function methods:shuffle(list)
  for i = #list, 2, -1 do
    local j = self:int(1, i)
    list[i], list[j] = list[j], list[i]
  end
  return list
end

--- `k` distinct elements of `list`, in random order (a new list; `list` is
--- not changed).
---
--- ```lua
--- # local rng = random.new(42)
--- # local players = {"ana", "bo", "cy", "di"}
--- local winners = rng:sample(players, 3)
--- ```
---@generic T
---@param list T[]
---@param k integer
---@return T[]
function methods:sample(list, k)
  local n = #list
  if type(k) ~= "number" or k < 0 or k > n or k ~= math.floor(k) then
    error(("random.sample: k must be an integer in 0..%d"):format(n), 2)
  end
  local pool, result = {}, {}
  for i = 1, n do pool[i] = list[i] end
  for i = 1, k do
    local j = self:int(i, n)
    pool[i], pool[j] = pool[j], pool[i]
    result[i] = pool[i]
  end
  return result
end

-- Keys in a stable order (numbers first, then by text), so that a seeded
-- generator picks the same key on every run.
local function sorted_keys(items)
  local keys = {}
  for k in pairs(items) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b)
    local ta, tb = type(a) == "number", type(b) == "number"
    if ta ~= tb then return ta end
    if ta then return a < b end
    return tostring(a) < tostring(b)
  end)
  return keys
end

--- A key of `items` (`{key = weight}`), or an index of a list of weights,
--- picked with probability proportional to its weight. Weights must not be
--- negative and must not all be zero.
---
--- ```lua
--- # local rng = random.new(42)
--- # local players = {"ana", "bo", "cy", "di"}
--- rng:weighted({common = 9, rare = 1})  --> "common" 90% of the time
--- rng:weighted({1, 0, 2})               --> 1 or 3 (never 2)
--- ```
---@param items table<any, number>
---@return any
function methods:weighted(items)
  local keys, total = sorted_keys(items), 0
  for _, k in ipairs(keys) do
    local w = items[k]
    if type(w) ~= "number" or w < 0 or w ~= w then
      error(("random.weighted: weight of %s must be a non-negative number"):format(tostring(k)), 2)
    end
    total = total + w
  end
  if total <= 0 then error("random.weighted: the weights are all zero", 2) end
  local r, sum = self:float() * total, 0
  for _, k in ipairs(keys) do
    local w = items[k]
    sum = sum + w
    if w > 0 and r < sum then return k end
  end
  for i = #keys, 1, -1 do -- rounding: the last key with weight
    if items[keys[i]] > 0 then return keys[i] end
  end
end

---@class std.random
local random = {}

--- A new reproducible generator: `seed` is a number, an int64 or a string
--- (hashed); without one it is seeded from the system.
---
--- ```lua
--- local rng = random.new(42)
--- rng:float()  --> 0.08386297105988216, on every target
--- ```
---@param seed? integer|std.int64.value|string
---@return std.random.generator
function random.new(seed) return core.new(seed) end

--- A generator backed by the system's CSPRNG (getrandom): for tokens,
--- keys and anything an attacker must not guess. Same methods; no `seed`.
---
--- ```lua
--- local pin = random.secure:int(0, 9999)
--- ```
---@type std.random.generator
random.secure = core.secure()

local default = core.new()

--- On the module's generator, seeded once from the system:
--- `random.float()`, `int(a, b)`, `bool(p?)`, `normal(mean?, stdev?)`,
--- `choice(list)`, `weighted(items)`, `shuffle(list)`, `sample(list, k)`.
---
--- ```lua
--- random.int(1, 6)
--- random.choice({"heads", "tails"})
--- ```
---@return number
function random.float() return default:float() end

---@param a integer|std.int64.value
---@param b integer|std.int64.value
---@return integer|std.int64.value
function random.int(a, b) return default:int(a, b) end

---@param p? number
---@return boolean
function random.bool(p) return default:bool(p) end

---@param mean? number
---@param stdev? number
---@return number
function random.normal(mean, stdev) return default:normal(mean, stdev) end

---@generic T
---@param list T[]
---@return T?
function random.choice(list) return default:choice(list) end

---@param items table<any, number>
---@return any
function random.weighted(items) return default:weighted(items) end

---@generic T
---@param list T[]
---@return T[]
function random.shuffle(list) return default:shuffle(list) end

---@generic T
---@param list T[]
---@param k integer
---@return T[]
function random.sample(list, k) return default:sample(list, k) end

--- `n` bytes from the system's CSPRNG.
---
--- ```lua
--- local token = random.bytes(32)
--- ```
---@param n integer
---@return string
function random.bytes(n) return random.secure:bytes(n) end

--- A uniform integer in [a, b] from the system's CSPRNG.
---
--- ```lua
--- local code = random.secure_int(100000, 999999)
--- ```
---@param a integer|std.int64.value
---@param b integer|std.int64.value
---@return integer|std.int64.value
function random.secure_int(a, b) return random.secure:int(a, b) end

return random
