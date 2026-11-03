-- Stores passwords correctly, with Argon2id, and checks old bcrypt hashes too.
-- It also tells when a stored hash should be upgraded.
--
-- A hash is a PHC string that starts with `$argon2id$`, and it holds its own random
-- salt. bcrypt hashes from an old database still verify, so the database can be
-- migrated; the hashes that `hash` makes are always Argon2id. Wrong arguments and unknown options raise.
-- A malformed stored hash returns `nil, message, code`.
--
-- # Examples
--
-- ```lua
-- local password = require("@std.password")
-- local stored = password.hash("correct horse")
-- password.verify("correct horse", stored) --> true
-- password.verify("wrong", stored) --> false
-- password.needs_rehash(stored) --> false
-- ```
--
-- # Topics
--
-- ## Storing a password
-- - [`hash`]
--
-- ## Checking a password
-- - [`verify`]
--
-- ## Upgrading stored hashes
-- - [`needs_rehash`]

-- (Developer note: a Lua module over @std.crypto (Argon2id is crypto.argon2id) and the
-- native core @std.crypto.native (bcrypt, base64). The spec is internals/specs/std-password.md.)
local crypto = require("@std.crypto")
local core = require("@std.crypto.native")

---@class std.password
local password = {}

-- OWASP Password Storage Cheat Sheet: Argon2id with m = 19 MiB, t = 2,
-- p = 1. Below the floor (8 MiB, one pass) hash raises.
local DEFAULTS = { memory = 19456, iterations = 2, parallelism = 1 }
local FLOOR_MEMORY = 8192
local SALT, LENGTH = 16, 32

local function check_string(value, n, func)
  if type(value) ~= "string" then
    error(("bad argument #%d to '%s' (string expected, got %s)"):format(n, func, type(value)), 3)
  end
end

-- Parameters from `opts` over the defaults, checked.
local function parameters(opts, func)
  if opts ~= nil and type(opts) ~= "table" then
    error(("bad argument #2 to '%s' (table expected, got %s)"):format(func, type(opts)), 3)
  end
  opts = opts or {}
  for key in pairs(opts) do
    if DEFAULTS[key] == nil then error(("password.%s: unknown option '%s'"):format(func, tostring(key)), 3) end
  end
  local p = {}
  for key, default in pairs(DEFAULTS) do
    local value = opts[key] or default
    if type(value) ~= "number" or value ~= math.floor(value) then
      error(("password.%s: %s must be an integer"):format(func, key), 3)
    end
    p[key] = value
  end
  if p.memory < FLOOR_MEMORY then
    error(("password.%s: memory below %d KiB is too weak"):format(func, FLOOR_MEMORY), 3)
  end
  if p.iterations < 1 then error(("password.%s: iterations must be at least 1"):format(func), 3) end
  if p.parallelism < 1 or p.parallelism > 255 then
    error(("password.%s: parallelism must be in 1..255"):format(func), 3)
  end
  return p
end

-- PHC base64: the standard alphabet without padding.
local function encode(bytes)
  return (core.base64_encode(bytes):gsub("=", ""))
end

