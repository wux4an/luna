-- @std.http's authentication middlewares (docs/specs/std-http.md,
-- "Middleware"): basic_auth, key_auth, jwt (and jwt_sign), session and its
-- stores, flash. Secrets are compared in constant time. Internal: the API
-- is @std.http.middleware.

local crypto = require("@std.crypto")
local encoding = require("@std.encoding")
local fs = require("@std.fs")
local http = require("@std.http")
local json = require("@std.json")
local options = require("@std.http.internal.options")

local M = {}

local bad = options.bad
local next_key = next   -- (middlewares name their argument `next`)

local function b64(s) return (encoding.base64.encode(s, {url = true, padding = false})) end
local function unb64(s)
    if type(s) ~= "string" or s:find("[^%w%-_]") then return nil end
    return (encoding.base64.decode(s, {url = true}))
end

-- Compares a secret with every candidate, always all of them.
local function any_equal(given, candidates)
    local found = false
    for _, candidate in ipairs(candidates) do
        if crypto.equal(given, candidate) then found = true end
    end
    return found
end

-- basic_auth ------------------------------------------------------------------------

---HTTP Basic authentication: `users` ({name = password}) or
---`validate(user, password, c) -> boolean`; `c.locals.user` is the name.
---A 401 with the challenge otherwise. Use it over HTTPS only.
---@param opts {users?: table<string, string>, validate?: (fun(user: string, password: string, c: table): boolean), realm?: string}
function M.basic_auth(opts)
    opts = options.check(opts, {users = true, validate = true, realm = true}, "middleware.basic_auth")
    if not opts.users and not opts.validate then bad("middleware.basic_auth", "users or validate expected") end
    local realm = (opts.realm or "Restricted"):gsub('[\\"]', "")
    local challenge = ('Basic realm="%s", charset="UTF-8"'):format(realm)
    local users = opts.users
    local check = opts.validate or function(user, password, _)
        local expected = users[user]
        -- The same work for an unknown user (timing).
        return crypto.equal(password, expected or ("\0" .. password)) and expected ~= nil
    end
    return function(c, next)
        local value = c:header("Authorization") or ""
        local encoded = value:match("^[Bb]asic%s+(%S+)%s*$")
        local decoded = encoded and encoding.base64.decode(encoded)
        local user, password = (decoded or ""):match("^([^:]*):(.*)$")
        if user and check(user, password, c) then
            c.locals.user = user
            return next()
        end
        return http.error.unauthorized(nil, nil, {headers = {["WWW-Authenticate"] = challenge}})
    end
end

-- key_auth --------------------------------------------------------------------------

---An API key: from a header (`lookup = "header:X-API-Key"`, the default),
---`"bearer"` (Authorization: Bearer), `"query:<name>"` or
---`"cookie:<name>"`; checked against `keys` (constant time) or by
---`validate(key, c)`. `c.locals.api_key` holds it; a 401 otherwise.
---@param opts {keys?: string[], validate?: (fun(key: string, c: table): boolean), lookup?: string}
function M.key_auth(opts)
    opts = options.check(opts, {keys = true, validate = true, lookup = true}, "middleware.key_auth")
    if not opts.keys and not opts.validate then bad("middleware.key_auth", "keys or validate expected") end
    local lookup = opts.lookup or "header:X-API-Key"
    local kind, name = lookup:match("^(%a+):(.+)$")
    if lookup == "bearer" then kind = "bearer" end
    if kind ~= "header" and kind ~= "query" and kind ~= "cookie" and kind ~= "bearer" then
        bad("middleware.key_auth", "lookup: \"header:<name>\", \"bearer\", \"query:<name>\" or \"cookie:<name>\"")
    end
    local keys = opts.keys
    local check = opts.validate or function(key, _) return any_equal(key, keys) end
    return function(c, next)
        local key
        if kind == "header" then key = c:header(name)
        elseif kind == "query" then key = c:query(name)
        elseif kind == "cookie" then key = c:cookie(name)
        else key = (c:header("Authorization") or ""):match("^[Bb]earer%s+(%S+)%s*$") end
        if key and key ~= "" and check(key, c) then
            c.locals.api_key = key
            return next()
        end
        return http.error.unauthorized("a valid API key is required")
    end
