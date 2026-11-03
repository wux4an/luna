-- Random numbers: generators that repeat their sequence from a seed, the system's
-- CSPRNG for secrets, and helpers such as [`choice`] and [`shuffle`].
--
-- [`new`] makes a generator that gives the same numbers for the same seed, on every
-- target, which suits simulations and tests. [`secure`] and [`bytes`] read the
-- system's CSPRNG, for tokens and keys: use them when an attacker must not guess the
-- numbers. The module functions use a default generator that the system seeds once.
-- `math.random` is not changed.
--
-- # Examples
--
-- ```lua
-- local random = require("@std.random")
-- random.new(42):int(1, 6) --> 1
-- random.new(42):float() --> 0.08386297105988216
-- local token = random.bytes(32)
-- #token --> 32
-- ```
--
-- # Topics
--
-- ## Generators
-- - [`new`]
-- - [`secure`]
--
-- ## Numbers
-- - [`float`]
-- - [`int`]
-- - [`normal`]
-- - [`bool`]
--
-- ## Choosing
-- - [`choice`]
-- - [`weighted`]
-- - [`shuffle`]
-- - [`sample`]
--
-- ## Bytes and secrets
-- - [`bytes`]
-- - [`secure_int`]

-- Developer notes: a mixed module. The generators, their state and getrandom are in the
-- native core (native.c, @std.random.native). The helpers are Lua methods of every
-- generator. The spec is internals/specs/std-random.md.
require("@std.int64") -- int returns int64 for int64 bounds: link it in binaries
local core = require("@std.random.native")

--- A random number generator, made by [`new`] or [`secure`].
---
--- The methods `float`, `int`, `bytes` and `seed` are native, and the helpers below are
--- written in Lua on top of them. `seed` is not available on `secure`.
---
--- # Examples
---
--- ```lua
--- local rng = random.new(42)
--- rng:int(1, 6) --> 1
--- rng:choice({"red", "green", "blue"}) --> "red"
--- ```
---@class std.random.generator
--- Returns a uniform number in [0, 1), from 53 random bits.
---
--- # Examples
---
--- ```lua
--- random.new(42):float() --> 0.08386297105988216
--- ```
---@field float fun(self: std.random.generator): number
--- Returns a uniform integer in [a, b], without modulo bias. Int64 bounds give an int64 value.
---
--- # Examples
---
--- ```lua
--- random.new(42):int(1, 6) --> 1
--- ```
---@field int fun(self: std.random.generator, a: integer|std.int64.value, b: integer|std.int64.value): integer|std.int64.value
--- Returns `n` random bytes from the generator's sequence.
---
--- # Examples
---
--- ```lua
--- #random.new(42):bytes(16) --> 16
--- ```
---
--- # Raises
---
--- Raises if `n` is not a non-negative integer.
---@field bytes fun(self: std.random.generator, n: integer): string
--- Restarts the sequence from `seed`, or from the system when `seed` is nil, and returns the
--- generator. It is not available on `random.secure`.
---
--- # Examples
---
--- ```lua
--- random.new(1):seed(42):float() --> 0.08386297105988216
--- ```
---
--- # Raises
---
--- Raises if `seed` is not a valid seed (see `random.new`), or when called on `random.secure`.
---@field seed fun(self: std.random.generator, seed?: integer|std.int64.value|string): std.random.generator
local methods = core.methods

--- Returns `true` with probability `p`.
---
--- `p` is from 0 to 1; it is 0.5 when nil.
---
--- # Examples
---
--- ```lua
--- random.new(42):bool(0.1) --> true
--- random.new(42):bool(0.05) --> false
--- ```
---
--- # Raises
---
--- Raises if `p` is not a number from 0 to 1.
---@param p? number the probability of `true`; 0.5 when nil
---@return boolean result whether the draw is `true`
function methods:bool(p)
  if p == nil then p = 0.5 end
  if type(p) ~= "number" or not (p >= 0 and p <= 1) then
    error("random.bool: the probability must be a number in [0, 1]", 2)
  end
  return self:float() < p
