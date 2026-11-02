-- @std.crypto: modern cryptography that is hard to misuse
-- (internals/specs/std-crypto.md). A mixed module: the primitives are in the
-- native core (src/std/crypto/native.c, @std.crypto.native) on
-- TF-PSA-Crypto (Mbed TLS 4.x's PSA API) and Monocypher, fetched through
-- scripts/deps.lock; this file is the API.
--
-- Data errors (a failed authentication, a bad key file) return
-- `nil, message, "invalid"`; wrong arguments, unknown algorithms and
-- options raise. Secrets are Lua strings: they cannot be wiped from memory.
local core = require("@std.crypto.native")

---@class std.crypto
local crypto = {}

---@alias std.crypto.hash "md5"|"sha1"|"sha224"|"sha256"|"sha384"|"sha512"|"sha3_224"|"sha3_256"|"sha3_384"|"sha3_512"|"blake2b"

local function fail_arg(n, func, message)
  error(("bad argument #%d to '%s' (%s)"):format(n, func, message), 3)
end

local function check_string(value, n, func)
  if type(value) ~= "string" then fail_arg(n, func, "string expected, got " .. type(value)) end
end

-- Raises unless `opts` is nil or a table whose keys are all in `allowed`.
local function check_opts(opts, n, func, allowed)
  if opts == nil then return {} end
  if type(opts) ~= "table" then fail_arg(n, func, "table expected, got " .. type(opts)) end
  for key in pairs(opts) do
    if not allowed[key] then error(("crypto.%s: unknown option '%s'"):format(func, tostring(key)), 3) end
  end
  return opts
end

local function tohex(s)
  return (s:gsub(".", function(c) return ("%02x"):format(c:byte()) end))
end

-- opts.size: only for blake2b (1..64 bytes).
local function digest_size(alg, opts, func)
  if opts.size == nil then return nil end
  if alg ~= "blake2b" then error(("crypto.%s: size is only for blake2b"):format(func), 3) end
  local size = opts.size
  if type(size) ~= "number" or size < 1 or size > 64 or size ~= math.floor(size) then
    error(("crypto.%s: size must be an integer in 1..64"):format(func), 3)
  end
  return size
end

local HASH_OPTIONS = { raw = true, size = true }

--- The digest of `data`: lowercase hex, or raw bytes with `opts.raw`.
--- `alg` is `md5`, `sha1` (legacy checksums only), `sha224`, `sha256`,
--- `sha384`, `sha512`, `sha3_224`, `sha3_256`, `sha3_384`, `sha3_512` or
--- `blake2b` (`opts.size`: 1–64 bytes, default 64).
---
--- ```lua
--- # local crypto = require("@std.crypto")
--- # local data, secret, body, received = "some data", "k3y", "hello", ""
--- # local expected_token, given_token = "t0ken", "t0ken"
--- # local shared_secret, password, passphrase, salt = ("s"):rep(32), "hunter2", "correct horse", "saltsalt"
--- # local chunks = coroutine.wrap(function() coroutine.yield("lu") coroutine.yield("na") end)
--- # local their_public = crypto.x25519.keypair().public
--- # local key = crypto.ecdsa.keypair()
--- # local sig = key:sign(body)
--- # local function reject() end
--- crypto.hash("sha256", "luna")
--- crypto.hash("blake2b", data, {size = 32, raw = true})
--- ```
---@param alg std.crypto.hash
---@param data string
---@param opts? {raw?: boolean, size?: integer}
---@return string
function crypto.hash(alg, data, opts)
  opts = check_opts(opts, 3, "hash", HASH_OPTIONS)
  check_string(data, 2, "hash")
  local digest = core.hash(alg, data, digest_size(alg, opts, "hash"))
  return opts.raw and digest or tohex(digest)
end

for _, alg in ipairs({ "md5", "sha1", "sha224", "sha256", "sha384", "sha512", "sha3_224", "sha3_256", "sha3_384",
  "sha3_512", "blake2b" }) do
  crypto[alg] = function(data, opts) return crypto.hash(alg, data, opts) end
end

--- Shortcuts: `crypto.md5(data, opts?)` … `crypto.blake2b(data, opts?)`,
--- the same as `crypto.hash(alg, data, opts?)`.
---
--- ```lua
--- crypto.sha256("luna")  --> "a7…" (64 hex digits)
--- ```
---@type fun(data: string, opts?: {raw?: boolean}): string
---@diagnostic disable-next-line: self-assignment
crypto.sha256 = crypto.sha256 -- made with the others above; written again for its annotation

---@class std.crypto.hasher
---@field update fun(self: std.crypto.hasher, data: string): std.crypto.hasher
---@field digest fun(self: std.crypto.hasher, opts?: {raw?: boolean}): string

--- A streaming hash: `update(data)` (chainable) and `digest(opts?)`, which
--- can be called again after more updates.
---
--- ```lua
--- # local crypto = require("@std.crypto")
--- # local data, secret, body, received = "some data", "k3y", "hello", ""
--- # local expected_token, given_token = "t0ken", "t0ken"
--- # local shared_secret, password, passphrase, salt = ("s"):rep(32), "hunter2", "correct horse", "saltsalt"
--- # local chunks = coroutine.wrap(function() coroutine.yield("lu") coroutine.yield("na") end)
--- # local their_public = crypto.x25519.keypair().public
--- # local key = crypto.ecdsa.keypair()
--- # local sig = key:sign(body)
--- # local function reject() end
--- local h = crypto.hasher("sha256")
--- for chunk in chunks do h:update(chunk) end
--- print(h:digest())
--- ```
---@param alg std.crypto.hash
---@param opts? {size?: integer}
---@return std.crypto.hasher
function crypto.hasher(alg, opts)
  opts = check_opts(opts, 2, "hasher", { size = true })
  local h = core.hasher(alg, digest_size(alg, opts, "hasher"))
  return setmetatable({}, {
    __index = {
      update = function(self, data)
        check_string(data, 1, "update")
        h:update(data)
        return self
      end,
      digest = function(_, digest_opts)
        digest_opts = check_opts(digest_opts, 1, "digest", { raw = true })
        local d = h:digest()
        return digest_opts.raw and d or tohex(d)
      end,
    },
  })
end

-- MD5 is offered as a checksum only: never in a MAC or a KDF.
local function check_keyed(alg, func)
  if alg == "md5" then error(("crypto.%s: md5 is a legacy checksum, not for keys or MACs"):format(func), 3) end
end

--- HMAC of `data` with `key` (SHA-1, SHA-2 or SHA-3); `blake2b` uses
--- BLAKE2b's keyed mode (a key of at most 64 bytes, `opts.size`). Hex, or
--- raw bytes with `opts.raw`. Compare MACs with `crypto.equal`.
---
--- ```lua
--- # local crypto = require("@std.crypto")
--- # local data, secret, body, received = "some data", "k3y", "hello", ""
--- # local expected_token, given_token = "t0ken", "t0ken"
--- # local shared_secret, password, passphrase, salt = ("s"):rep(32), "hunter2", "correct horse", "saltsalt"
--- # local chunks = coroutine.wrap(function() coroutine.yield("lu") coroutine.yield("na") end)
--- # local their_public = crypto.x25519.keypair().public
--- # local key = crypto.ecdsa.keypair()
--- # local sig = key:sign(body)
--- # local function reject() end
--- local mac = crypto.hmac("sha256", secret, body)
--- if not crypto.equal(mac, received) then reject() end
--- ```
---@param alg std.crypto.hash
---@param key string
---@param data string
---@param opts? {raw?: boolean, size?: integer}
---@return string
function crypto.hmac(alg, key, data, opts)
  opts = check_opts(opts, 4, "hmac", HASH_OPTIONS)
  check_string(key, 2, "hmac")
  check_string(data, 3, "hmac")
  check_keyed(alg, "hmac")
  local mac = core.hmac(alg, key, data, digest_size(alg, opts, "hmac"))
  return opts.raw and mac or tohex(mac)
end

--- Whether two strings are equal, in time that does not depend on where
--- they differ (for MACs, tokens and hashes).
---
--- ```lua
--- # local crypto = require("@std.crypto")
--- # local data, secret, body, received = "some data", "k3y", "hello", ""
--- # local expected_token, given_token = "t0ken", "t0ken"
--- # local shared_secret, password, passphrase, salt = ("s"):rep(32), "hunter2", "correct horse", "saltsalt"
--- # local chunks = coroutine.wrap(function() coroutine.yield("lu") coroutine.yield("na") end)
--- # local their_public = crypto.x25519.keypair().public
--- # local key = crypto.ecdsa.keypair()
--- # local sig = key:sign(body)
--- # local function reject() end
--- crypto.equal(expected_token, given_token)
--- ```
---@param a string
---@param b string
---@return boolean
function crypto.equal(a, b)
  check_string(a, 1, "equal")
  check_string(b, 2, "equal")
  return core.equal(a, b)
end

-- The hashes HKDF and PBKDF2 accept (HMAC-based: not blake2b).
local function check_kdf_hash(alg, func)
  check_keyed(alg, func)
  if alg == "blake2b" then error(("crypto.%s: blake2b has no HMAC; use a SHA-2 or SHA-3 hash"):format(func), 3) end
  return core.hash_size(alg)
end

--- HKDF (RFC 5869): `length` bytes (default: the hash size, at most 255
--- times it) of key material from `ikm`, with optional `salt` and `info`.
--- Returns raw bytes.
---
--- ```lua
--- # local crypto = require("@std.crypto")
--- # local data, secret, body, received = "some data", "k3y", "hello", ""
--- # local expected_token, given_token = "t0ken", "t0ken"
--- # local shared_secret, password, passphrase, salt = ("s"):rep(32), "hunter2", "correct horse", "saltsalt"
--- # local chunks = coroutine.wrap(function() coroutine.yield("lu") coroutine.yield("na") end)
--- # local their_public = crypto.x25519.keypair().public
--- # local key = crypto.ecdsa.keypair()
--- # local sig = key:sign(body)
--- # local function reject() end
--- local key = crypto.hkdf("sha256", shared_secret, {info = "luna v1 encryption", length = 32})
--- ```
---@param alg std.crypto.hash
---@param ikm string
---@param opts? {salt?: string, info?: string, length?: integer}
---@return string
function crypto.hkdf(alg, ikm, opts)
  opts = check_opts(opts, 3, "hkdf", { salt = true, info = true, length = true })
  check_string(ikm, 2, "hkdf")
  local size = check_kdf_hash(alg, "hkdf")
  local length = opts.length or size
  if type(length) ~= "number" or length < 1 or length > 255 * size or length ~= math.floor(length) then
    error(("crypto.hkdf: length must be an integer in 1..%d"):format(255 * size), 2)
  end
  if opts.salt ~= nil then check_string(opts.salt, 3, "hkdf") end
  if opts.info ~= nil then check_string(opts.info, 3, "hkdf") end
  return core.hkdf(alg, ikm, opts.salt or "", opts.info or "", length)
end

--- PBKDF2-HMAC: `length` bytes from `password` and `salt`. For
--- interoperability with existing formats; to store passwords use
--- `@std.password`. Returns raw bytes.
---
--- ```lua
--- # local crypto = require("@std.crypto")
--- # local data, secret, body, received = "some data", "k3y", "hello", ""
--- # local expected_token, given_token = "t0ken", "t0ken"
--- # local shared_secret, password, passphrase, salt = ("s"):rep(32), "hunter2", "correct horse", "saltsalt"
--- # local chunks = coroutine.wrap(function() coroutine.yield("lu") coroutine.yield("na") end)
--- # local their_public = crypto.x25519.keypair().public
--- # local key = crypto.ecdsa.keypair()
--- # local sig = key:sign(body)
--- # local function reject() end
--- local key = crypto.pbkdf2("sha256", password, salt, 600000, 32)
--- ```
---@param alg std.crypto.hash
---@param password string
---@param salt string
---@param iterations integer
---@param length integer
---@return string
function crypto.pbkdf2(alg, password, salt, iterations, length)
  check_string(password, 2, "pbkdf2")
  check_string(salt, 3, "pbkdf2")
  check_kdf_hash(alg, "pbkdf2")
  if type(iterations) ~= "number" or iterations < 1 or iterations ~= math.floor(iterations) then
    fail_arg(4, "pbkdf2", "iterations must be a positive integer")
  end
  if type(length) ~= "number" or length < 1 or length ~= math.floor(length) then
    fail_arg(5, "pbkdf2", "length must be a positive integer")
  end
  return core.pbkdf2(alg, password, salt, iterations, length)
end

---@class std.crypto.aead
---@field seal fun(key: string, plaintext: string, opts?: {nonce?: string, aad?: string}): string
---@field open fun(key: string, sealed: string, opts?: {aad?: string}): string?, string?, string?
---@field encrypt fun(key: string, nonce: string, plaintext: string, aad?: string): string
---@field decrypt fun(key: string, nonce: string, ciphertext_and_tag: string, aad?: string): string?, string?, string?

local TAG = 16

-- One authenticated-encryption scheme: `kind` for the core, its key sizes
-- and its nonce size.
local function aead(kind, key_sizes, nonce_size)
  local function check_key(key, func)
    check_string(key, 1, func)
    if not key_sizes[#key] then
      error(("crypto.%s.%s: the key must have %s bytes, got %d"):format(kind, func,
        key_sizes.text, #key), 3)
    end
  end
  local function check_nonce(nonce, func)
    if type(nonce) ~= "string" or #nonce ~= nonce_size then
      error(("crypto.%s.%s: the nonce must have %d bytes"):format(kind, func, nonce_size), 3)
    end
  end
  local function check_aad(aad, n, func)
    if aad ~= nil then check_string(aad, n, func) end
    return aad or ""
  end
  local scheme = {}

  function scheme.encrypt(key, nonce, plaintext, aad)
    check_key(key, "encrypt")
    check_nonce(nonce, "encrypt")
    check_string(plaintext, 3, "encrypt")
    return core.aead_encrypt(kind, key, nonce, plaintext, check_aad(aad, 4, "encrypt"))
  end

  function scheme.decrypt(key, nonce, sealed, aad)
    check_key(key, "decrypt")
    check_nonce(nonce, "decrypt")
    check_string(sealed, 3, "decrypt")
    local plain = core.aead_decrypt(kind, key, nonce, sealed, check_aad(aad, 4, "decrypt"))
    if not plain then
      return nil, ("crypto.%s.decrypt: authentication failed"):format(kind), "invalid"
    end
    return plain
  end

  function scheme.seal(key, plaintext, opts)
    opts = check_opts(opts, 3, kind .. ".seal", { nonce = true, aad = true })
    check_key(key, "seal")
    check_string(plaintext, 2, "seal")
    local nonce = opts.nonce
    if nonce == nil then nonce = core.random(nonce_size) end
    check_nonce(nonce, "seal")
    return nonce .. core.aead_encrypt(kind, key, nonce, plaintext, check_aad(opts.aad, 3, "seal"))
  end

  function scheme.open(key, sealed, opts)
    opts = check_opts(opts, 3, kind .. ".open", { aad = true })
    check_key(key, "open")
    check_string(sealed, 2, "open")
    if #sealed < nonce_size + TAG then
      return nil, ("crypto.%s.open: sealed data too short (%d bytes)"):format(kind, #sealed), "invalid"
    end
    local plain = core.aead_decrypt(kind, key, sealed:sub(1, nonce_size), sealed:sub(nonce_size + 1),
      check_aad(opts.aad, 3, "open"))
    if not plain then
      return nil, ("crypto.%s.open: authentication failed"):format(kind), "invalid"
    end
    return plain
  end

  return scheme
end

--- XChaCha20-Poly1305: 32-byte keys and 24-byte nonces, so random nonces
--- are safe. **The recommended default.** Every scheme has:
---
--- - `seal(key, plaintext, opts?)` → `nonce .. ciphertext .. tag`, with a
---   fresh random nonce (or `opts.nonce`) and `opts.aad` (data that is
---   authenticated but not encrypted);
--- - `open(key, sealed, opts?)` → the plaintext, or `nil, message,
---   "invalid"` if anything was changed (key, data, nonce, `aad`);
--- - `encrypt(key, nonce, plaintext, aad?)` / `decrypt(key, nonce,
---   ciphertext_and_tag, aad?)` for protocols that manage nonces.
---
--- ```lua
--- local key = crypto.random(32)
--- local sealed = crypto.xchacha20_poly1305.seal(key, "secret")
--- local plain = assert(crypto.xchacha20_poly1305.open(key, sealed))
--- ```
---@type std.crypto.aead
crypto.xchacha20_poly1305 = aead("xchacha20_poly1305", { [32] = true, text = "32" }, 24)

--- ChaCha20-Poly1305 (RFC 8439): 32-byte keys, 12-byte nonces (never reuse
--- one with the same key; `seal` picks random ones). Same functions as
--- `crypto.xchacha20_poly1305`.
---@type std.crypto.aead
crypto.chacha20_poly1305 = aead("chacha20_poly1305", { [32] = true, text = "32" }, 12)

--- AES-GCM: 16, 24 or 32-byte keys, 12-byte nonces (never reuse one with
--- the same key). Same functions as `crypto.xchacha20_poly1305`.
---@type std.crypto.aead
crypto.aes_gcm = aead("aes_gcm", { [16] = true, [24] = true, [32] = true, text = "16, 24 or 32" }, 12)

local function check_integer(value, low, high, func, what)
  if type(value) ~= "number" or value < low or value > high or value ~= math.floor(value) then
    error(("crypto.%s: %s must be an integer in %d..%d"):format(func, what, low, high), 3)
  end
  return value
end

--- Argon2id (RFC 9106), the memory-hard KDF: `opts.length` bytes (default
--- 32) from `password` and `salt` (at least 8 bytes). The cost is explicit:
--- `opts.memory` (KiB) and `opts.iterations` are required,
--- `opts.parallelism` defaults to 1; `opts.key` (a secret) and `opts.ad`
--- (associated data) are optional. To store passwords, use
--- `@std.password`, which picks the parameters and the format.
---
--- ```lua
--- # local crypto = require("@std.crypto")
--- # local data, secret, body, received = "some data", "k3y", "hello", ""
--- # local expected_token, given_token = "t0ken", "t0ken"
--- # local shared_secret, password, passphrase, salt = ("s"):rep(32), "hunter2", "correct horse", "saltsalt"
--- # local chunks = coroutine.wrap(function() coroutine.yield("lu") coroutine.yield("na") end)
--- # local their_public = crypto.x25519.keypair().public
--- # local key = crypto.ecdsa.keypair()
--- # local sig = key:sign(body)
--- # local function reject() end
--- local key = crypto.argon2id(passphrase, salt, {memory = 65536, iterations = 3})
--- ```
---@param password string
---@param salt string
---@param opts {memory: integer, iterations: integer, parallelism?: integer, length?: integer, key?: string, ad?: string}
---@return string
function crypto.argon2id(password, salt, opts)
  check_string(password, 1, "argon2id")
  check_string(salt, 2, "argon2id")
  opts = check_opts(opts, 3, "argon2id", {
    memory = true,
    iterations = true,
    parallelism = true,
    length = true,
    key = true,
    ad = true,
  })
  if #salt < 8 then error("crypto.argon2id: the salt must have at least 8 bytes", 2) end
  local lanes = check_integer(opts.parallelism or 1, 1, 255, "argon2id", "parallelism")
  local memory = check_integer(opts.memory, 8 * lanes, 4194304, "argon2id", "memory (KiB, 8 per lane at least)")
  local iterations = check_integer(opts.iterations, 1, 1000, "argon2id", "iterations")
  local length = check_integer(opts.length or 32, 4, 1024, "argon2id", "length")
  if opts.key ~= nil then check_string(opts.key, 3, "argon2id") end
  if opts.ad ~= nil then check_string(opts.ad, 3, "argon2id") end
  return core.argon2id(password, salt, memory, iterations, lanes, length, opts.key or "", opts.ad or "")
end

-- --- signatures and key exchange -------------------------------------------

local function check_size(value, size, n, func, what)
  check_string(value, n, func)
  if #value ~= size then
    error(("crypto.%s: %s must have %d bytes, got %d"):format(func, what, size, #value), 3)
  end
end

--- Ed25519 signatures (RFC 8032) on raw keys: `keypair(seed?)` →
--- `{public, secret}` (32 and 64 bytes; `seed`: 32 bytes for a
--- deterministic pair), `sign(secret, message)` → 64 bytes,
--- `verify(public, message, signature)` → boolean.
---
--- ```lua
--- local pair = crypto.ed25519.keypair()
--- local sig = crypto.ed25519.sign(pair.secret, "message")
--- crypto.ed25519.verify(pair.public, "message", sig)  --> true
--- ```
crypto.ed25519 = {}

---@param seed? string
---@return {public: string, secret: string}
function crypto.ed25519.keypair(seed)
  if seed == nil then seed = core.random(32) end
  check_size(seed, 32, 1, "ed25519.keypair", "the seed")
  local secret, public = core.ed25519_keypair(seed)
  return { public = public, secret = secret }
end

---@param secret string
---@param message string
---@return string
function crypto.ed25519.sign(secret, message)
  check_size(secret, 64, 1, "ed25519.sign", "the secret key")
  check_string(message, 2, "sign")
  return core.ed25519_sign(secret, message)
end

---@param public string
---@param message string
---@param signature string
---@return boolean
function crypto.ed25519.verify(public, message, signature)
  check_size(public, 32, 1, "ed25519.verify", "the public key")
  check_string(message, 2, "verify")
  check_string(signature, 3, "verify")
  return core.ed25519_verify(public, message, signature)
end

--- X25519 key exchange (RFC 7748): `keypair(secret?)` → `{public, secret}`
--- (32 bytes each), `shared(secret, peer_public)` → 32 bytes, or `nil,
--- message, "invalid"` when the peer's key is a low-order point. Feed the
--- shared secret to `crypto.hkdf`, never use it as a key directly.
---
--- ```lua
--- # local crypto = require("@std.crypto")
--- # local data, secret, body, received = "some data", "k3y", "hello", ""
--- # local expected_token, given_token = "t0ken", "t0ken"
--- # local shared_secret, password, passphrase, salt = ("s"):rep(32), "hunter2", "correct horse", "saltsalt"
--- # local chunks = coroutine.wrap(function() coroutine.yield("lu") coroutine.yield("na") end)
--- # local their_public = crypto.x25519.keypair().public
--- # local key = crypto.ecdsa.keypair()
--- # local sig = key:sign(body)
--- # local function reject() end
--- local mine = crypto.x25519.keypair()
--- local secret = assert(crypto.x25519.shared(mine.secret, their_public))
--- local key = crypto.hkdf("sha256", secret, {info = "app v1", length = 32})
--- ```
crypto.x25519 = {}

---@param secret? string
---@return {public: string, secret: string}
function crypto.x25519.keypair(secret)
  if secret == nil then secret = core.random(32) end
  check_size(secret, 32, 1, "x25519.keypair", "the secret key")
  return { public = core.x25519_public(secret), secret = secret }
end

---@param secret string
---@param peer_public string
---@return string? shared
---@return string? message
---@return string? code
function crypto.x25519.shared(secret, peer_public)
  check_size(secret, 32, 1, "x25519.shared", "the secret key")
  check_size(peer_public, 32, 2, "x25519.shared", "the public key")
  local shared = core.x25519(secret, peer_public)
  if not shared then
    return nil, "crypto.x25519.shared: the peer's public key is a low-order point", "invalid"
  end
  return shared
end

-- --- key objects --------------------------------------------------------------

local SIGN_HASHES = {
  sha224 = true,
  sha256 = true,
  sha384 = true,
  sha512 = true,
  sha3_224 = true,
  sha3_256 = true,
  sha3_384 = true,
  sha3_512 = true,
}

---@class std.crypto.key
---@field type "rsa"|"ecdsa"|"ed25519"
---@field curve? string `"P-256"`, `"P-384"` or `"P-521"` for ECDSA keys
---@field bits integer
---@field ["private"] boolean Whether it has the private half
---@field package _key any the core's key
local Key = {}
Key.__index = Key

---@return std.crypto.key
local function wrap(k)
  local kind, curve, bits, private = k:info()
  return setmetatable({ type = kind, curve = curve, bits = bits, private = private, _key = k }, Key)
end

-- hash, scheme and DER flag of sign/verify options for this key.
local function signing(key, opts, func)
  opts = check_opts(opts, 3, func, { hash = true, padding = true, format = true })
  local hash = opts.hash or "sha256"
  if not SIGN_HASHES[hash] then error(("crypto key:%s: unsupported hash '%s'"):format(func, tostring(hash)), 3) end
  if key.type == "rsa" then
    if opts.format ~= nil then error(("crypto key:%s: format is only for ECDSA keys"):format(func), 3) end
    local padding = opts.padding or "pss"
    if padding ~= "pss" and padding ~= "pkcs1" then
      error(("crypto key:%s: padding must be \"pss\" or \"pkcs1\""):format(func), 3)
    end
    return hash, padding, false
  end
  if opts.padding ~= nil then error(("crypto key:%s: padding is only for RSA keys"):format(func), 3) end
  local format = opts.format or "der"
  if format ~= "der" and format ~= "raw" then
    error(("crypto key:%s: format must be \"der\" or \"raw\""):format(func), 3)
  end
  return hash, "ecdsa", format == "der"
end

--- Signs `data` (private keys). `opts.hash`: `sha256` (default) or another
--- SHA-2/SHA-3; RSA: `opts.padding` `"pss"` (default) or `"pkcs1"`; ECDSA:
--- `opts.format` `"der"` (default, as OpenSSL) or `"raw"` (r‖s, as JOSE and
--- WebCrypto), signed deterministically (RFC 6979).
---
--- ```lua
--- # local crypto = require("@std.crypto")
--- # local data, secret, body, received = "some data", "k3y", "hello", ""
--- # local expected_token, given_token = "t0ken", "t0ken"
--- # local shared_secret, password, passphrase, salt = ("s"):rep(32), "hunter2", "correct horse", "saltsalt"
--- # local chunks = coroutine.wrap(function() coroutine.yield("lu") coroutine.yield("na") end)
--- # local their_public = crypto.x25519.keypair().public
--- # local key = crypto.ecdsa.keypair()
--- # local sig = key:sign(body)
--- # local function reject() end
--- local sig = key:sign(body)
--- ```
---@param data string
---@param opts? {hash?: string, padding?: "pss"|"pkcs1", format?: "der"|"raw"}
---@return string
function Key:sign(data, opts)
  check_string(data, 1, "sign")
  local hash, scheme, der = signing(self, opts, "sign")
  if not self.private then error("crypto key:sign: needs a private key", 2) end
  return self._key:sign(hash, scheme, data, der)
end

--- Whether `signature` is valid for `data` (same options as `sign`). A
--- malformed signature is `false`.
---
--- ```lua
--- # local crypto = require("@std.crypto")
--- # local data, secret, body, received = "some data", "k3y", "hello", ""
--- # local expected_token, given_token = "t0ken", "t0ken"
--- # local shared_secret, password, passphrase, salt = ("s"):rep(32), "hunter2", "correct horse", "saltsalt"
--- # local chunks = coroutine.wrap(function() coroutine.yield("lu") coroutine.yield("na") end)
--- # local their_public = crypto.x25519.keypair().public
--- # local key = crypto.ecdsa.keypair()
--- # local sig = key:sign(body)
--- # local function reject() end
--- if not key:verify(body, sig) then reject() end
--- ```
---@param data string
---@param signature string
---@param opts? {hash?: string, padding?: "pss"|"pkcs1", format?: "der"|"raw"}
---@return boolean
function Key:verify(data, signature, opts)
  check_string(data, 1, "verify")
  check_string(signature, 2, "verify")
  local hash, scheme, der = signing(self, opts, "verify")
  return self._key:verify(hash, scheme, data, signature, der)
end

--- The public half of the key (itself for a public key).
---@return std.crypto.key
function Key:public()
  return wrap(self._key:public())
end

local function export(key, opts, pem, func)
  opts = check_opts(opts, 1, func, { public = true })
  local public = opts.public
  if public == nil then public = not key.private end
  if not public and not key.private then error(("crypto key:%s: a public key has no private part"):format(func), 3) end
  return pem, public
end

--- The key as PEM text: the private key by default for private keys
--- (PKCS#1 for RSA, SEC1 for EC, PKCS#8 for Ed25519), the public one
--- (SubjectPublicKeyInfo) with `opts.public` or for public keys.
---
--- ```lua no-run
--- # local fs ---@type any
--- # local key ---@type any
--- fs.write("key.pem", key:pem(), {mode = "600"})
--- fs.write("key.pub.pem", key:pem({public = true}))
--- ```
---@param opts? {public?: boolean}
---@return string
function Key:pem(opts)
  return self._key:export(export(self, opts, true, "pem"))
end

--- The key as DER bytes, like `pem`.
---@param opts? {public?: boolean}
---@return string
function Key:der(opts)
  return self._key:export(export(self, opts, false, "der"))
end

--- RSA-OAEP (SHA-256) encryption of a short `data` with the public key.
---@param data string
---@return string
function Key:encrypt(data)
  check_string(data, 1, "encrypt")
  if self.type ~= "rsa" then error("crypto key:encrypt: only RSA keys encrypt", 2) end
  return self._key:encrypt(data)
end

--- RSA-OAEP (SHA-256) decryption with the private key; `nil, message,
--- "invalid"` for a wrong key or tampered data.
---@param data string
---@return string? plaintext
---@return string? message
---@return string? code
function Key:decrypt(data)
  check_string(data, 1, "decrypt")
  if self.type ~= "rsa" then error("crypto key:decrypt: only RSA keys decrypt", 2) end
  if not self.private then error("crypto key:decrypt: needs a private key", 2) end
  local plain = self._key:decrypt(data)
  if not plain then return nil, "crypto key:decrypt: decryption failed", "invalid" end
  return plain
end

-- Ed25519 as a key object: PKCS#8 and SubjectPublicKeyInfo are fixed DER
-- prefixes (RFC 8410) followed by the 32-byte seed or public key.
local ED25519_PKCS8 = "\48\46\2\1\0\48\5\6\3\43\101\112\4\34\4\32"
local ED25519_SPKI = "\48\42\48\5\6\3\43\101\112\3\33\0"

local Ed25519Key = {}
Ed25519Key.__index = Ed25519Key

local function ed25519_key(public, secret)
  return setmetatable({ type = "ed25519", bits = 256, private = secret ~= nil, _public = public, _secret = secret },
    Ed25519Key)
end

local function pem_armor(label, der)
  local b64, lines = core.base64_encode(der), {}
  for i = 1, #b64, 64 do lines[#lines + 1] = b64:sub(i, i + 63) end
  return ("-----BEGIN %s-----\n%s\n-----END %s-----\n"):format(label, table.concat(lines, "\n"), label)
end

function Ed25519Key:sign(data, opts)
  check_string(data, 1, "sign")
  check_opts(opts, 2, "sign", {})
  if not self.private then error("crypto key:sign: needs a private key", 2) end
  return core.ed25519_sign(self._secret, data)
end

function Ed25519Key:verify(data, signature, opts)
  check_string(data, 1, "verify")
  check_string(signature, 2, "verify")
  check_opts(opts, 3, "verify", {})
  return core.ed25519_verify(self._public, data, signature)
end

function Ed25519Key:public()
  return ed25519_key(self._public)
end

function Ed25519Key:der(opts)
  local _, public = export(self, opts, false, "der")
  return public and ED25519_SPKI .. self._public or ED25519_PKCS8 .. self._secret:sub(1, 32)
end

function Ed25519Key:pem(opts)
  local _, public = export(self, opts, true, "pem")
  return pem_armor(public and "PUBLIC KEY" or "PRIVATE KEY", self:der({ public = public }))
end

function Ed25519Key:encrypt() error("crypto key:encrypt: only RSA keys encrypt", 2) end

function Ed25519Key:decrypt() error("crypto key:decrypt: only RSA keys decrypt", 2) end

-- An Ed25519 key in `data` (PEM or DER), or nil.
local function load_ed25519(data)
  local der = data
  local body = data:match("^%s*%-%-%-%-%-BEGIN [%u ]+%-%-%-%-%-(.-)%-%-%-%-%-END")
  if body then der = core.base64_decode((body:gsub("%s", ""))) or "" end
  if #der == 48 and der:sub(1, 16) == ED25519_PKCS8 then
    local secret, public = core.ed25519_keypair(der:sub(17))
    return ed25519_key(public, secret)
  end
  if #der == 44 and der:sub(1, 12) == ED25519_SPKI then
    return ed25519_key(der:sub(13))
  end
end

--- ECDSA keys: `crypto.ecdsa.keypair(curve?)` makes a key object on
--- `"P-256"` (default), `"P-384"` or `"P-521"`.
---
--- ```lua
--- local key = crypto.ecdsa.keypair()
--- local sig = key:sign("message")
--- key:public():verify("message", sig)  --> true
--- ```
crypto.ecdsa = {}

local CURVES = { ["P-256"] = 256, ["P-384"] = 384, ["P-521"] = 521 }

---@param curve? "P-256"|"P-384"|"P-521"
---@return std.crypto.key
function crypto.ecdsa.keypair(curve)
  local bits = CURVES[curve or "P-256"]
  if not bits then error("crypto.ecdsa.keypair: curve must be \"P-256\", \"P-384\" or \"P-521\"", 2) end
  return wrap(core.key_generate("ecdsa", bits))
end

--- RSA keys: `crypto.rsa.keypair(bits?)` makes a key object of `bits`
--- (2048 by default, from 2048 to 8192).
---
--- ```lua
--- local key = crypto.rsa.keypair(3072)
--- ```
crypto.rsa = {}

---@param bits? integer
---@return std.crypto.key
function crypto.rsa.keypair(bits)
  bits = bits or 2048
  if type(bits) ~= "number" or bits < 2048 or bits > 8192 or bits % 8 ~= 0 then
    error("crypto.rsa.keypair: bits must be a multiple of 8 from 2048 to 8192", 2)
  end
  return wrap(core.key_generate("rsa", bits))
end

--- A key object from PEM or DER: RSA (PKCS#1, PKCS#8), EC P-256, P-384 and
--- P-521 (SEC1, PKCS#8), Ed25519 (PKCS#8), their public keys
--- (SubjectPublicKeyInfo), and encrypted PKCS#8 with `password`. Anything
--- else, or a wrong or missing password, returns `nil, message, "invalid"`.
---
--- ```lua no-run
--- # local fs ---@type any
--- # local password ---@type any
--- local key = assert(crypto.load_key(assert(fs.read("key.pem")), password))
--- ```
---@param data string
---@param password? string
---@return std.crypto.key? key
---@return string? message
---@return string? code
function crypto.load_key(data, password)
  check_string(data, 1, "load_key")
  if password ~= nil then check_string(password, 2, "load_key") end
  local ed = load_ed25519(data)
  if ed then return ed end
  local k, message = core.key_load(data, password)
  if not k then return nil, "crypto.load_key: " .. message, "invalid" end
  return (wrap(k))
end

--- `n` bytes from the system's CSPRNG (the same as `random.bytes`).
---
--- ```lua
--- local key = crypto.random(32)
--- ```
---@param n integer
---@return string
function crypto.random(n) return core.random(n) end

return crypto
