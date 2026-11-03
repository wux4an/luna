-- Hashes, message codes, key derivation, encryption, signatures and key exchange.
-- The defaults are safe. Weak choices are not offered: MD5 and SHA-1 are for legacy
-- checksums only.
--
-- Failures that come from data, such as a failed authentication or a bad key file,
-- return `nil, message, code`. Wrong arguments, unknown algorithms and unknown
-- options raise. Secrets are Lua strings, so they cannot be wiped from memory.
--
-- # Examples
--
-- ```lua
-- local crypto = require("@std.crypto")
-- crypto.sha256("luna") --> "970ec274ca867815174ebe4eff19282000f9495a6c7254e94991d1fb4dc3df30"
-- local key = crypto.random(32)
-- local sealed = crypto.xchacha20_poly1305.seal(key, "secret")
-- crypto.xchacha20_poly1305.open(key, sealed) --> "secret"
-- ```
--
-- # Topics
--
-- ## Hashes and MACs
-- - [`hash`]
-- - [`sha256`]
-- - [`hasher`]
-- - [`hmac`]
-- - [`equal`]
--
-- ## Key derivation
-- - [`hkdf`]
-- - [`pbkdf2`]
-- - [`argon2id`]
--
-- ## Authenticated encryption
-- - [`xchacha20_poly1305`]
-- - [`chacha20_poly1305`]
-- - [`aes_gcm`]
--
-- ## Signatures and key exchange
-- - [`ed25519`]
-- - [`x25519`]
-- - [`ecdsa`]
-- - [`rsa`]
-- - [`load_key`]
--
-- ## Randomness
-- - [`random`]
--
-- ## Types
-- - [`std.crypto.hash`]
-- - [`std.crypto.hasher`]
-- - [`std.crypto.aead`]
-- - [`std.crypto.key`]

-- (Developer note: the primitives are in the native core (src/std/crypto/native.c,
-- @std.crypto.native), on TF-PSA-Crypto and Monocypher. The spec is
-- internals/specs/std-crypto.md.)
local core = require("@std.crypto.native")

---@class std.crypto
local crypto = {}

--- The algorithms that the hash and key functions accept.
---
--- `md5` and `sha1` are for legacy checksums only: `hmac` refuses `md5`, and no key
--- derivation takes either of them.
---
--- # Examples
---
--- ```lua
--- #crypto.hash("sha3_256", "luna") --> 64
--- ```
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

---The options of [`hash`] and [`hmac`].
---@class std.crypto.hash_options
---@field raw? boolean returns bytes instead of hex; default false
---@field size? integer the digest size of `blake2b`, from 1 to 64; default 64

--- Returns the digest of `data`, as lowercase hex or as raw bytes.
---
--- `blake2b` takes the `size` option: a digest of 1 to 64 bytes, 64 by default.
---
--- # Examples
---
--- ```lua
--- crypto.hash("sha256", "") --> "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
--- ```
---
--- With `raw`, the digest is bytes:
---
--- ```lua
--- #crypto.hash("blake2b", "data", {size = 32, raw = true}) --> 32
--- ```
---
--- # Raises
---
--- Raises if `size` is given for an algorithm other than `blake2b`, or is not from 1 to 64.
---
--- ```lua should-raise
--- crypto.hash("sha256", "data", {size = 32})
--- ```
---@param alg std.crypto.hash the algorithm
---@param data string the data to hash
---@param opts? std.crypto.hash_options `raw` (default `false`) returns bytes instead of hex; `size` sets the digest size of `blake2b`
---@return string digest the digest, as hex or bytes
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

--- Returns the SHA-256 digest of `data`, as [`hash`] computes it.
---
--- The shortcuts `md5`, `sha1`, `sha224`, `sha384`, `sha512`, `sha3_224`,
--- `sha3_256`, `sha3_384`, `sha3_512` and `blake2b` take the same arguments, each
--- for its own algorithm.
---
--- # Examples
---
--- ```lua
--- crypto.sha256("luna") --> "970ec274ca867815174ebe4eff19282000f9495a6c7254e94991d1fb4dc3df30"
--- ```
---@type fun(data: string, opts?: {raw?: boolean}): string
---@diagnostic disable-next-line: self-assignment
crypto.sha256 = crypto.sha256 -- made with the others above; written again for its annotation

