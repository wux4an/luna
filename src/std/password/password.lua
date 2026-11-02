-- @std.password: store passwords correctly (internals/specs/std-password.md).
-- New hashes are Argon2id PHC strings with OWASP's parameters; bcrypt
-- hashes ($2a$, $2b$, $2y$) verify, to migrate old databases. A Lua module
-- over @std.crypto (Argon2id) and its native core (bcrypt, base64).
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

--- An Argon2id hash of `pw` as a PHC string, with a random 16-byte salt and
--- a 32-byte hash. `opts.memory` (KiB, default 19456), `opts.iterations`
--- (2) and `opts.parallelism` (1) follow OWASP's minimum; weaker than 8 MiB
--- or one pass raises.
---
--- ```lua
--- local stored = password.hash("correct horse")
--- -- "$argon2id$v=19$m=19456,t=2,p=1$<salt>$<hash>"
--- ```
---@param pw string
---@param opts? {memory?: integer, iterations?: integer, parallelism?: integer}
---@return string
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

--- Whether `pw` matches `stored`: an Argon2id PHC string or a bcrypt hash
--- (`$2a$`, `$2b$`, `$2y$`; as bcrypt, only the first 72 bytes count).
--- The comparison takes constant time. A malformed or unsupported hash
--- returns `nil, message, "invalid"`.
---
--- ```lua
--- # local input = "hunter2"
--- # local stored = password.hash(input)
--- # local user = {password_hash = stored}
--- # local function login() end
--- # local function save() end
--- if password.verify(input, user.password_hash) then login(user) end
--- ```
---@param pw string
---@param stored string
---@return boolean? ok
---@return string? message
---@return string? code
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

--- Whether `stored` should be replaced by a new `password.hash` (after a
--- successful verify): it is bcrypt, or its parameters are weaker than
--- `opts` (or the defaults), or its salt or hash are shorter than this
--- module makes them. A malformed hash returns `nil, message, "invalid"`.
---
--- ```lua
--- # local input = "hunter2"
--- # local stored = password.hash(input)
--- # local user = {password_hash = stored}
--- # local function login() end
--- # local function save() end
--- if password.verify(input, stored) and password.needs_rehash(stored) then
---     save(password.hash(input))
--- end
--- ```
---@param stored string
---@param opts? {memory?: integer, iterations?: integer, parallelism?: integer}
---@return boolean? rehash
---@return string? message
---@return string? code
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