end

--- Returns a number from a normal distribution, by the Box-Muller method.
---
--- The mean is 0 and the standard deviation is 1 when they are nil.
---
--- # Examples
---
--- ```lua
--- type(random.new(42):normal(170, 10)) --> "number"
--- ```
---@param mean? number the mean; 0 when nil
---@param stdev? number the standard deviation; 1 when nil
---@return number value a number from the distribution
function methods:normal(mean, stdev)
  local u1 = 1 - self:float() -- (0, 1]: log(0) is impossible
  local u2 = self:float()
  return (mean or 0) + (stdev or 1) * math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2)
end

--- Returns a random element of `list`, or `nil` when `list` is empty.
---
--- # Examples
---
--- ```lua
--- random.new(42):choice({"red", "green", "blue"}) --> "red"
--- random.new(42):choice({}) --> nil
--- ```
---@generic T
---@param list T[] the elements to choose from
---@return T? item the chosen element, or nil when `list` is empty
function methods:choice(list)
  local n = #list
  if n == 0 then return nil end
  return list[self:int(1, n)]
end

--- Shuffles `list` in place with the Fisher-Yates method, and returns it.
---
--- # Examples
---
--- ```lua
--- random.new(42):shuffle({1, 2, 3, 4}) --> {4, 2, 1, 3}
--- ```
---@generic T
---@param list T[] the list to shuffle; it is changed
---@return T[] list the same list, shuffled
function methods:shuffle(list)
  for i = #list, 2, -1 do
    local j = self:int(1, i)
    list[i], list[j] = list[j], list[i]
  end
  return list
end

--- Returns `k` distinct elements of `list`, in random order, as a new list.
---
--- `list` is not changed.
---
--- # Examples
---
--- ```lua
--- random.new(42):sample({"ana", "bo", "cy", "di"}, 3) --> {"cy", "bo", "di"}
--- ```
---
--- # Raises
---
--- Raises if `k` is not an integer from 0 to the length of `list`.
---@generic T
---@param list T[] the elements to choose from
---@param k integer how many elements to take
---@return T[] elements the `k` elements, in random order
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

--- Returns a key of `items`, picked with a probability proportional to its weight.
---
--- `items` is a table of `{key = weight}`, or a list of weights, in which case the
--- key is the index. A key with weight 0 is never picked.
---
--- # Examples
---
--- ```lua
--- random.new(42):weighted({common = 9, rare = 1}) --> "common"
--- random.new(42):weighted({1, 0, 2}) --> 1
--- random.new(42):weighted({0, 0, 1}) --> 3
--- ```
---
--- # Raises
---
--- Raises if a weight is negative or not a number, or if all the weights are zero.
---@param items table<any, number> the weights, by key, or a list of weights
---@return any key the key picked, or the index of the weight picked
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

--- The module's table: its functions make and use generators.
---@class std.random
local random = {}

--- Returns a new generator. It repeats its sequence when `seed` is given.
---
--- A seed of the same value gives the same numbers on every target and in every version.
---
--- # Examples
---
--- ```lua
--- local rng = random.new(42)
--- rng:float() --> 0.08386297105988216
--- ```
---
--- # Raises
---
--- Raises if `seed` is a number that is not an integer within ±2^53, or a value of another
--- type.
---@param seed? integer|std.int64.value|string the seed; a string is hashed. Random when nil
---@return std.random.generator generator the new generator
function random.new(seed) return core.new(seed) end

--- A generator backed by the system's CSPRNG, for tokens, keys and anything an attacker
--- must not guess.
---
--- It has the same methods as [`new`]'s generators, except `seed`.
---
--- # Examples
---
--- ```lua
--- local pin = random.secure:int(0, 9999)
--- pin >= 0 and pin <= 9999 --> true
--- ```
---@type std.random.generator
random.secure = core.secure()