--- A hash that takes its data in pieces: from [`hasher`].
---
--- # Examples
---
--- ```lua
--- local h = crypto.hasher("sha256")
--- h:update("luna"):digest() --> "970ec274ca867815174ebe4eff19282000f9495a6c7254e94991d1fb4dc3df30"
--- ```
---@class std.crypto.hasher
--- Adds `data` to the hash, and returns the hash, so calls can be chained.
---
--- # Examples
---
--- ```lua
--- local h = crypto.hasher("sha256")
--- h:update("lu"):update("na")
--- h:digest() --> "970ec274ca867815174ebe4eff19282000f9495a6c7254e94991d1fb4dc3df30"
--- ```
---@field update fun(self: std.crypto.hasher, data: string): std.crypto.hasher adds `data`, and returns the hash
--- Returns the digest of all the data added so far, as hex, or as bytes with `raw`.
---
--- The hash stays open: more data can be added after a digest.
---
--- # Examples
---
--- ```lua
--- local h = crypto.hasher("sha256")
--- h:update("luna")
--- h:digest() --> "970ec274ca867815174ebe4eff19282000f9495a6c7254e94991d1fb4dc3df30"
--- h:update("!")
--- #h:digest({raw = true}) --> 32
--- ```
---@field digest fun(self: std.crypto.hasher, opts?: {raw?: boolean}): string the digest of the data so far

---The options of [`hasher`].
---@class std.crypto.hasher_options
---@field size? integer the digest size of `blake2b`, from 1 to 64; default 64

--- Returns a streaming hash, which takes its data in pieces. `update(data)` adds data, and
--- `digest(opts?)` returns the digest of all the data added so far.
---
--- `digest` may be called again after more `update` calls. Its `raw` option works as in [`hash`].
---
--- # Examples
---
--- ```lua
--- local h = crypto.hasher("sha256")
--- h:update("lu"):update("na")
--- h:digest() --> "970ec274ca867815174ebe4eff19282000f9495a6c7254e94991d1fb4dc3df30"
--- ```
---@param alg std.crypto.hash the algorithm
---@param opts? std.crypto.hasher_options `size` sets the digest size of `blake2b`, as in [`hash`]
---@return std.crypto.hasher hasher the streaming hash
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

--- Returns the message authentication code of `data` under `key`.
---
--- `alg` is SHA-1, SHA-2 or SHA-3. `blake2b` uses its keyed mode, with a key of at
--- most 64 bytes. Compare a received code with [`equal`], never with `==`.
---
--- # Examples
---
--- ```lua
--- crypto.hmac("sha256", "k3y", "hello") --> "876e76604d6817debfcac7bda97f616a5641178941207e9d557beac9e44bc25a"
--- ```
---
--- With `raw`, the code is bytes:
---
--- ```lua
--- #crypto.hmac("sha256", "k3y", "hello", {raw = true}) --> 32
--- ```
---
--- # Raises
---
--- Raises if `alg` is `md5`, which is a legacy checksum only.
---
--- ```lua should-raise
--- crypto.hmac("md5", "k3y", "hello")
--- ```
---@param alg std.crypto.hash the algorithm
---@param key string the secret key
---@param data string the data to authenticate
---@param opts? std.crypto.hash_options `raw` (default `false`) returns bytes; `size` sets the size of a `blake2b` code
---@return string mac the code, as hex or bytes
function crypto.hmac(alg, key, data, opts)
  opts = check_opts(opts, 4, "hmac", HASH_OPTIONS)
  check_string(key, 2, "hmac")
  check_string(data, 3, "hmac")
  check_keyed(alg, "hmac")
  local mac = core.hmac(alg, key, data, digest_size(alg, opts, "hmac"))
  return opts.raw and mac or tohex(mac)
end

