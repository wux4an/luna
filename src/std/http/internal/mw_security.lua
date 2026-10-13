-- @std.http's security middlewares (docs/specs/std-http.md, "Middleware"):
-- helmet, cors, csrf, host_authorization, encrypt_cookie. Every default is
-- the safe one. Internal: the API is @std.http.middleware.

local cookies = require("@std.http.internal.cookies")
local crypto = require("@std.crypto")
local encoding = require("@std.encoding")
local http = require("@std.http")
local options = require("@std.http.internal.options")

local M = {}

local bad = options.bad

-- helmet ---------------------------------------------------------------------------

local CSP = "default-src 'self'; base-uri 'self'; font-src 'self' https: data:; form-action 'self'; "
    .. "frame-ancestors 'self'; img-src 'self' data:; object-src 'none'; script-src 'self'; "
    .. "script-src-attr 'none'; style-src 'self' https: 'unsafe-inline'; upgrade-insecure-requests"

---Safe response headers (helmet's): a Content-Security-Policy,
---X-Content-Type-Options, X-Frame-Options, Referrer-Policy, the
---Cross-Origin policies, Strict-Transport-Security over HTTPS… A handler's
---own value of a header wins. `csp`, `frame`, `referrer`, `hsts`
---(`{max_age, include_subdomains, preload}`) adjust the main ones (false
---drops it); `headers` sets or drops (false) any other.
---
---```lua
---app:use(mw.helmet({csp = "default-src 'self'; img-src *"}))
---```
---@param opts? {csp?: string|false, frame?: string|false, referrer?: string|false, hsts?: table|false, headers?: table<string, string|false>}
function M.helmet(opts)
    opts = options.check(opts, {csp = true, frame = true, referrer = true, hsts = true, headers = true},
                         "middleware.helmet")
    local headers = {
        ["Content-Security-Policy"] = CSP,
        ["Cross-Origin-Opener-Policy"] = "same-origin",
        ["Cross-Origin-Resource-Policy"] = "same-origin",
        ["Origin-Agent-Cluster"] = "?1",
        ["Referrer-Policy"] = "no-referrer",
        ["X-Content-Type-Options"] = "nosniff",
        ["X-DNS-Prefetch-Control"] = "off",
        ["X-Download-Options"] = "noopen",
        ["X-Frame-Options"] = "SAMEORIGIN",
        ["X-Permitted-Cross-Domain-Policies"] = "none",
        ["X-XSS-Protection"] = "0",
    }
    if opts.csp ~= nil then headers["Content-Security-Policy"] = opts.csp or nil end
    if opts.frame ~= nil then headers["X-Frame-Options"] = opts.frame or nil end
    if opts.referrer ~= nil then headers["Referrer-Policy"] = opts.referrer or nil end
    for name, value in pairs(opts.headers or {}) do headers[name] = value or nil end
    local hsts
    if opts.hsts ~= false then
        local h = options.check(opts.hsts, {max_age = true, include_subdomains = true, preload = true},
                                "middleware.helmet (hsts)")
        hsts = ("max-age=%d"):format(h.max_age or 31536000)
        if h.include_subdomains ~= false then hsts = hsts .. "; includeSubDomains" end
        if h.preload then hsts = hsts .. "; preload" end
    end
    local names = {}
    for name in pairs(headers) do names[#names + 1] = name end
    table.sort(names)
    return function(c, next)
        local res = next()
        local h = res.headers
        for _, name in ipairs(names) do
            if not h:get(name) then h:set(name, headers[name]) end
        end
        if hsts and c:secure() and not h:get("Strict-Transport-Security") then
            h:set("Strict-Transport-Security", hsts)
        end
        return res
    end
end

-- cors -----------------------------------------------------------------------------

local DEFAULT_METHODS = {"GET", "HEAD", "PUT", "PATCH", "POST", "DELETE"}

---Cross-origin requests: no origin is allowed until `origins` says so (a
---list, "*", or `function(origin) -> boolean`). `methods`, `headers`
---(those a preflight may ask for; by default the ones it asks for),
---`expose`, `credentials` (never with "*"), `max_age` (seconds).
---
---```lua
---app:use("/api", mw.cors({origins = {"https://app.example.com"}, credentials = true}))
---```
---@param opts? {origins?: string[]|"*"|(fun(origin: string): boolean), methods?: string[], headers?: string[], expose?: string[], credentials?: boolean, max_age?: integer}
function M.cors(opts)
    opts = options.check(opts, {origins = true, methods = true, headers = true, expose = true, credentials = true,
                                max_age = true}, "middleware.cors")
    local origins = opts.origins
    local allowed
    if origins == nil then
        allowed = function() return false end
    elseif origins == "*" then
        if opts.credentials then bad("middleware.cors", "credentials cannot go with origins = \"*\" (list them)") end
        allowed = function() return true end
    elseif type(origins) == "function" then
        allowed = function(o)
            local ok, result = pcall(origins, o)
            return ok and result == true
        end
    elseif type(origins) == "table" then
        local set = {}
        for _, o in ipairs(origins) do
            if type(o) ~= "string" or o == "*" then bad("middleware.cors", "origins: exact origins expected") end
            set[o:lower()] = true
        end
        allowed = function(o) return set[o:lower()] == true end
    else
        bad("middleware.cors", "origins: a list, \"*\" or a function expected")
    end
    local methods = table.concat(opts.methods or DEFAULT_METHODS, ", ")
    local allow_headers = opts.headers and table.concat(opts.headers, ", ")
    local expose = opts.expose and #opts.expose > 0 and table.concat(opts.expose, ", ")
    local max_age = opts.max_age
    return function(c, next)
        local origin = c:header("Origin")
        if not origin then return next() end
        local ok = allowed(origin)
        local value = ok and (origins == "*" and "*" or origin)
        local preflight = c:method() == "OPTIONS" and c:header("Access-Control-Request-Method")
        if preflight then
            local h = c:headers()
            if not ok then return c:status(204):empty() end
            c:set_header("Access-Control-Allow-Origin", value)
            if origins ~= "*" then c:append_header("Vary", "Origin") end
            if opts.credentials then c:set_header("Access-Control-Allow-Credentials", "true") end
            c:set_header("Access-Control-Allow-Methods", methods)
            local asked = h["access-control-request-headers"]
            local give = allow_headers or (asked and asked:gsub("[^%w%-, ]", ""))
            if give and give ~= "" then c:set_header("Access-Control-Allow-Headers", give) end
            if max_age then c:set_header("Access-Control-Max-Age", tostring(max_age)) end
            return c:status(204):empty()
        end
        local res = next()
        if ok then
            res.headers:set("Access-Control-Allow-Origin", value)
            if opts.credentials then res.headers:set("Access-Control-Allow-Credentials", "true") end
            if expose then res.headers:set("Access-Control-Expose-Headers", expose) end
        end
        if origins ~= "*" then res.headers:add("Vary", "Origin") end
        return res
    end
end

-- csrf -----------------------------------------------------------------------------

local SAFE = {GET = true, HEAD = true, OPTIONS = true, TRACE = true}

local function hex(bytes)
    return (bytes:gsub(".", function(b) return ("%02x"):format(b:byte()) end))
end

---Cross-site request forgery: Fetch Metadata first (as Go 1.25's
---CrossOriginProtection): a request that changes something (not GET,
---HEAD, OPTIONS) passes when the browser says it is same-origin
---(Sec-Fetch-Site), or its Origin is this host's or one of `origins`;
---a request without either header is not from a browser and passes.
---With `token = true`, it also needs a token (a cookie and the
---`X-CSRF-Token` header or the `_csrf` form field; `c.locals.csrf_token`
---to put in pages).
---@param opts? {origins?: string[], token?: boolean, cookie?: string}
function M.csrf(opts)
    opts = options.check(opts, {origins = true, token = true, cookie = true}, "middleware.csrf")
    local trusted = {}
    for _, o in ipairs(opts.origins or {}) do trusted[o:lower()] = true end
    local cookie_name = opts.cookie or "csrf"
    return function(c, next)
        local token
        if opts.token then
            token = c:cookie(cookie_name)
            if not token or not token:match("^%x+$") or #token ~= 64 then
                token = hex(crypto.random(32))
                c:set_cookie(cookie_name, token, {http_only = true, same_site = "strict", secure = c:secure()})
            end
            c.locals.csrf_token = token
        end
        if SAFE[c:method()] then return next() end
        local site = c:header("Sec-Fetch-Site")
        local origin = c:header("Origin")
        local same = origin and origin:lower() == c:base_url():lower()
        local from_trusted = origin and trusted[origin:lower()]
        if site then
            if site ~= "same-origin" and site ~= "none" and not from_trusted then
                return http.error.forbidden("cross-origin request refused")
            end
        elseif origin and not same and not from_trusted then
            return http.error.forbidden("cross-origin request refused")
        end
        if opts.token then
            local given = c:header("X-CSRF-Token")
            if not given and (c:is("form") or c:is("multipart")) then
                local ok, fields = pcall(c.form, c)
                given = ok and type(fields._csrf) == "string" and fields._csrf or nil
            end
            if not given or not c:cookie(cookie_name) or not crypto.equal(given, c:cookie(cookie_name)) then
                return http.error.forbidden("missing or wrong CSRF token")
            end
        end
        return next()
    end
end

-- host_authorization -----------------------------------------------------------------

---Only requests for `hosts` (exact names; ".example.com" for it and its
---subdomains) are served; the rest get a 403 (DNS rebinding).
---@param opts {hosts: string[]}
function M.host_authorization(opts)
    opts = options.check(opts, {hosts = true}, "middleware.host_authorization")
    if type(opts.hosts) ~= "table" or #opts.hosts == 0 then
        bad("middleware.host_authorization", "hosts: a list of host names expected")
    end
    local exact, suffixes = {}, {}
    for _, h in ipairs(opts.hosts) do
        h = h:lower()
        if h:sub(1, 1) == "." then suffixes[#suffixes + 1] = h else exact[h] = true end
    end
    return function(c, next)
        local host = c:hostname():gsub("%.$", "")
        if exact[host] then return next() end
        for _, s in ipairs(suffixes) do
            if host == s:sub(2) or (#host > #s and host:sub(-#s) == s) then return next() end
        end
        return http.error.forbidden("host not allowed")
    end
end

-- encrypt_cookie ---------------------------------------------------------------------

local function b64(s) return (encoding.base64.encode(s, {url = true, padding = false})) end
local function unb64(s)
    local ok, out = pcall(encoding.base64.decode, s, {url = true})
    return ok and out or nil
end

---Encrypts cookie values (XChaCha20-Poly1305 with `key`, 32 bytes, the
---name as associated data) on the way out and decrypts them on the way in;
---a value that does not decrypt is dropped. `except` lists names left as
---they are.
---@param opts {key: string, except?: string[]}
function M.encrypt_cookie(opts)
    opts = options.check(opts, {key = true, except = true}, "middleware.encrypt_cookie")
    local key = opts.key
    if type(key) ~= "string" or #key ~= 32 then bad("middleware.encrypt_cookie", "key: 32 random bytes expected") end
    local aead = crypto.xchacha20_poly1305
    local except = {}
    for _, name in ipairs(opts.except or {}) do except[name] = true end
    return function(c, next)
        local plain = {}
        for name, value in pairs(c:cookies()) do
            if except[name] then
                plain[name] = value
            else
                local sealed = unb64(value)
                local opened = sealed and aead.open(key, sealed, {aad = name})
                if opened then plain[name] = opened end
            end
        end
        c._cookies = plain
        local res = next()
        local h = res.headers
        local list = h:all("Set-Cookie")
        if #list > 0 then
            h:remove("Set-Cookie")
            for _, line in ipairs(list) do
                local name, value, rest = line:match("^([^=]+)=([^;]*)(.*)$")
                if name and not except[name] and value ~= "" then
                    line = name .. "=" .. b64(aead.seal(key, value, {aad = name})) .. rest
                end
                h:add("Set-Cookie", line)
            end
        end
        return res
    end
end

M._b64, M._unb64 = b64, unb64
M._cookies = cookies

return M