local function decode(text)
  if #text % 4 == 1 then return nil end
  return core.base64_decode(text .. ("="):rep((4 - #text % 4) % 4))
end

local function invalid(func, what)
  return nil, ("password.%s: %s"):format(func, what), "invalid"
end

-- A stored hash -> {kind = "argon2id", memory, iterations, parallelism,
-- salt, hash} or {kind = "bcrypt"}, or nil, message, "invalid".
local function parse(stored, func)
  if stored:match("^%$2[aby]%$%d%d%$[%./%w]+$") and #stored == 60 then
    return { kind = "bcrypt" }
  end
  local v, m, t, p, salt, hash = stored:match("^%$argon2id%$v=(%d+)%$m=(%d+),t=(%d+),p=(%d+)%$([%w+/]+)%$([%w+/]+)$")
  if not v then
    if stored:match("^%$argon2[id]%$") then return invalid(func, "only Argon2id hashes are supported") end
    return invalid(func, "not an Argon2id or bcrypt hash")
  end
  if v ~= "19" then return invalid(func, "unsupported Argon2 version " .. v) end
  m, t, p = tonumber(m), tonumber(t), tonumber(p)
  salt, hash = decode(salt), decode(hash)
  if not salt or not hash then return invalid(func, "bad base64 in the hash") end
  if p < 1 or p > 255 or m < 8 * p or m > 4194304 or t < 1 or t > 1000 or #salt < 8 or #hash < 4 or #hash > 1024 then
    return invalid(func, "parameters out of range")
  end
  return { kind = "argon2id", memory = m, iterations = t, parallelism = p, salt = salt, hash = hash }
end

---The costs of [`hash`].
---@class std.password.hash_options
---@field memory? integer the memory cost in KiB; default 19456
---@field iterations? integer the passes over the memory; default 2
---@field parallelism? integer the lanes of work; default 1

--- Returns an Argon2id hash of `pw`, as a PHC string.
---
--- The hash holds a random 16-byte salt and a 32-byte digest. The defaults follow the
--- OWASP minimum: 19 MiB of memory, 2 iterations and 1 lane. `memory` is at least 8192
--- KiB, `iterations` at least 1, and `parallelism` from 1 to 255. Lower values raise.
---
--- # Examples
---
--- ```lua
--- local stored = password.hash("correct horse")
--- stored:match("^%$argon2id%$v=19%$m=19456,t=2,p=1%$") ~= nil --> true
--- ```
---
--- With other costs:
---
--- ```lua
--- local stored = password.hash("correct horse", {memory = 65536, iterations = 3})
--- stored:match("m=(%d+),t=(%d+),p=(%d+)") --> "65536", "3", "1"
--- ```
---
--- # Raises
---
--- Raises if `pw` is not a string, an option is unknown or not an integer, or a cost is below its minimum.
---
--- ```lua should-raise
--- password.hash("correct horse", {memory = 1024})
--- ```
---@param pw string the password
---@param opts? std.password.hash_options the memory, iterations and lanes of the cost
---@return string stored the hash, as a PHC string
function password.hash(pw, opts)
  check_string(pw, 1, "hash")
  local p = parameters(opts, "hash")
  local salt = crypto.random(SALT)
  local hash = crypto.argon2id(pw, salt, {
    memory = p.memory,
    iterations = p.iterations,
    parallelism = p.parallelism,
    length = LENGTH,
  })
  return ("$argon2id$v=19$m=%d,t=%d,p=%d$%s$%s"):format(p.memory, p.iterations, p.parallelism, encode(salt),
    encode(hash))
end

--- Returns `true` if `pw` matches `stored`, and `false` if it does not.
---
--- `stored` is an Argon2id PHC string (version 19), or a bcrypt hash that starts with
--- `$2a$`, `$2b$` or `$2y$`. As bcrypt itself does, a bcrypt check uses only the first 72
--- bytes of the password. The comparison takes the same time wherever the hashes differ.
---
--- # Examples
---
--- ```lua
--- local stored = password.hash("correct horse")
--- password.verify("correct horse", stored) --> true
--- password.verify("wrong", stored) --> false
--- ```
---
--- A bcrypt hash from an old database verifies as well:
---
--- ```lua
--- password.verify("U*U", "$2a$05$CCCCCCCCCCCCCCCCCCCCC.E5YPO9kmyuRGyh0XouQYb4YMJKvyOeW") --> true
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: `stored` is not a supported hash, or its parameters are out of range.
---
--- ```lua
--- local ok, message, code = password.verify("x", "not a hash")
--- code --> "invalid"
--- ```
---@param pw string the password to check
---@param stored string the stored hash
---@return boolean? ok whether `pw` matches `stored`
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function password.verify(pw, stored)
  check_string(pw, 1, "verify")
  check_string(stored, 2, "verify")
  local h, message, code = parse(stored, "verify")
  if not h then return nil, message, code end
  if h.kind == "bcrypt" then
    local ok = core.bcrypt_check(pw, stored)
    if ok == nil then return invalid("verify", "malformed bcrypt hash") end
    return ok
  end
  local hash = crypto.argon2id(pw, h.salt, {
    memory = h.memory,
    iterations = h.iterations,
    parallelism = h.parallelism,
    length = #h.hash,
  })
  return crypto.equal(hash, h.hash)
end

--- Returns `true` if `stored` should be hashed again.
---
--- It is a bcrypt hash, or its parameters are weaker than `opts`, or its salt or digest is
--- shorter than this module makes them.
---
--- Call it after a successful [`verify`]. When it returns `true`, hash the password
--- again with [`hash`] and store the result. `opts` defaults to the costs of [`hash`],
--- and bad options raise, as in [`hash`].
---
--- # Examples
---
--- ```lua
--- local stored = password.hash("correct horse")
--- password.needs_rehash(stored) --> false
--- password.needs_rehash(stored, {iterations = 3}) --> true
--- ```
---
--- A bcrypt hash always needs a rehash:
---
--- ```lua
--- password.needs_rehash("$2a$05$CCCCCCCCCCCCCCCCCCCCC.E5YPO9kmyuRGyh0XouQYb4YMJKvyOeW") --> true
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: `stored` is not a supported hash, or its parameters are out of range.
---@param stored string the stored hash
---@param opts? std.password.hash_options the costs to compare with; the defaults of [`hash`] by default
---@return boolean? rehash whether `stored` should be replaced
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function password.needs_rehash(stored, opts)
  check_string(stored, 1, "needs_rehash")
  local p = parameters(opts, "needs_rehash")
  local h, message, code = parse(stored, "needs_rehash")
  if not h then return nil, message, code end
  if h.kind == "bcrypt" then return true end
  return h.memory < p.memory or h.iterations < p.iterations or h.parallelism < p.parallelism or #h.salt < SALT
    or #h.hash < LENGTH
end

return password