--- Returns `true` if two strings are equal, in constant time.
---
--- Use it to compare MACs, tokens and digests. A plain `==` stops at the first
--- difference, which can leak where it is.
---
--- # Examples
---
--- ```lua
--- crypto.equal("t0ken", "t0ken") --> true
--- crypto.equal("t0ken", "t0kon") --> false
--- ```
---@param a string the first string
---@param b string the second string
---@return boolean equal whether the strings are equal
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

---The options of [`hkdf`].
---@class std.crypto.hkdf_options
---@field salt? string a public salt; default `""`
---@field info? string the context that names what the key is for; default `""`
---@field length? integer the bytes of key material, from 1 to 255 times the hash size; default the hash size

--- Derives key material from `ikm` with HKDF (RFC 5869). The result is raw bytes.
---
--- `length` is the number of bytes, 255 times the hash size at most, and defaults
--- to the hash size. `info` names what the key is for. `blake2b` and `md5` are not
--- accepted.
---
--- # Examples
---
--- ```lua
--- #crypto.hkdf("sha256", ("s"):rep(32), {info = "luna v1", length = 32}) --> 32
--- ```
---@param alg std.crypto.hash the hash, which HMAC is built on
---@param ikm string the input key material, such as a shared secret
---@param opts? std.crypto.hkdf_options `salt` and `info` (both empty by default); `length` (default: the hash size) is the number of bytes
---@return string key the key material, as bytes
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

--- Derives `length` bytes from a password with PBKDF2-HMAC. The result is raw bytes.
---
--- Use it for interoperability with existing formats. To store passwords, use
--- [`@std.password`], which picks the cost and the format.
---
--- # Examples
---
--- ```lua
--- #crypto.pbkdf2("sha256", "password", "salt", 600000, 32) --> 32
--- ```
---
--- # Raises
---
--- Raises if `iterations` or `length` is not a positive whole number.
---
--- ```lua should-raise
--- crypto.pbkdf2("sha256", "password", "salt", 0, 32)
--- ```
---@param alg std.crypto.hash the hash, which HMAC is built on
---@param password string the password
---@param salt string a random salt, stored with the key
---@param iterations integer the number of iterations; more is slower, and harder to attack
---@param length integer the number of bytes to derive
---@return string key the key material, as bytes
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

--- A scheme of authenticated encryption, such as [`xchacha20_poly1305`].
---
--- `seal` returns `nonce .. ciphertext .. tag`, with a random nonce unless `opts.nonce`
--- gives one. `open` returns the plaintext, or `nil, message, "invalid"` when anything
--- was changed. `encrypt` and `decrypt` take the nonce from the caller.
---
--- # Examples
---
--- ```lua
--- local key = crypto.random(32)
--- local sealed = crypto.xchacha20_poly1305.seal(key, "secret", {aad = "v1"})
--- crypto.xchacha20_poly1305.open(key, sealed, {aad = "v1"}) --> "secret"
--- ```
---@class std.crypto.aead
--- Seals `plaintext`, and returns `nonce .. ciphertext .. tag`.
---
--- The nonce is random, unless `opts.nonce` gives one. `opts.aad` is data that is authenticated but not
--- encrypted: `open` needs the same `aad`.
---
--- # Examples
---
--- ```lua
--- local key = crypto.random(32)
--- local sealed = crypto.xchacha20_poly1305.seal(key, "secret", {aad = "v1"})
--- #sealed --> 46
--- crypto.xchacha20_poly1305.open(key, sealed, {aad = "v1"}) --> "secret"
--- ```
---@field seal fun(key: string, plaintext: string, opts?: {nonce?: string, aad?: string}): string seals `plaintext`
--- Opens `sealed`, and returns the plaintext.
---
--- The result is `nil`, a message and `"invalid"` when anything was changed: the key, the data, the nonce
--- or `aad`.
---
--- # Examples
---
--- ```lua
--- local key = crypto.random(32)
--- local sealed = crypto.xchacha20_poly1305.seal(key, "secret")
--- local tampered = sealed:sub(1, -2) .. (sealed:sub(-1) == "a" and "b" or "a")
--- local plain, message, code = crypto.xchacha20_poly1305.open(key, tampered)
--- code --> "invalid"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: the data was changed, or the key, nonce or `aad` is not the one that sealed it.
---@field open fun(key: string, sealed: string, opts?: {aad?: string}): string?, string?, string? the plaintext, or `nil` when changed
--- Encrypts `plaintext` with a nonce that the caller chooses, and returns the ciphertext and tag.
---
--- The nonce must have the size of the scheme: 24 bytes for XChaCha20-Poly1305. Never use the same nonce
--- twice with the same key. `aad` is authenticated but not encrypted.
---
--- # Examples
---
--- ```lua
--- local key = crypto.random(32)
--- local nonce = crypto.random(24)
--- local ciphertext = crypto.xchacha20_poly1305.encrypt(key, nonce, "secret")
--- #ciphertext --> 22
--- crypto.xchacha20_poly1305.decrypt(key, nonce, ciphertext) --> "secret"
--- ```
---@field encrypt fun(key: string, nonce: string, plaintext: string, aad?: string): string the ciphertext and tag
--- Decrypts `ciphertext_and_tag` made by `encrypt` with the same nonce, and returns the plaintext.
---
--- The result is `nil`, a message and `"invalid"` when authentication fails.
---
--- # Examples
---
--- ```lua
--- local key = crypto.random(32)
--- local nonce = crypto.random(24)
--- local ciphertext = crypto.xchacha20_poly1305.encrypt(key, nonce, "secret")
--- local plain, message, code = crypto.xchacha20_poly1305.decrypt(key, crypto.random(24), ciphertext)
--- code --> "invalid"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: authentication failed: the key, the nonce, the data or `aad` is wrong.
---@field decrypt fun(key: string, nonce: string, ciphertext_and_tag: string, aad?: string): string?, string?, string? the plaintext, or `nil` when authentication fails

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

