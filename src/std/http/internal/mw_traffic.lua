-- @std.http's traffic middlewares (docs/specs/std-http.md, "Middleware"):
-- limiter, idempotency, cache, etag. Their stores are in memory and
-- bounded. Internal: the API is @std.http.middleware.

local crypto = require("@std.crypto")
local headers = require("@std.http.internal.headers")
local http = require("@std.http")
local options = require("@std.http.internal.options")
local time = require("@std.time")

local M = {}

local bad = options.bad

-- A bounded map: the oldest keys go first past `max` keys or `max_bytes`
-- (the sizes given to `set`). The order of keys is compacted as it grows,
-- whether keys leave by eviction or by `delete`.
local function bounded(max, max_bytes)
    local data, sizes, order, head, count, bytes = {}, {}, {}, 1, 0, 0
    local map = {}
    function map.get(key) return data[key] end
    local function remove(key)
        if data[key] ~= nil then
            data[key] = nil
            count = count - 1
            bytes = bytes - (sizes[key] or 0)
            sizes[key] = nil
        end
    end
    function map.set(key, value, size)
        if data[key] == nil then
            count = count + 1
            order[#order + 1] = key
        end
        bytes = bytes - (sizes[key] or 0) + (size or 0)
        data[key], sizes[key] = value, size
        while (count > max or (max_bytes and bytes > max_bytes)) and head <= #order do
            local oldest = order[head]
            order[head] = nil
            head = head + 1
            if oldest ~= key then remove(oldest) end
        end
        if #order - head > 2 * max + 1024 or (head > 1024 and head > #order / 2) then
            local kept, seen = {}, {}
            for i = head, #order do
                local k = order[i]
                if data[k] ~= nil and not seen[k] then kept[#kept + 1] = k seen[k] = true end
            end
            order, head = kept, 1
        end
    end
    map.delete = remove
    return map
end

-- limiter ---------------------------------------------------------------------------

---At most `max` requests per `window` seconds per key (`key(c)`, by
---default the client's address): a fixed window, or `sliding` (the last
---window weighed in). Past it: 429 with Retry-After; every answer has the
---RateLimit-Limit, -Remaining and -Reset headers.
---
---```lua
---app:use("/api", mw.limiter({max = 100, window = 60}))
---```
---@param opts? {max?: integer, window?: number, key?: (fun(c: table): string), sliding?: boolean, keys?: integer}
function M.limiter(opts)
    opts = options.check(opts, {max = true, window = true, key = true, sliding = true, keys = true}, "middleware.limiter")
    local max, window = opts.max or 60, opts.window or 60
    if type(max) ~= "number" or max < 1 or max % 1 ~= 0 then bad("middleware.limiter", "max: a positive whole number") end
    options.seconds(window, "window", "middleware.limiter")
    -- An IPv6 client owns at least a /64: its addresses are one key.
    local key_of = opts.key or function(c)
        local ip = c:ip()
        if ip:find(":", 1, true) then
            local net = require("@std.net")
            local cidr = net.cidr(ip .. "/64")
            if cidr then return tostring(cidr) end
        end
        return ip
    end
    local store = bounded(opts.keys or 100000)
    return function(c, next)
        local key = tostring(key_of(c) or "")
        local now = time.monotonic()
        local slot = math.floor(now / window)
        local entry = store.get(key)
        if not entry or entry.slot ~= slot then
            local previous = entry and entry.slot == slot - 1 and entry.count or 0
            entry = {slot = slot, count = 0, previous = previous}
        end
        local used = entry.count
        if opts.sliding then
            used = used + entry.previous * (1 - (now - slot * window) / window)
        end
        local reset = math.ceil((slot + 1) * window - now)
        if used + 1 > max then
            store.set(key, entry)
            return http.error.too_many_requests(nil, nil, {retry_after = math.max(1, reset), headers = {
                ["RateLimit-Limit"] = tostring(max), ["RateLimit-Remaining"] = "0", ["RateLimit-Reset"] = tostring(reset)}})
        end
        entry.count = entry.count + 1
        store.set(key, entry)
        local res = next()
        res.headers:set("RateLimit-Limit", tostring(max))
        res.headers:set("RateLimit-Remaining", tostring(math.max(0, math.floor(max - used - 1))))
        res.headers:set("RateLimit-Reset", tostring(reset))
        return res
    end
end

-- idempotency -----------------------------------------------------------------------

-- What the response stores keep at most: in all, and per answer.
local MAX_BYTES = 64 * 1024 * 1024
local MAX_ENTRY = 1024 * 1024

local function copy_response(res, drop_cookies)
    local h = headers.new(res.headers)
    if drop_cookies then h:remove("Set-Cookie") end
    return {status = res.status, headers = h, body = res.body}
end

-- Who is asking, as far as a middleware can tell without knowing the
-- app's users: its credentials (Authorization, cookies), else its address.
local function requester(c)
    local auth, cookie = c:header("Authorization"), c:header("Cookie")
    if auth or cookie then
        return crypto.hash("sha256", (auth or "") .. "\0" .. (cookie or ""))
    end
    return c:ip()
end

---Requests with an Idempotency-Key (POST and PATCH by default) run once:
---a repeat within `lifetime` seconds (a day) gets the first answer again
---(with `Idempotent-Replayed: true`, without its Set-Cookie); one that
---arrives while the first still runs gets a 409; the same key with
---another body gets a 422. Keys belong to who sent them (`scope(c)`: by
---default its credentials, Authorization and cookies, else its address).
---Answers of 5xx, streams and files are not kept. Keys are 1 to 255
---visible characters (else 400).
---@param opts? {lifetime?: number, methods?: string[], header?: string, keys?: integer, scope?: (fun(c: table): string), max_bytes?: integer}
function M.idempotency(opts)
    opts = options.check(opts, {lifetime = true, methods = true, header = true, keys = true, scope = true,
                                max_bytes = true},
                         "middleware.idempotency")
    local scope = opts.scope or requester
    local lifetime = opts.lifetime or 86400
    local header = opts.header or "Idempotency-Key"
    local methods = {}
    for _, m in ipairs(opts.methods or {"POST", "PATCH"}) do methods[m] = true end
    local store = bounded(opts.keys or 10000, opts.max_bytes or MAX_BYTES)
    return function(c, next)
        local key = c:header(header)
        if not key or not methods[c:method()] then return next() end
        if #key > 255 or not key:match("^[!-~]+$") then return http.error.bad_request("a malformed " .. header) end
        local id = table.concat({tostring(scope(c)), c:method(), c:path(), key}, "\0")
        local body = c:body() or ""
        local fingerprint = crypto.hash("sha256", body)
        local now = time.monotonic()
        local entry = store.get(id)
        if entry and entry.expires > now then
            if entry.fingerprint ~= fingerprint then
                return http.error.new(422, "the " .. header .. " was used with another request")
            end
            if entry.running then return http.error.conflict("a request with this key is still running") end
            local res = copy_response(entry.response, true)
            res.headers:set("Idempotent-Replayed", "true")
            return setmetatable(res, getmetatable(entry.original))
        end
        store.set(id, {running = true, fingerprint = fingerprint, expires = now + lifetime}, 64)
        -- (a cancelled or failed handler leaves no key stuck as running)
        local ok, res = pcall(next)
        if not ok then
            store.delete(id)
            error(res, 0)
        end
        local size = res.body and #res.body or 0
        if res.status >= 500 or res.stream or res.file or size > MAX_ENTRY then
            store.delete(id)
        else
            store.set(id, {response = copy_response(res), original = res, fingerprint = fingerprint,
                           expires = now + lifetime}, size + 256)
        end
        return res
    end
end

-- cache -----------------------------------------------------------------------------

local function directives(value)
    local set = {}
    for item in (value or ""):lower():gmatch("[^,]+") do set[item:match("^%s*([^=%s]+)")] = true end
    return set
end

---Keeps GET (and HEAD) answers for `expiration` seconds (60) by
---`key(c)` (the method, host, path and query) and the request's values of
---the answer's Vary headers. Not kept: answers with Set-Cookie, a
---`Cache-Control` of private, no-store or no-cache, `Vary: *`, a stream or
---a file, a status other than 200, more than 1 MB; answers to requests
---with Authorization or cookies (unless the answer says `public` or
---`s-maxage`). A request with Cache-Control no-cache or no-store skips
---it. At most `keys` answers (10000) and `max_bytes` (64 MB). `X-Cache:
---hit` or `miss`. Put it after the middlewares that decide who may see a
---page (a hit answers before what follows it runs).
---@param opts? {expiration?: number, key?: (fun(c: table): string), keys?: integer, max_bytes?: integer}
function M.cache(opts)
    opts = options.check(opts, {expiration = true, key = true, keys = true, max_bytes = true}, "middleware.cache")
    local expiration = opts.expiration or 60
    local key_of = opts.key or function(c) return c:method() .. " " .. c:host() .. " " .. c:original_url() end
    local store = bounded(opts.keys or 10000, opts.max_bytes or MAX_BYTES)
    -- The request's values of `names` (the answer's Vary).
    local function varied(c, names)
        local values = {}
        for i, name in ipairs(names) do values[i] = c:header(name) or "" end
        return table.concat(values, "\0")
    end
    return function(c, next)
        local method = c:method()
        if method ~= "GET" and method ~= "HEAD" then return next() end
        local asked = directives(c:header("Cache-Control"))
        local key = key_of(c)
        local now = time.monotonic()
        if not asked["no-cache"] and not asked["no-store"] then
            local entry = store.get(key)
            if entry and entry.expires > now and varied(c, entry.vary) == entry.values then
                local res = copy_response(entry.response)
                res.headers:set("X-Cache", "hit")
                return setmetatable(res, getmetatable(entry.original))
            end
        end
        local res = next()
        local told = directives(res.headers:get("Cache-Control"))
        local vary = {}
        for _, value in ipairs(res.headers:all("Vary")) do
            for name in value:gmatch("[^,%s]+") do vary[#vary + 1] = name:lower() end
        end
        local star = false
        for _, name in ipairs(vary) do star = star or name == "*" end
        local credentials = c:header("Authorization") or c:header("Cookie")
        if res.status == 200 and res.body and #res.body <= MAX_ENTRY and not res.stream and not res.file
            and not res.headers:get("Set-Cookie") and not told.private and not told["no-store"]
            and not told["no-cache"] and not star
            and (not credentials or told.public or told["s-maxage"]) then
            store.set(key, {response = copy_response(res), original = res, expires = now + expiration, vary = vary,
                            values = varied(c, vary)}, #res.body + 256)
        end
        res.headers:set("X-Cache", "miss")
        return res
    end
end

-- etag ------------------------------------------------------------------------------

---Adds a weak ETag to 200 answers with a body (a hash of it) and answers
---304 when the client's If-None-Match matches.
---@param opts? {}
function M.etag(opts)
    options.check(opts, {}, "middleware.etag")
    return function(c, next)
        local res = next()
        if res.status ~= 200 or not res.body or res.headers:get("ETag") then return res end
        local method = c:method()
        if method ~= "GET" and method ~= "HEAD" then return res end
        local tag = ('W/"%x-%s"'):format(#res.body, crypto.hash("sha256", res.body):sub(1, 16))
        res.headers:set("ETag", tag)
        if c:fresh() or (c:header("If-None-Match") or ""):find(tag:sub(3), 1, true) then
            res.status, res.body = 304, ""
            res.headers:remove("Content-Type")
        end
        return res
    end
end

return M
