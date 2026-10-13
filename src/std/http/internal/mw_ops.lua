-- @std.http's route and operation middlewares (docs/specs/std-http.md,
-- "Middleware"): rewrite, redirect, trailing_slash, method_override,
-- healthcheck, metrics, paginate, body_dump, proxy. Internal: the API is
-- @std.http.middleware.

local context = require("@std.http.internal.context")
local http = require("@std.http")
local options = require("@std.http.internal.options")
local time = require("@std.time")

local M = {}

local bad = options.bad

-- Rules {["/old/*"] = "/new/$1"} compiled: a list of {pattern, replacement}.
local function rules_of(rules, func)
    if type(rules) ~= "table" then bad(func, "rules: a table of pattern = replacement expected", 2) end
    local list = {}
    for from, to in pairs(rules) do
        if type(from) ~= "string" or from:sub(1, 1) ~= "/" or type(to) ~= "string" then
            bad(func, "rules: paths (\"/old/*\") and replacements (\"/new/$1\") expected", 2)
        end
        local pattern = "^" .. from:gsub("[%^%$%(%)%%%.%[%]%+%-%?]", "%%%0"):gsub("%*", "(.*)") .. "$"
        list[#list + 1] = {pattern = pattern, to = to, length = #from}
    end
    -- The most specific (longest) rule first, for a stable order.
    table.sort(list, function(a, b) if a.length ~= b.length then return a.length > b.length end return a.pattern < b.pattern end)
    return list
end

local function apply(list, path)
    for _, rule in ipairs(list) do
        local captures = {path:match(rule.pattern)}
        if #captures > 0 or path:match(rule.pattern) then
            return (rule.to:gsub("%$(%d)", function(n) return captures[tonumber(n)] or "" end)), rule
        end
    end
    return nil
end

-- Points the request at another target (path and query), before routing.
local function retarget(c, target)
    c.request.target = target
    c.request.path = context.normalize(target) or "/"
    c._path, c._query = nil, nil
end

---Rewrites paths before routing (`app:pre`): `{["/old/*"] = "/new/$1"}`,
---each `*` a `$n`; a replacement may carry a query.
---@param rules table<string, string>
function M.rewrite(rules)
    local list = rules_of(rules, "middleware.rewrite")
    return function(c, next)
        local to = apply(list, c:path())
        if to then
            local query = c:original_url():match("%?(.*)$")
            if query and not to:find("?", 1, true) then to = to .. "?" .. query end
            retarget(c, to)
        end
        return next()
    end
end

-- A path to redirect to that stays on this host: "//evil.com" and
-- "/\evil.com" are other hosts to a browser, so leading slashes and
-- backslashes become one "/", and a backslash anywhere is encoded.
local function same_host(to)
    if to:match("^[%a][%w+.%-]*:") then return to end   -- a URL the rules wrote
    return ((to:gsub("\\", "%%5C"):gsub("^/+", "/")))
end

---Redirects paths (`{["/old/*"] = "/new/$1"}`) with `status` (302); the
---query goes along.
---@param rules table<string, string>
---@param status? integer
function M.redirect(rules, status)
    local list = rules_of(rules, "middleware.redirect")
    status = status or 302
    return function(c, next)
        local to, rule = apply(list, c:path())
        if not to then return next() end
        -- (a captured part comes from the request: it never makes a URL of
        -- a relative replacement)
        if not rule.to:match("^[%a][%w+.%-]*:") then to = same_host(to) end
        local query = c:original_url():match("%?(.*)$")
        if query and not to:find("?", 1, true) then to = to .. "?" .. query end
        return c:redirect(to, status)
    end
end

---Paths with a trailing slash (but "/") are redirected to the one without
---it (301 for GET and HEAD, 308 for the rest), or rewritten in place
---(`redirect = false`). For `strict_routing` apps.
---@param opts? {redirect?: boolean}
function M.trailing_slash(opts)
    opts = options.check(opts, {redirect = true}, "middleware.trailing_slash")
    return function(c, next)
        local path = c:path()
        if #path > 1 and path:sub(-1) == "/" then
            local bare = path:gsub("/+$", "")
            if bare == "" then bare = "/" end
            local query = c:original_url():match("%?(.*)$")
            local to = same_host(bare) .. (query and "?" .. query or "")
            if opts.redirect == false then
                retarget(c, to)
            else
                local method = c:method()
                return c:redirect(to, (method == "GET" or method == "HEAD") and 301 or 308)
            end
        end
        return next()
    end
end

local OVERRIDES = {PUT = true, PATCH = true, DELETE = true}

-- The methods metrics label by name; any other is "OTHER" (HTTP/2 lets a
-- client make up methods: each would be a series).
local METHODS = {GET = true, HEAD = true, POST = true, PUT = true, PATCH = true, DELETE = true, OPTIONS = true,
                 CONNECT = true, TRACE = true}
local MAX_SERIES = 2000

---A form's POST as PUT, PATCH or DELETE, from its `_method` field (an
---urlencoded form) or the X-HTTP-Method-Override header (`app:pre`).
---@param opts? {field?: string, header?: string}
function M.method_override(opts)
    opts = options.check(opts, {field = true, header = true}, "middleware.method_override")
    local field, header = opts.field or "_method", opts.header or "X-HTTP-Method-Override"
    return function(c, next)
        if c:method() ~= "POST" then return next() end
        local wanted = c:header(header)
        if not wanted and c:is("form") then
            local ok, fields = pcall(c.form, c)
            wanted = ok and type(fields[field]) == "string" and fields[field] or nil
        end
        wanted = wanted and wanted:upper()
        if wanted and OVERRIDES[wanted] then c.request.method = wanted end
        return next()
    end