--- XChaCha20-Poly1305: authenticated encryption with 32-byte keys and 24-byte nonces.
---
--- Its nonces are long enough to pick at random, so it is the recommended default.
--- Every scheme of this kind has the methods of [`std.crypto.aead`].
---
--- # Examples
---
--- ```lua
--- local key = crypto.random(32)
--- local sealed = crypto.xchacha20_poly1305.seal(key, "secret")
--- crypto.xchacha20_poly1305.open(key, sealed) --> "secret"
--- ```
---
--- Changed data does not open:
---
--- ```lua
--- # local key = crypto.random(32)
--- # local sealed = crypto.xchacha20_poly1305.seal(key, "secret")
--- local tampered = sealed:sub(1, -2) .. (sealed:sub(-1) == "a" and "b" or "a")
--- local plain, message, code = crypto.xchacha20_poly1305.open(key, tampered)
--- code --> "invalid"
--- ```
---@type std.crypto.aead
crypto.xchacha20_poly1305 = aead("xchacha20_poly1305", { [32] = true, text = "32" }, 24)

--- ChaCha20-Poly1305 (RFC 8439), an authenticated cipher: 32-byte keys, 12-byte nonces.
--- Never use one nonce twice with the same key: `seal` picks random nonces, and
--- [`xchacha20_poly1305`] is the choice when there are many messages.
---@type std.crypto.aead
crypto.chacha20_poly1305 = aead("chacha20_poly1305", { [32] = true, text = "32" }, 12)

--- AES-GCM: authenticated encryption with 16-, 24- or 32-byte keys and 12-byte nonces.
--- Never use one nonce twice with the same key.
---@type std.crypto.aead
crypto.aes_gcm = aead("aes_gcm", { [16] = true, [24] = true, [32] = true, text = "16, 24 or 32" }, 12)

local function check_integer(value, low, high, func, what)
  if type(value) ~= "number" or value < low or value > high or value ~= math.floor(value) then
    error(("crypto.%s: %s must be an integer in %d..%d"):format(func, what, low, high), 3)
  end
  return value
end