end

-- jwt -------------------------------------------------------------------------------

local HMAC = {HS256 = "sha256", HS384 = "sha384", HS512 = "sha512"}
local RSA = {RS256 = {hash = "sha256", padding = "pkcs1"}, RS384 = {hash = "sha384", padding = "pkcs1"},
             RS512 = {hash = "sha512", padding = "pkcs1"}, PS256 = {hash = "sha256", padding = "pss"},
             PS384 = {hash = "sha384", padding = "pss"}, PS512 = {hash = "sha512", padding = "pss"}}
local EC = {ES256 = {hash = "sha256", format = "raw", curve = "P-256"},
            ES384 = {hash = "sha384", format = "raw", curve = "P-384"},
            ES512 = {hash = "sha512", format = "raw", curve = "P-521"}}

-- The key object of a PEM text or a key.
local function key_of(key, func)
    if type(key) == "string" then
        local k, message = crypto.load_key(key)
        if not k then bad(func, "key: " .. tostring(message), 2) end
        return k
    end
    if type(key) ~= "table" or type(key.verify) ~= "function" then bad(func, "key: a @std.crypto key or PEM expected", 2) end
    return key
end

-- The one algorithm a key allows (never chosen by the token: an RSA public
-- key must not verify an HMAC made with its bytes).
local function default_algorithm(secret, key)
    if secret then return "HS256" end
    if key.type == "rsa" then return "RS256" end
    if key.type == "ed25519" then return "EdDSA" end
    for alg, spec in pairs(EC) do if spec.curve == key.curve then return alg end end
    return nil
end

local function sign(alg, secret, key, data)
    if HMAC[alg] then return crypto.hmac(HMAC[alg], secret, data, {raw = true}) end
    if RSA[alg] then return key:sign(data, {hash = RSA[alg].hash, padding = RSA[alg].padding}) end
    if EC[alg] then return key:sign(data, {hash = EC[alg].hash, format = "raw"}) end
    if alg == "EdDSA" then return key:sign(data) end
    error("http: jwt: unknown algorithm " .. tostring(alg), 3)
end

local function verify(alg, secret, key, data, signature)
    if HMAC[alg] then return crypto.equal(crypto.hmac(HMAC[alg], secret, data, {raw = true}), signature) end
    if RSA[alg] then return key:verify(data, signature, {hash = RSA[alg].hash, padding = RSA[alg].padding}) end
    if EC[alg] then return key:verify(data, signature, {hash = EC[alg].hash, format = "raw"}) end
    if alg == "EdDSA" then return key:verify(data, signature) end
    return false
end

