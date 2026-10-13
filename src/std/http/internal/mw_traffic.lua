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

-- A bounded map: the oldest keys go first past `max`.
local function bounded(max)
    local data, order, head, count = {}, {}, 1, 0
    local map = {}
    function map.get(key) return data[key] end
    function map.set(key, value)
        if data[key] == nil then
            count = count + 1
            order[#order + 1] = key
        end
        data[key] = value
        while count > max do
            local oldest = order[head]
            order[head] = nil
            head = head + 1
            if data[oldest] ~= nil then data[oldest] = nil count = count - 1 end
        end
        if head > 1024 and head > #order / 2 then
            local kept = {}
            for i = head, #order do kept[#kept + 1] = order[i] end
            order, head = kept, 1
        end
    end
    function map.delete(key)
        if data[key] ~= nil then data[key] = nil count = count - 1 end
    end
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
    local key_of = opts.key or function(c) return c:ip() end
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

local function copy_response(res)
    local h = headers.new(res.headers)
    return {status = res.status, headers = h, body = res.body}
end

---Requests with an Idempotency-Key (POST and PATCH by default) run once:
---a repeat within `lifetime` seconds (a day) gets the first answer again
---(with `Idempotent-Replayed: true`); one that arrives while the first
---still runs gets a 409. Answers of 5xx are not kept. Keys are 1 to 255
---visible characters (else 400).
---@param opts? {lifetime?: number, methods?: string[], header?: string, keys?: integer}
function M.idempotency(opts)
    opts = options.check(opts, {lifetime = true, methods = true, header = true, keys = true}, "middleware.idempotency")
    local lifetime = opts.lifetime or 86400
    local header = opts.header or "Idempotency-Key"
    local methods = {}
    for _, m in ipairs(opts.methods or {"POST", "PATCH"}) do methods[m] = true end
    local store = bounded(opts.keys or 10000)
    return function(c, next)
        local key = c:header(header)
        if not key or not methods[c:method()] then return next() end
        if #key > 255 or not key:match("^[!-~]+$") then return http.error.bad_request("a malformed " .. header) end
        local id = c:method() .. " " .. c:path() .. " " .. key
        local now = time.monotonic()
        local entry = store.get(id)
        if entry and entry.expires > now then
            if entry.running then return http.error.conflict("a request with this key is still running") end
            local res = copy_response(entry.response)
            res.headers:set("Idempotent-Replayed", "true")
            return setmetatable(res, getmetatable(entry.original))
        end
        store.set(id, {running = true, expires = now + lifetime})
        local res = next()
        if res.status >= 500 or res.stream or res.file then
            store.delete(id)
        else
            store.set(id, {response = copy_response(res), original = res, expires = now + lifetime})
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
---`key(c)` (the method, path and query): answers with Set-Cookie, a
---`Cache-Control` of private, no-store or no-cache, a stream or a file, or
---a status other than 200 are not kept; a request with Cache-Control
---no-cache or no-store skips it. `X-Cache: hit` or `miss`.
---@param opts? {expiration?: number, key?: (fun(c: table): string), keys?: integer}
function M.cache(opts)
    opts = options.check(opts, {expiration = true, key = true, keys = true}, "middleware.cache")
    local expiration = opts.expiration or 60
    local key_of = opts.key or function(c) return c:method() .. " " .. c:original_url() end
    local store = bounded(opts.keys or 10000)
    return function(c, next)
        local method = c:method()
        if method ~= "GET" and method ~= "HEAD" then return next() end
        local asked = directives(c:header("Cache-Control"))
        local key = key_of(c)
        local now = time.monotonic()
        if not asked["no-cache"] and not asked["no-store"] then
            local entry = store.get(key)
            if entry and entry.expires > now then
                local res = copy_response(entry.response)
                res.headers:set("X-Cache", "hit")
                return setmetatable(res, getmetatable(entry.original))
            end
        end
        local res = next()
        local told = directives(res.headers:get("Cache-Control"))
        if res.status == 200 and res.body and not res.stream and not res.file and not res.headers:get("Set-Cookie")
            and not told.private and not told["no-store"] and not told["no-cache"] then
            store.set(key, {response = copy_response(res), original = res, expires = now + expiration})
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
