-- @std.http's basic middlewares (docs/specs/std-http.md, "Middleware"):
-- logger, recover, request_id, response_time, timeout, body_limit, skip.
-- Internal: the API is @std.http.middleware.

local http = require("@std.http")
local json = require("@std.json")
local options = require("@std.http.internal.options")
local random = require("@std.random")
local time = require("@std.time")

local M = {}

local bad = options.bad

local FORMATS = {common = true, combined = true, json = true}

local function size_of(res)
    if res.body then return #res.body end
    if res.file then return res.file.length end
    return nil
end

---Logs each request: `format` "common" (the default), "combined" or
---"json"; to `output(line)`, to a @std.log logger (`log`), or to stdout.
---The query is never logged (it may carry secrets).
---
---```lua
---app:use(mw.logger({format = "json", log = log.named("http")}))
---```
---@param opts? {format?: "common"|"combined"|"json", output?: fun(line: string), log?: table}
---@return fun(c: table, next: function): table
function M.logger(opts)
    opts = options.check(opts, {format = true, output = true, log = true}, "middleware.logger")
    local format = opts.format or "common"
    if not FORMATS[format] then bad("middleware.logger", "format: \"common\", \"combined\" or \"json\" expected") end
    local output = opts.output or function(line) io.stdout:write(line, "\n") end
    local logger = opts.log
    return function(c, next)
        local started = time.monotonic()
        local res = next()
        local ms = (time.monotonic() - started) * 1000
        local bytes = size_of(res)
        if logger then
            logger.info("request", {method = c:method(), path = c:path(), status = res.status, ms = ms, ip = c:ip(),
                                    bytes = bytes, request_id = c.locals.request_id})
            return res
        end
        if format == "json" then
            output(json.encode({time = os.date("!%Y-%m-%dT%H:%M:%SZ"), ip = c:ip(), method = c:method(), path = c:path(),
                                status = res.status, bytes = bytes, ms = math.floor(ms * 10 + 0.5) / 10,
                                user_agent = c:user_agent(), request_id = c.locals.request_id}))
            return res
        end
        local line = ('%s - - [%s] "%s %s %s" %d %s'):format(c:ip(), os.date("!%d/%b/%Y:%H:%M:%S +0000"), c:method(),
                                                             c:path(), c:protocol(), res.status, bytes or "-")
        if format == "combined" then
            line = line .. (' "%s" "%s"'):format(c:referer():gsub('"', "%%22"), c:user_agent():gsub('"', "%%22"))
        end
        output(line)
        return res
    end
end

---Calls `handler(c, err)` for each bug (an error that is not an HTTP
---error) a handler raised: to report it. The client still gets a bare 500.
---@param opts? {handler?: fun(c: table, err: any)}
function M.recover(opts)
    opts = options.check(opts, {handler = true}, "middleware.recover")
    local handler = opts.handler or function(_, err) io.stderr:write("http: ", tostring(err), "\n") end
    return function(c, next)
        local res = next()
        local err = res.error
        if res.status == 500 and err and err.cause ~= nil and not http.error.is(err.cause) then
            pcall(handler, c, err.cause)
        end
        return res
    end
end

---Gives each request an ID (`c.locals.request_id`, and the response's
---header): the client's when it is sane (1 to 128 visible characters),
---else 16 random bytes in hex.
---@param opts? {header?: string}
function M.request_id(opts)
    opts = options.check(opts, {header = true}, "middleware.request_id")
    local header = opts.header or "X-Request-ID"
    return function(c, next)
        local id = c:header(header)
        if not id or #id > 128 or not id:match("^[!-~]+$") then
            id = random.bytes(16):gsub(".", function(b) return ("%02x"):format(b:byte()) end)
        end
        c.locals.request_id = id
        c:set_header(header, id)
        return next()
    end
end

---Sets X-Response-Time ("12.3ms").
function M.response_time()
    return function(c, next)
        local started = time.monotonic()
        local res = next()
        res.headers:set("X-Response-Time", ("%.1fms"):format((time.monotonic() - started) * 1000))
        return res
    end
end

---Bounds the rest of the chain to `seconds`: past them, everything it
---started is cancelled and the client gets a 503.
---@param seconds number
function M.timeout(seconds)
    options.seconds(seconds, "seconds", "middleware.timeout")
    local async = require("@std.async")
    return function(c, next)
        local res, _, code = async.timeout(seconds, next)
        if code == "timeout" then return http.error.service_unavailable("the request took too long") end
        return res
    end
end

---A body limit for the routes it guards, smaller than the app's ("1MB").
---@param size integer|string
function M.body_limit(size)
    local limit = options.size(size, "size", "middleware.body_limit")
    return function(c, next)
        c._limit = limit
        return next()
    end
end

---`middleware`, except for requests where `predicate(c)` holds.
---@param middleware fun(c: table, next: function): table
---@param predicate fun(c: table): boolean
function M.skip(middleware, predicate)
    if type(middleware) ~= "function" or type(predicate) ~= "function" then
        bad("middleware.skip", "a middleware and a predicate expected")
    end
    return function(c, next)
        if predicate(c) then return next() end
        return middleware(c, next)
    end
end

return M
