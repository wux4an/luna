-- @std.crypto: modern cryptography that is hard to misuse
-- (docs/specs/std-crypto.md). A mixed module: the primitives are in the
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

local HASH_OPTIONS = {raw = true, size = true}

--- The digest of `data`: lowercase hex, or raw bytes with `opts.raw`.
--- `alg` is `md5`, `sha1` (legacy checksums only), `sha224`, `sha256`,
--- `sha384`, `sha512`, `sha3_224`, `sha3_256`, `sha3_384`, `sha3_512` or
--- `blake2b` (`opts.size`: 1–64 bytes, default 64).
---
--- ```lua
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

for _, alg in ipairs({"md5", "sha1", "sha224", "sha256", "sha384", "sha512", "sha3_224", "sha3_256", "sha3_384",
    "sha3_512", "blake2b"}) do
    crypto[alg] = function(data, opts) return crypto.hash(alg, data, opts) end
end

--- Shortcuts: `crypto.md5(data, opts?)` … `crypto.blake2b(data, opts?)`,
--- the same as `crypto.hash(alg, data, opts?)`.
---
--- ```lua
--- crypto.sha256("luna")  --> "a7…" (64 hex digits)
--- ```
---@type fun(data: string, opts?: {raw?: boolean}): string
crypto.sha256 = crypto.sha256

---@class std.crypto.hasher
---@field update fun(self: std.crypto.hasher, data: string): std.crypto.hasher
---@field digest fun(self: std.crypto.hasher, opts?: {raw?: boolean}): string

--- A streaming hash: `update(data)` (chainable) and `digest(opts?)`, which
--- can be called again after more updates.
---
--- ```lua
--- local h = crypto.hasher("sha256")
--- for chunk in chunks do h:update(chunk) end
--- print(h:digest())
--- ```
---@param alg std.crypto.hash
---@param opts? {size?: integer}
---@return std.crypto.hasher
function crypto.hasher(alg, opts)
    opts = check_opts(opts, 2, "hasher", {size = true})
    local h = core.hasher(alg, digest_size(alg, opts, "hasher"))
    return setmetatable({}, {__index = {
        update = function(self, data)
            check_string(data, 1, "update")
            h:update(data)
            return self
        end,
        digest = function(_, digest_opts)
            digest_opts = check_opts(digest_opts, 1, "digest", {raw = true})
            local d = h:digest()
            return digest_opts.raw and d or tohex(d)
        end,
    }})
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
--- local key = crypto.hkdf("sha256", shared_secret, {info = "luna v1 encryption", length = 32})
--- ```
---@param alg std.crypto.hash
---@param ikm string
---@param opts? {salt?: string, info?: string, length?: integer}
---@return string
function crypto.hkdf(alg, ikm, opts)
    opts = check_opts(opts, 3, "hkdf", {salt = true, info = true, length = true})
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
        opts = check_opts(opts, 3, kind .. ".seal", {nonce = true, aad = true})
        check_key(key, "seal")
        check_string(plaintext, 2, "seal")
        local nonce = opts.nonce
        if nonce == nil then nonce = core.random(nonce_size) end
        check_nonce(nonce, "seal")
        return nonce .. core.aead_encrypt(kind, key, nonce, plaintext, check_aad(opts.aad, 3, "seal"))
    end

    function scheme.open(key, sealed, opts)
        opts = check_opts(opts, 3, kind .. ".open", {aad = true})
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
crypto.xchacha20_poly1305 = aead("xchacha20_poly1305", {[32] = true, text = "32"}, 24)

--- ChaCha20-Poly1305 (RFC 8439): 32-byte keys, 12-byte nonces (never reuse
--- one with the same key; `seal` picks random ones). Same functions as
--- `crypto.xchacha20_poly1305`.
---@type std.crypto.aead
crypto.chacha20_poly1305 = aead("chacha20_poly1305", {[32] = true, text = "32"}, 12)

--- AES-GCM: 16, 24 or 32-byte keys, 12-byte nonces (never reuse one with
--- the same key). Same functions as `crypto.xchacha20_poly1305`.
---@type std.crypto.aead
crypto.aes_gcm = aead("aes_gcm", {[16] = true, [24] = true, [32] = true, text = "16, 24 or 32"}, 12)

--- `n` bytes from the system's CSPRNG (the same as `random.bytes`).
---
--- ```lua
--- local key = crypto.random(32)
--- ```
---@param n integer
---@return string
function crypto.random(n) return core.random(n) end

return crypto