---The options of [`argon2id`].
---@class std.crypto.argon2id_options
---@field memory integer the memory cost in KiB, at least 8 per lane, at most 4194304
---@field iterations integer the passes over the memory, from 1 to 1000
---@field parallelism? integer the lanes of work, from 1 to 255; default 1
---@field length? integer the bytes to return, from 4 to 1024; default 32
---@field key? string a secret mixed into the hash, such as a pepper; default `""`
---@field ad? string associated data that binds the result to a context; default `""`

--- Derives `length` bytes from a password with Argon2id (RFC 9106). The result is raw bytes.
---
--- The cost is explicit: `memory` (in KiB, at least 8 per lane) and `iterations` are
--- required, and `parallelism` (default 1) is the number of lanes. `salt` has at least
--- 8 bytes. `key` and `ad` are optional secrets and associated data. To store
--- passwords, use [`@std.password`], which picks the parameters and the format.
---
--- # Examples
---
--- ```lua
--- #crypto.argon2id("correct horse", "saltsalt", {memory = 65536, iterations = 3}) --> 32
--- ```
---@param password string the password
---@param salt string the salt, at least 8 bytes
---@param opts std.crypto.argon2id_options the memory, iterations and lanes of the cost, and the options
---@return string key the key material, as bytes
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

--- Ed25519 signatures (RFC 8032) on raw keys.
---
--- A key pair is a table with `public` (32 bytes) and `secret` (64 bytes). A signature is
--- 64 bytes.
---
--- # Examples
---
--- ```lua
--- local pair = crypto.ed25519.keypair()
--- local sig = crypto.ed25519.sign(pair.secret, "message")
--- crypto.ed25519.verify(pair.public, "message", sig) --> true
--- ```
crypto.ed25519 = {}

--- Returns a key pair, `{public = ..., secret = ...}`, of 32 and 64 raw bytes.
---
--- With `seed` (32 bytes), the pair is the same every time. Without it, the pair is random.
---
--- # Examples
---
--- ```lua
--- local pair = crypto.ed25519.keypair(("s"):rep(32))
--- #pair.public --> 32
--- #pair.secret --> 64
--- ```
---@param seed? string 32 bytes that make the pair the same every time
---@return {public: string, secret: string} pair the public key, 32 bytes, and the secret key, 64 bytes
function crypto.ed25519.keypair(seed)
  if seed == nil then seed = core.random(32) end
  check_size(seed, 32, 1, "ed25519.keypair", "the seed")
  local secret, public = core.ed25519_keypair(seed)
  return { public = public, secret = secret }
end

--- Returns the 64-byte signature of `message` by a secret key.
---
--- The signature is the same for the same key and message.
---
--- # Examples
---
--- ```lua
--- local pair = crypto.ed25519.keypair()
--- #crypto.ed25519.sign(pair.secret, "message") --> 64
--- ```
---@param secret string the secret key, 64 bytes
---@param message string the message to sign
---@return string signature the signature, 64 bytes
function crypto.ed25519.sign(secret, message)
  check_size(secret, 64, 1, "ed25519.sign", "the secret key")
  check_string(message, 2, "sign")
  return core.ed25519_sign(secret, message)
end

--- Returns `true` if `signature` is the signature of `message` by the public key.
---
--- # Examples
---
--- ```lua
--- local pair = crypto.ed25519.keypair()
--- local sig = crypto.ed25519.sign(pair.secret, "message")
--- crypto.ed25519.verify(pair.public, "message", sig) --> true
--- crypto.ed25519.verify(pair.public, "other", sig) --> false
--- ```
---@param public string the public key, 32 bytes
---@param message string the message
---@param signature string the signature to check
---@return boolean valid whether the signature is valid
function crypto.ed25519.verify(public, message, signature)
  check_size(public, 32, 1, "ed25519.verify", "the public key")
  check_string(message, 2, "verify")
  check_string(signature, 3, "verify")
  return core.ed25519_verify(public, message, signature)
end

--- X25519 key exchange (RFC 7748).
---
--- Each party makes a key pair, and computes the same shared secret from its own secret
--- key and the other party's public key. Feed the shared secret to [`hkdf`]; never use
--- it as a key directly.
---
--- # Examples
---
--- ```lua
--- local alice, bob = crypto.x25519.keypair(), crypto.x25519.keypair()
--- crypto.x25519.shared(alice.secret, bob.public) == crypto.x25519.shared(bob.secret, alice.public) --> true
--- ```
crypto.x25519 = {}