local default = core.new()

--- Returns a uniform number in [0, 1) from the module's generator.
---
--- The module's generator is seeded once from the system.
---
--- # Examples
---
--- ```lua
--- local x = random.float()
--- x >= 0 and x < 1 --> true
--- ```
---@return number value a uniform number in [0, 1)
function random.float() return default:float() end

--- Returns a uniform integer in [a, b] from the module's generator, without modulo bias.
---
--- # Examples
---
--- ```lua
--- local roll = random.int(1, 6)
--- roll >= 1 and roll <= 6 --> true
--- ```
---@param a integer|std.int64.value the lowest value, included
---@param b integer|std.int64.value the highest value, included
---@return integer|std.int64.value value a uniform integer in [a, b]
function random.int(a, b) return default:int(a, b) end

--- Returns `true` with probability `p`, from the module's generator.
---
--- # Examples
---
--- ```lua
--- type(random.bool()) --> "boolean"
--- ```
---@param p? number the probability of `true`; 0.5 when nil
---@return boolean result whether the draw is `true`
function random.bool(p) return default:bool(p) end

--- Returns a number from a normal distribution, from the module's generator.
---
--- # Examples
---
--- ```lua
--- type(random.normal(170, 10)) --> "number"
--- ```
---@param mean? number the mean; 0 when nil
---@param stdev? number the standard deviation; 1 when nil
---@return number value a number from the distribution
function random.normal(mean, stdev) return default:normal(mean, stdev) end

--- Returns a random element of `list`, from the module's generator, or `nil` when `list` is
--- empty.
---
--- # Examples
---
--- ```lua
--- random.choice({"heads", "tails"}) ~= nil --> true
--- random.choice({}) --> nil
--- ```
---@generic T
---@param list T[] the elements to choose from
---@return T? item the chosen element, or nil when `list` is empty
function random.choice(list) return default:choice(list) end

--- Returns a key of `items` picked by weight, from the module's generator.
---
--- # Examples
---
--- ```lua
--- random.weighted({only = 1}) --> "only"
--- ```
---@param items table<any, number> the weights, by key, or a list of weights
---@return any key the key picked, or the index of the weight picked
function random.weighted(items) return default:weighted(items) end

--- Shuffles `list` in place, from the module's generator, and returns it.
---
--- # Examples
---
--- ```lua
--- #random.shuffle({1, 2, 3}) --> 3
--- ```
---@generic T
---@param list T[] the list to shuffle; it is changed
---@return T[] list the same list, shuffled
function random.shuffle(list) return default:shuffle(list) end

--- Returns `k` distinct elements of `list`, in random order, from the module's generator.
---
--- # Examples
---
--- ```lua
--- #random.sample({1, 2, 3}, 2) --> 2
--- ```
---
--- # Raises
---
--- Raises if `k` is not an integer from 0 to the length of `list`.
---@generic T
---@param list T[] the elements to choose from
---@param k integer how many elements to take
---@return T[] elements the `k` elements, in random order
function random.sample(list, k) return default:sample(list, k) end

--- Returns `n` random bytes from the system's CSPRNG.
---
--- # Examples
---
--- ```lua
--- local token = random.bytes(32)
--- #token --> 32
--- ```
---
--- # Raises
---
--- Raises if `n` is not a non-negative integer.
---@param n integer the number of bytes
---@return string bytes the random bytes
function random.bytes(n) return random.secure:bytes(n) end

--- Returns a uniform integer in [a, b] from the system's CSPRNG.
---
--- # Examples
---
--- ```lua
--- local code = random.secure_int(100000, 999999)
--- code >= 100000 and code <= 999999 --> true
--- ```
---@param a integer|std.int64.value the lowest value, included
---@param b integer|std.int64.value the highest value, included
---@return integer|std.int64.value value a uniform integer in [a, b]
function random.secure_int(a, b) return random.secure:int(a, b) end

return random