end

---Health endpoints: `live` (/livez), `ready` (/readyz), `startup`
---(/startupz), each answering 200 "OK" or 503 by its check (a function;
---none: always OK).
---@param opts? {live?: (fun(c: table): boolean), ready?: (fun(c: table): boolean), startup?: (fun(c: table): boolean), paths?: {live?: string, ready?: string, startup?: string}}
function M.healthcheck(opts)
    opts = options.check(opts, {live = true, ready = true, startup = true, paths = true}, "middleware.healthcheck")
    local paths = opts.paths or {}
    local routes = {[paths.live or "/livez"] = opts.live, [paths.ready or "/readyz"] = opts.ready,
                    [paths.startup or "/startupz"] = opts.startup}
    local known = {[paths.live or "/livez"] = true, [paths.ready or "/readyz"] = true,
                   [paths.startup or "/startupz"] = true}
    return function(c, next)
        local path = c:path()
        if not known[path] or (c:method() ~= "GET" and c:method() ~= "HEAD") then return next() end
        local check = routes[path]
        local ok = true
        if check then
            local ran, result = pcall(check, c)
            ok = ran and result == true
        end
        c:set_header("Cache-Control", "no-store")
        if ok then return c:text("OK") end
        return c:status(503):text("unavailable")
    end
end

local BUCKETS = {0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5, 10}