--- Returns a key pair, `{public = ..., secret = ...}`, of 32 raw bytes each.
---
--- With `secret`, the pair is the one for that secret key. Without it, the secret key is random.
---
--- # Examples
---
--- ```lua
--- local pair = crypto.x25519.keypair()
--- #pair.public --> 32
--- ```
---@param secret? string the secret key, 32 bytes; random by default
---@return {public: string, secret: string} pair the public key and the secret key, 32 bytes each
function crypto.x25519.keypair(secret)
  if secret == nil then secret = core.random(32) end
  check_size(secret, 32, 1, "x25519.keypair", "the secret key")
  return { public = core.x25519_public(secret), secret = secret }
end

--- Returns the 32-byte shared secret of our secret key and the other party's public key.
---
--- A public key of low order gives an all-zero secret, so it fails.
---
--- # Examples
---
--- ```lua
--- local alice, bob = crypto.x25519.keypair(), crypto.x25519.keypair()
--- local secret = assert(crypto.x25519.shared(alice.secret, bob.public))
--- #secret --> 32
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: `peer_public` is a point of low order.
---@param secret string our secret key, 32 bytes
---@param peer_public string the other party's public key, 32 bytes
---@return string? shared the shared secret, 32 bytes
---@return string? message why it failed
---@return string? code a stable code (see Errors)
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

--- A key: a private or a public key of RSA, ECDSA or Ed25519.
---
--- Keys come from [`load_key`], and from the key makers [`ecdsa`] and [`rsa`].
---
--- # Examples
---
--- ```lua
--- local key = crypto.ecdsa.keypair()
--- key.type --> "ecdsa"
--- key.private --> true
--- key:public().private --> false
--- ```
---@class std.crypto.key
---@field type "rsa"|"ecdsa"|"ed25519" the kind of key
---@field curve? string `"P-256"`, `"P-384"` or `"P-521"` for ECDSA keys; absent for the other kinds
---@field bits integer the size of the key in bits; 256 for Ed25519
---@field ["private"] boolean whether the key has its private half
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

---The options of [`sign`] and [`verify`].
---@class std.crypto.sign_options
---@field hash? string the hash: `sha224`, `sha256`, `sha384`, `sha512`, `sha3_224`, `sha3_256`, `sha3_384` or `sha3_512`; default `"sha256"`
---@field padding? "pss"|"pkcs1" the padding of an RSA signature, for RSA keys only; default `"pss"`
---@field format? "der"|"raw" the format of an ECDSA signature, for ECDSA keys only; default `"der"`

--- Returns the signature of `data` by the private key.
---
--- The hash is SHA-256 unless `hash` says otherwise. RSA uses PSS padding unless
--- `padding` is `"pkcs1"`. ECDSA returns a DER signature unless `format` is `"raw"`, which
--- gives `r` and `s` joined; ECDSA signatures are deterministic (RFC 6979).
---
--- # Examples
---
--- ```lua
--- local key = crypto.ecdsa.keypair()
--- local sig = key:sign("hello")
--- key:verify("hello", sig) --> true
--- ```
---
--- # Raises
---
--- Raises for a public key, which has no private half to sign with.
---
--- ```lua should-raise
--- crypto.ecdsa.keypair():public():sign("hello")
--- ```
---@param data string the data to sign
---@param opts? std.crypto.sign_options the hash, and the padding or format of the signature
---@return string signature the signature
function Key:sign(data, opts)
  check_string(data, 1, "sign")
  local hash, scheme, der = signing(self, opts, "sign")
  if not self.private then error("crypto key:sign: needs a private key", 2) end
  return self._key:sign(hash, scheme, data, der)
end

--- Returns `true` if `signature` is valid for `data` under the public half of the key.
---
--- A malformed signature gives `false`, not an error. The options are those of [`sign`].
---
--- # Examples
---
--- ```lua
--- local key = crypto.ecdsa.keypair()
--- local sig = key:sign("hello")
--- key:verify("hello", sig) --> true
--- key:verify("hello!", sig) --> false
--- ```
---@param data string the data that was signed
---@param signature string the signature to check
---@param opts? std.crypto.sign_options the options of [`sign`]
---@return boolean valid whether the signature is valid
function Key:verify(data, signature, opts)
  check_string(data, 1, "verify")
  check_string(signature, 2, "verify")
  local hash, scheme, der = signing(self, opts, "verify")
  return self._key:verify(hash, scheme, data, signature, der)
end

--- Returns the public half of the key: the key itself, for a public key.
---
--- # Examples
---
--- ```lua
--- crypto.ecdsa.keypair():public().private --> false
--- ```
---@return std.crypto.key public the public key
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

---The options of [`pem`] and [`der`].
---@class std.crypto.pem_options
---@field ["public"]? boolean gives the public half of a private key; default `false` for a private key

--- Returns the key as PEM text.
---
--- A private key gives its private half by default, and a public key gives its public
--- half. `public = true` gives the public half of a private key. The formats are PKCS#1
--- for RSA, SEC1 for ECDSA and PKCS#8 for Ed25519; a public key is SubjectPublicKeyInfo.
---
--- # Examples
---
--- ```lua
--- local key = crypto.ecdsa.keypair()
--- key:pem():match("^%-+BEGIN ([%u ]+)%-+") --> "EC PRIVATE KEY"
--- key:pem({public = true}):match("^%-+BEGIN ([%u ]+)%-+") --> "PUBLIC KEY"
--- ```
---
--- To write a key file, with permissions only its owner can read:
---
--- ```lua no-run
--- # local fs = require("@std.fs")
--- # local key ---@type std.crypto.key
--- assert(fs.write("key.pem", key:pem(), {mode = "600"}))
--- assert(fs.write("key.pub.pem", key:pem({public = true})))
--- ```
---@param opts? std.crypto.pem_options `public` (default: `false` for a private key) gives the public half
---@return string pem the key as PEM text
function Key:pem(opts)
  return self._key:export(export(self, opts, true, "pem"))
end

--- Returns the key as DER bytes, in the same formats as [`pem`].
---
--- # Examples
---
--- ```lua
--- local key = crypto.ecdsa.keypair()
--- #key:der() > 0 --> true
--- ```
---@param opts? std.crypto.pem_options `public` (default: `false` for a private key) gives the public half
---@return string der the key as DER bytes
function Key:der(opts)
  return self._key:export(export(self, opts, false, "der"))
end

--- Returns `data` encrypted with the public half of an RSA key (RSA-OAEP with SHA-256).
---
--- Only RSA keys encrypt, and `data` must be short: about 190 bytes for a 2048-bit key.
---
--- # Examples
---
--- ```lua
--- local key = crypto.rsa.keypair()
--- local secret = key:encrypt("short secret")
--- key:decrypt(secret) --> "short secret"
--- ```
---@param data string the data to encrypt, short
---@return string ciphertext the encrypted data
function Key:encrypt(data)
  check_string(data, 1, "encrypt")
  if self.type ~= "rsa" then error("crypto key:encrypt: only RSA keys encrypt", 2) end
  return self._key:encrypt(data)
end

--- Returns the plaintext of RSA-OAEP (SHA-256) data, decrypted with the private key.
---
--- Only RSA keys decrypt. A wrong key or tampered data fails with `invalid`.
---
--- # Examples
---
--- ```lua
--- local key = crypto.rsa.keypair()
--- local secret = key:encrypt("short secret")
--- local plain, message, code = key:decrypt((secret:sub(1, 1) == "x" and "y" or "x") .. secret:sub(2))
--- code --> "invalid"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: the data is not what the key encrypted.
---@param data string the encrypted data
---@return string? plaintext the decrypted data
---@return string? message why it failed
---@return string? code a stable code (see Errors)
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