---A signed JWT of `claims`: `secret` (HS256…) or `key` (a private key:
---RS256, PS256, ES256, EdDSA…); `algorithm` (by default the key's);
---`expires_in` seconds sets `exp` (and `iat`).
---
---```lua
---local token = mw.jwt_sign({sub = user.id}, {secret = secret, expires_in = 3600})
---```
---@param claims table
---@param opts {secret?: string, key?: table|string, algorithm?: string, expires_in?: number}
---@return string
function M.jwt_sign(claims, opts)
    opts = options.check(opts, {secret = true, key = true, algorithm = true, expires_in = true}, "middleware.jwt_sign")
    if type(claims) ~= "table" then bad("middleware.jwt_sign", "claims: a table expected") end
    local key = opts.key and key_of(opts.key, "middleware.jwt_sign")
    local alg = opts.algorithm or default_algorithm(opts.secret, key)
    if not alg or alg == "none" then bad("middleware.jwt_sign", "algorithm: a signing algorithm expected") end
    local body = {}
    for k, v in pairs(claims) do body[k] = v end
    if opts.expires_in then
        body.iat = body.iat or os.time()
        body.exp = os.time() + opts.expires_in
    end
    local data = b64(json.encode({alg = alg, typ = "JWT"})) .. "." .. b64(json.encode(body))
    return data .. "." .. b64(sign(alg, opts.secret, key, data))
end

---Requires a valid JWT (from `Authorization: Bearer`, or the cookie
---`cookie`): signed by `secret` (HMAC) or `key` (a public key), with one
---of `algorithms` (by default the one the key implies: never "none",
---never an algorithm the token picks), not expired (`exp`, `nbf`, with
---`leeway` seconds), from `issuer` and for `audience` when given. Its
---claims are `c.locals.jwt`; a 401 otherwise.
---@param opts {secret?: string, key?: table|string, algorithms?: string[], issuer?: string, audience?: string, leeway?: number, cookie?: string}
function M.jwt(opts)
    opts = options.check(opts, {secret = true, key = true, algorithms = true, issuer = true, audience = true,
                                leeway = true, cookie = true}, "middleware.jwt")
    if not opts.secret and not opts.key then bad("middleware.jwt", "secret or key expected") end
    if opts.secret and opts.key then bad("middleware.jwt", "secret or key, not both") end
    if opts.secret and (type(opts.secret) ~= "string" or #opts.secret < 32) then
        bad("middleware.jwt", "secret: at least 32 bytes expected")
    end
    local key = opts.key and key_of(opts.key, "middleware.jwt")
    local allowed = {}
    for _, alg in ipairs(opts.algorithms or {default_algorithm(opts.secret, key)}) do
        if alg == "none" then bad("middleware.jwt", "algorithms: \"none\" is never allowed") end
        if (opts.secret ~= nil) ~= (HMAC[alg] ~= nil) then
            bad("middleware.jwt", ("algorithms: %s does not go with %s"):format(alg, opts.secret and "a secret" or "a key"))
        end
        allowed[alg] = true
    end
    local leeway = opts.leeway or 0
    local function refuse(why)
        return http.error.unauthorized(why, nil,
            {headers = {["WWW-Authenticate"] = ('Bearer error="invalid_token", error_description="%s"'):format(why)}})
    end
    return function(c, next)
        local token = (c:header("Authorization") or ""):match("^[Bb]earer%s+(%S+)%s*$")
        if not token and opts.cookie then token = c:cookie(opts.cookie) end
        if not token then
            return http.error.unauthorized("a token is required", nil,
                                           {headers = {["WWW-Authenticate"] = "Bearer"}})
        end
        local h64, p64, s64 = token:match("^([%w%-_]+)%.([%w%-_]+)%.([%w%-_]*)$")
        local header = h64 and json.decode(unb64(h64) or "")
        local claims = p64 and json.decode(unb64(p64) or "")
        local signature = s64 and unb64(s64)
        if type(header) ~= "table" or type(claims) ~= "table" or not signature then return refuse("malformed token") end
        local alg = header.alg
        if type(alg) ~= "string" or not allowed[alg] then return refuse("algorithm not allowed") end
        local ok, valid = pcall(verify, alg, opts.secret, key, h64 .. "." .. p64, signature)
        if not ok or not valid then return refuse("bad signature") end
        local now = os.time()
        if claims.exp ~= nil and (type(claims.exp) ~= "number" or now > claims.exp + leeway) then
            return refuse("token expired")
        end
        if claims.nbf ~= nil and (type(claims.nbf) ~= "number" or now + leeway < claims.nbf) then
            return refuse("token not valid yet")
        end
        if opts.issuer and claims.iss ~= opts.issuer then return refuse("wrong issuer") end
        if opts.audience then
            local aud, found = claims.aud, false
            if type(aud) == "table" then
                for _, a in ipairs(aud) do if a == opts.audience then found = true end end
            else
                found = aud == opts.audience
            end
            if not found then return refuse("wrong audience") end
        end
        c.locals.jwt = claims
        return next()
    end
end

-- session ---------------------------------------------------------------------------

---A store of sessions kept in memory (one process; lost on restart), at
---most `max` (100,000) at once, the oldest dropped first.
---@param opts? {max?: integer}
function M.memory_store(opts)
    opts = options.check(opts, {max = true}, "middleware.memory_store")
    local max, data, order, head, count = opts.max or 100000, {}, {}, 1, 0
    local store = {}
    function store.get(id)
        local entry = data[id]
        if not entry then return nil end
        if entry.expires <= os.time() then data[id] = nil count = count - 1 return nil end
        return entry.value
    end
    function store.set(id, value, ttl)
        if not data[id] then
            count = count + 1
            order[#order + 1] = id
        end
        data[id] = {value = value, expires = os.time() + ttl}
        while count > max and head <= #order do
            local oldest = order[head]
            order[head] = nil
            head = head + 1
            if data[oldest] then data[oldest] = nil count = count - 1 end
        end
        if #order - head > 2 * max or (head > 1024 and head > #order / 2) then
            local kept, seen = {}, {}
            for i = head, #order do
                local k = order[i]
                if data[k] and not seen[k] then kept[#kept + 1] = k seen[k] = true end
            end
            order, head = kept, 1
        end
    end
    function store.delete(id)
        if data[id] then data[id] = nil count = count - 1 end
    end
    return store
end

---A store of sessions as files in `dir` (private; names are hashes of the
---ids), kept across restarts; expired files are removed hourly.
---@param dir string
function M.file_store(dir)
    if type(dir) ~= "string" then bad("middleware.file_store", "a directory expected") end
    assert(fs.mkdir(dir, {parents = true, mode = "700"}) or fs.is_dir(dir))
    local function file(id) return dir .. "/" .. crypto.hash("sha256", id) .. ".json" end
    local store = {}
    function store.get(id)
        local text = fs.read(file(id))
        local entry = text and json.decode(text)
        if type(entry) ~= "table" or type(entry.expires) ~= "number" then return nil end
        if entry.expires <= os.time() then fs.remove(file(id)) return nil end
        return entry.value
    end
    local swept = 0
    -- Sessions nobody comes back for leave the disk once expired.
    local function sweep(now)
        swept = now
        for _, entry in ipairs(fs.list(dir) or {}) do
            local name = type(entry) == "table" and entry.name or entry
            if type(name) == "string" and name:match("^%x+%.json$") then
                local text = fs.read(dir .. "/" .. name)
                local doc = text and json.decode(text)
                if type(doc) ~= "table" or type(doc.expires) ~= "number" or doc.expires <= now then
                    fs.remove(dir .. "/" .. name)
                end
            end
        end
    end
    function store.set(id, value, ttl)
        local now = os.time()
        -- A session that cannot be saved is an error of the request (a 500
        -- that is logged), never a user logged out without a word.
        local ok, message = fs.write(file(id), json.encode({value = value, expires = now + ttl}),
                                     {atomic = true, mode = "600"})
        if not ok then error("middleware.file_store: " .. message, 0) end
        if now - swept >= 3600 then pcall(sweep, now) end
    end
    function store.delete(id) fs.remove(file(id)) end
    return store
end

---A session (`c.locals.session`).
---@class std.http.session
local Session = {}
Session.__index = Session

---A value of the session.
function Session:get(key) return self.data[key] end
---Sets a value (JSON-encodable).
function Session:set(key, value) self.data[key] = value self.changed = true end
---Removes a value.
function Session:delete(key) self.data[key] = nil self.changed = true end
---A new id for the same data: call it on login (session fixation).
function Session:regenerate() self.regenerated = true self.changed = true end
---Forgets the session (logout).
function Session:destroy() self.data = {} self.destroyed = true self.changed = true end

---Sessions: a random id in a cookie (`cookie`, "session"; HttpOnly,
---SameSite=Lax, Secure over HTTPS, Path=/), data in `store`
---(`memory_store()` by default; `file_store(dir)`, or any {get, set,
---delete}), for `ttl` seconds (24 h) since the last request and
---`max_age` (7 days) since it began, however active.
---@param opts? {store?: table, cookie?: string, ttl?: number, max_age?: number}
function M.session(opts)
    opts = options.check(opts, {store = true, cookie = true, ttl = true, max_age = true}, "middleware.session")
    local max_age = opts.max_age or (7 * 86400)
    local store = opts.store or M.memory_store()
    if type(store) ~= "table" or type(store.get) ~= "function" or type(store.set) ~= "function"
        or type(store.delete) ~= "function" then
        bad("middleware.session", "store: a {get, set, delete} expected")
    end
    local name = opts.cookie or "session"
    local ttl = opts.ttl or 86400
    return function(c, next)
        local id = c:cookie(name)
        local entry = id and id:match("^[%w%-_]+$") and #id == 43 and store.get(id)
        local now = os.time()
        local data, created
        if type(entry) == "table" and type(entry.data) == "table" and type(entry.created) == "number"
            and entry.created + max_age > now then
            data, created = entry.data, entry.created
        else
            if type(entry) == "table" then store.delete(id) end
            id = nil
        end
        local session = setmetatable({data = data or {}, id = id}, Session)
        c.locals.session = session
        local res = next()
        if session.destroyed then
            if session.id then store.delete(session.id) end
            res.headers:add("Set-Cookie", ("%s=; Path=/; Max-Age=0; HttpOnly; SameSite=Lax"):format(name))
            return res
        end
        if session.regenerated and session.id then
            store.delete(session.id)
            session.id = nil
        end
        if not session.changed and not session.id then return res end
        if not session.id then session.id = b64(crypto.random(32)) end
        created = created or now
        local left = math.min(ttl, created + max_age - now)
        store.set(session.id, {data = session.data, created = created}, left)
        local cookie = ("%s=%s; Path=/; Max-Age=%d; HttpOnly; SameSite=Lax"):format(name, session.id, left)
        if c:secure() then cookie = cookie .. "; Secure" end
        res.headers:add("Set-Cookie", cookie)
        return res
    end
end

-- flash -----------------------------------------------------------------------------

---Messages for the next request (`c:redirect():with(k, v)`, `c:flash(k)`)
---and a form's input (`with_input`, `c:old_input(name)`), in a cookie
---encrypted with `secret` (32 bytes), read once, valid for `max_age`
---seconds (600).
---@param opts {secret: string, cookie?: string, max_age?: number}
function M.flash(opts)
    opts = options.check(opts, {secret = true, cookie = true, max_age = true}, "middleware.flash")
    local max_age = opts.max_age or 600
    local secret = opts.secret
    if type(secret) ~= "string" or #secret ~= 32 then bad("middleware.flash", "secret: 32 random bytes expected") end
    local name = opts.cookie or "flash"
    local aead = crypto.xchacha20_poly1305
    return function(c, next)
        local incoming, old_input = {}, nil
        local raw = c:cookie(name)
        if raw then
            local sealed = unb64(raw)
            local opened = sealed and aead.open(secret, sealed, {aad = name})
            local value = opened and json.decode(opened)
            -- (an old sealed value replayed, or planted by a sibling
            -- subdomain long ago, is ignored)
            if type(value) == "table" and type(value.t) == "number" and value.t + max_age >= os.time() then
                incoming = type(value.messages) == "table" and value.messages or {}
                old_input = type(value.input) == "table" and value.input or nil
            end
        end
        local flash = {incoming = incoming, old_input = old_input, out = {}}
        c.locals._flash = flash
        local res = next()
        local has_out = next_key(flash.out) ~= nil or flash.input ~= nil
        if has_out then
            local t = os.time()
            local payload = json.encode({messages = flash.out, input = flash.input, t = t})
            if #payload > 3000 then payload = json.encode({messages = flash.out, t = t}) end
            local cookie_age = ("; Max-Age=%d"):format(max_age)
            local value = b64(aead.seal(secret, payload, {aad = name}))
            local cookie = ("%s=%s; Path=/; HttpOnly; SameSite=Lax"):format(name, value) .. cookie_age
            if c:secure() then cookie = cookie .. "; Secure" end
            res.headers:add("Set-Cookie", cookie)
        elseif raw then
            res.headers:add("Set-Cookie", ("%s=; Path=/; Max-Age=0; HttpOnly; SameSite=Lax"):format(name))
        end
        return res
    end
end

return M