---Counts requests by method, route (its pattern: never the raw path, so
---the series stay few) and status, and their durations (a histogram),
---served in Prometheus's text format at `path` (/metrics).
---@param opts? {path?: string}
function M.metrics(opts)
    opts = options.check(opts, {path = true}, "middleware.metrics")
    local path = opts.path or "/metrics"
    local counts, order = {}, {}
    local buckets, sum, total, in_flight = {}, 0, 0, 0
    for i = 1, #BUCKETS do buckets[i] = 0 end
    local function label(s) return (tostring(s):gsub('[\\"\n]', function(ch) return ch == "\n" and "\\n" or "\\" .. ch end)) end
    return function(c, next)
        if c:path() == path and c:method() == "GET" then
            local lines = {"# HELP http_requests_total Requests answered.", "# TYPE http_requests_total counter"}
            for _, key in ipairs(order) do lines[#lines + 1] = key .. " " .. counts[key] end
            lines[#lines + 1] = "# HELP http_request_duration_seconds Time to answer."
            lines[#lines + 1] = "# TYPE http_request_duration_seconds histogram"
            for i, le in ipairs(BUCKETS) do
                lines[#lines + 1] = ('http_request_duration_seconds_bucket{le="%s"} %d'):format(tostring(le), buckets[i])
            end
            lines[#lines + 1] = ('http_request_duration_seconds_bucket{le="+Inf"} %d'):format(total)
            lines[#lines + 1] = ("http_request_duration_seconds_sum %.6f"):format(sum)
            lines[#lines + 1] = ("http_request_duration_seconds_count %d"):format(total)
            lines[#lines + 1] = "# HELP http_requests_in_flight Requests being answered."
            lines[#lines + 1] = "# TYPE http_requests_in_flight gauge"
            lines[#lines + 1] = ("http_requests_in_flight %d"):format(in_flight)
            return c:type("text/plain; version=0.0.4"):send(table.concat(lines, "\n") .. "\n")
        end
        in_flight = in_flight + 1
        local started = time.monotonic()
        local res = next()
        in_flight = in_flight - 1
        local seconds = time.monotonic() - started
        local route = c:route()
        local method = c:method()
        if not METHODS[method] then method = "OTHER" end
        local key = ('http_requests_total{method="%s",route="%s",status="%d"}'):format(
            label(method), label(route and route.path or "unmatched"), res.status)
        -- A bounded number of series: past it, one for the rest.
        if not counts[key] and #order >= MAX_SERIES then
            key = 'http_requests_total{method="OTHER",route="other",status="0"}'
        end
        if not counts[key] then
            counts[key] = 0
            order[#order + 1] = key
        end
        counts[key] = counts[key] + 1
        for i, le in ipairs(BUCKETS) do
            if seconds <= le then buckets[i] = buckets[i] + 1 end
        end
        sum, total = sum + seconds, total + 1
        return res
    end
end

---Reads `page` and `per_page` from the query into `c.locals.page`
---(`{page, per_page, offset, limit}`): per_page `default` (20), at most
---`max` (100); a page or size that is not a positive integer is a 400.
---@param opts? {default?: integer, max?: integer}
function M.paginate(opts)
    opts = options.check(opts, {default = true, max = true}, "middleware.paginate")
    local default, max = opts.default or 20, opts.max or 100
    return function(c, next)
        local page = c:query_int("page", 1)
        local per = c:query_int("per_page", default)
        if page < 1 or per < 1 then return http.error.bad_request("page and per_page are positive integers") end
        per = math.min(per, max)
        c.locals.page = {page = page, per_page = per, offset = (page - 1) * per, limit = per}
        return next()
    end
end

---Calls `fn(c, request_body, response_body)` after each request (the
---bodies that were read and written as strings; nil otherwise): for
---debugging, never in production.
---@param fn fun(c: table, request: string?, response: string?)
function M.body_dump(fn)
    if type(fn) ~= "function" then bad("middleware.body_dump", "a function expected") end
    return function(c, next)
        local res = next()
        pcall(fn, c, c._body_text, res.body)
        return res
    end
end

-- proxy ----------------------------------------------------------------------------

local HOP = {connection = true, ["keep-alive"] = true, te = true, trailer = true, ["transfer-encoding"] = true,
             upgrade = true, ["proxy-authorization"] = true, ["proxy-authenticate"] = true, ["proxy-connection"] = true,
             host = true, ["content-length"] = true}

-- The hop-by-hop headers of a message: the fixed ones and those its
-- Connection header names.
-- What the proxy says about the request's origin (written by it alone).
local FORWARDING = {["x-forwarded-for"] = true, ["x-forwarded-proto"] = true, ["x-forwarded-host"] = true,
                    ["x-forwarded-port"] = true, ["x-forwarded-prefix"] = true, forwarded = true,
                    ["x-real-ip"] = true}

local function hop_set(h)
    local set = {}
    for k in pairs(HOP) do set[k] = true end
    for _, value in ipairs(h:all("connection")) do
        for name in value:gmatch("[^,%s]+") do set[name:lower()] = true end
    end
    return set
end

-- Failures that mean the target never got the request; a reset may come
-- after it did, so only requests safe to repeat are retried on it.
local RETRYABLE = {refused = true, unreachable = true, not_found = true}
local IDEMPOTENT = {GET = true, HEAD = true, OPTIONS = true, PUT = true, DELETE = true, TRACE = true}

---A reverse proxy to `targets` (base URLs): `balance` "round_robin" (the
---default), "least_connections" or "hash" (by the client's address);
---`retries` other targets when one cannot be reached (1); `timeout` (30 s);
---`health = {path, interval}` checks targets in the background and skips
---those down. The path and query go as they came; hop-by-hop headers are
---dropped; X-Forwarded-For, -Proto and -Host are added; the answer
---streams back. 502 when no target answers, 504 on a timeout.
---
---```lua
---app:use("/api", mw.proxy({targets = {"http://10.0.0.2:8080", "http://10.0.0.3:8080"}}))
---```
---@param opts {targets: string[], balance?: "round_robin"|"least_connections"|"hash", retries?: integer, timeout?: number, health?: {path: string, interval?: number}, tls?: table}
function M.proxy(opts)
    opts = options.check(opts, {targets = true, balance = true, retries = true, timeout = true, health = true, tls = true},
                         "middleware.proxy")
    if type(opts.targets) ~= "table" or #opts.targets == 0 then bad("middleware.proxy", "targets: a list of URLs expected") end
    local client = require("@std.http.client")
    local url = require("@std.url")
    local targets = {}
    for _, t in ipairs(opts.targets) do
        local parsed = type(t) == "string" and url.parse(t)
        if not parsed or (parsed.scheme ~= "http" and parsed.scheme ~= "https") then
            bad("middleware.proxy", "targets: http or https URLs expected")
        end
        targets[#targets + 1] = {base = (parsed.scheme .. "://" .. parsed.host), up = true, active = 0}
    end
    local balance = opts.balance or "round_robin"
    if balance ~= "round_robin" and balance ~= "least_connections" and balance ~= "hash" then
        bad("middleware.proxy", "balance: round_robin, least_connections or hash")
    end
    local retries = opts.retries or 1
    local fetcher = client.new({timeout = opts.timeout or 30, redirects = 0, decompress = false, proxy = false,
                                tls = opts.tls})
    local turn = 0
    local proxy_websocket
    if opts.health then
        local async = require("@std.async")
        local interval = opts.health.interval or 10
        async.spawn({detached = true}, function()
            while true do
                for _, t in ipairs(targets) do
                    local res = fetcher:fetch(t.base .. opts.health.path, {timeout = math.min(interval, 5)})
                    t.up = res ~= nil and res.status < 500
                end
                async.sleep(interval)
            end
        end)
    end

    -- The targets in the order to try them for this request.
    local function order(c)
        local list = {}
        for _, t in ipairs(targets) do if t.up then list[#list + 1] = t end end
        if #list == 0 then list = targets end
        local first
        if balance == "least_connections" then
            first = 1
            for i, t in ipairs(list) do if t.active < list[first].active then first = i end end
        elseif balance == "hash" then
            local h = 0
            for ch in c:ip():gmatch(".") do h = (h * 31 + ch:byte()) % 2147483647 end
            first = h % #list + 1
        else
            turn = turn % #list + 1
            first = turn
        end
        local result = {}
        for i = 0, #list - 1 do result[#result + 1] = list[(first - 1 + i) % #list + 1] end
        return result
    end

    -- A WebSocket goes through: the target's connection first, then the
    -- client's handshake with the subprotocol the target chose, and the
    -- messages pumped both ways until either side closes.
    function proxy_websocket(c, list, h)
        local ws = require("@std.http.internal.ws")
        local async = require("@std.async")
        local protocols = {}
        for p in (c:header("Sec-WebSocket-Protocol") or ""):gmatch("[^,%s]+") do protocols[#protocols + 1] = p end
        local forward = {}
        for name, value in pairs(h) do
            local lower = name:lower()
            if not lower:find("^sec%-websocket%-") then forward[name] = value end
        end
        local upstream, message
        for _, t in ipairs(list) do
            local target = t.base:gsub("^http", "ws") .. c:original_url()
            upstream, message = client.websocket(target, {protocols = #protocols > 0 and protocols or nil,
                                                          headers = forward, timeout = opts.timeout or 30, tls = opts.tls})
            if upstream then break end
        end
        if not upstream then return http.error.bad_gateway(message and (message:gsub("^http%.websocket: ", "")) or nil) end
        local down, err = ws.upgrade(c, {protocols = upstream.protocol and {upstream.protocol} or nil, origins = "*",
                                         max = upstream.max})
        if not down then
            upstream:close(1001)
            return err or c:drop()
        end
        local function pump(from, to)
            while true do
                local data, kind = from:receive()
                if not data then break end
                if not to:send(data, {binary = kind == "binary"}) then break end
            end
            if not to.closed then to:close(from.close_code ~= 1005 and from.close_code or 1000, from.close_reason) end
        end
        local back = async.spawn(function() pump(upstream, down) end)
        pump(down, upstream)
        back:wait()
        return c:drop()
    end

    return function(c, next)
        local request = c.request
        local target = c:original_url()
        -- Origin-form only, and no encoded "/" or "\": a target may resolve
        -- them otherwise (/api/..%2fadmin leaving the prefix).
        if target:sub(1, 1) ~= "/" or target:match("^[^?]*%%2[fF]") or target:match("^[^?]*%%5[cC]") then
            return http.error.bad_request("a path the proxy does not forward")
        end
        local hops = hop_set(request.headers)
        -- Names in lower case (one key per header, whatever case the client
        -- used); what says where the request came from is the proxy's to
        -- write, never the client's.
        local h = {}
        for name, value in request.headers:pairs() do
            local lower = name:lower()
            if not hops[lower] and not FORWARDING[lower] then
                if h[lower] then
                    if type(h[lower]) == "string" then h[lower] = {h[lower]} end
                    h[lower][#h[lower] + 1] = value
                else
                    h[lower] = value
                end
            end
        end
        -- The chain so far only from a proxy listen's `proxy` trusts.
        local prior = c:_trusted_peer() and request.headers:all("x-forwarded-for")
        prior = prior and #prior > 0 and table.concat(prior, ", ") or nil
        h["x-forwarded-for"] = (prior and prior .. ", " or "") .. (c._info.remote or "")
        h["x-forwarded-proto"] = c:scheme()
        h["x-forwarded-host"] = c:host()
        if (request.headers.upgrade or ""):lower():find("websocket", 1, true) then
            return proxy_websocket(c, order(c), h)
        end
        local body = c:body()
        local res, message, code
        for attempt, t in ipairs(order(c)) do
            if attempt > retries + 1 then break end
            t.active = t.active + 1
            res, message, code = fetcher:fetch(t.base .. target, {method = request.method, headers = h,
                                                                           body = body, stream = true})
            if not res then t.active = t.active - 1 end
            if res or not (RETRYABLE[code] or (code == "reset" and IDEMPOTENT[request.method])) then
                if res then
                    local target = t
                    local finish = function() target.active = target.active - 1 end
                    local back_hops = hop_set(res.headers)
                    for name, value in res.headers:pairs() do
                        if not back_hops[name:lower()] then c:append_header(name, value) end
                    end
                    c:status(res.status)
                    if request.method == "HEAD" or res.status == 204 or res.status == 304 then
                        res:close()
                        finish()
                        return c:empty()
                    end
                    return c:stream(function(write)
                        while true do
                            local piece = res:read(65536)
                            if not piece then break end
                            if not write(piece) then break end
                        end
                        res:close()
                        finish()
                    end)
                end
                break
            end
        end
        if code == "timeout" then return http.error.gateway_timeout() end
        return http.error.bad_gateway(message and (message:gsub("^http%.fetch: ", "")) or nil)
    end
end

return M