--- ECDSA keys, as [`std.crypto.key`] objects.
---
--- `keypair` makes a random key on a NIST curve, and [`load_key`] reads one from PEM or
--- DER. Signatures use SHA-256 by default.
---
--- # Examples
---
--- ```lua
--- local key = crypto.ecdsa.keypair()
--- local sig = key:sign("message")
--- key:public():verify("message", sig) --> true
--- ```
crypto.ecdsa = {}

local CURVES = { ["P-256"] = 256, ["P-384"] = 384, ["P-521"] = 521 }

--- Returns a random ECDSA key on a curve: `"P-256"` (the default), `"P-384"` or `"P-521"`.
---
--- # Examples
---
--- ```lua
--- local key = crypto.ecdsa.keypair("P-384")
--- key.curve --> "P-384"
--- key.bits --> 384
--- ```
---
--- # Raises
---
--- Raises for any other curve name.
---
--- ```lua should-raise
--- crypto.ecdsa.keypair("P-192")
--- ```
---@param curve? "P-256"|"P-384"|"P-521" the curve; `"P-256"` by default
---@return std.crypto.key key the private key
function crypto.ecdsa.keypair(curve)
  local bits = CURVES[curve or "P-256"]
  if not bits then error("crypto.ecdsa.keypair: curve must be \"P-256\", \"P-384\" or \"P-521\"", 2) end
  return wrap(core.key_generate("ecdsa", bits))
end

--- RSA keys, as [`std.crypto.key`] objects.
---
--- RSA signs with PSS padding by default, and encrypts with OAEP (SHA-256). `keypair`
--- makes a random key, and [`load_key`] reads one from PEM or DER.
---
--- # Examples
---
--- ```lua
--- local key = crypto.rsa.keypair()
--- key.bits --> 2048
--- ```
crypto.rsa = {}

--- Returns a random RSA key of `bits` bits: 2048 by default, from 2048 to 8192 in steps of 8.
---
--- Making a key takes time, and larger keys take longer.
---
--- # Examples
---
--- ```lua
--- crypto.rsa.keypair().bits --> 2048
--- ```
---
--- # Raises
---
--- Raises if `bits` is not a multiple of 8 from 2048 to 8192.
---
--- ```lua should-raise
--- crypto.rsa.keypair(1024)
--- ```
---@param bits? integer the size of the modulus in bits; 2048 by default
---@return std.crypto.key key the private key
function crypto.rsa.keypair(bits)
  bits = bits or 2048
  if type(bits) ~= "number" or bits < 2048 or bits > 8192 or bits % 8 ~= 0 then
    error("crypto.rsa.keypair: bits must be a multiple of 8 from 2048 to 8192", 2)
  end
  return wrap(core.key_generate("rsa", bits))
end

--- Returns the key that PEM or DER data holds.
---
--- It is RSA, ECDSA (P-256, P-384 or P-521) or Ed25519, private or public.
---
--- An encrypted PKCS#8 key needs its `password`. Data that is no key fails, and so does
--- a wrong or missing password.
---
--- # Examples
---
--- ```lua
--- local key = crypto.ecdsa.keypair()
--- local copy = assert(crypto.load_key(key:pem()))
--- copy:verify("message", key:sign("message")) --> true
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: the data is not a key, or the password is wrong or missing.
---
--- ```lua
--- local key, message, code = crypto.load_key("not a key")
--- code --> "invalid"
--- ```
---@param data string the key, as PEM or DER
---@param password? string the password of an encrypted key
---@return std.crypto.key? key the key
---@return string? message why it failed
---@return string? code a stable code (see Errors)
function crypto.load_key(data, password)
  check_string(data, 1, "load_key")
  if password ~= nil then check_string(password, 2, "load_key") end
  local ed = load_ed25519(data)
  if ed then return ed end
  local k, message = core.key_load(data, password)
  if not k then return nil, "crypto.load_key: " .. message, "invalid" end
  return (wrap(k))
end

--- Returns `n` random bytes from the system's CSPRNG.
---
--- It is the source of [`@std.random`]'s `bytes`.
---
--- # Examples
---
--- ```lua
--- #crypto.random(16) --> 16
--- ```
---@param n integer the number of bytes
---@return string bytes the random bytes
function crypto.random(n) return core.random(n) end

return crypto
