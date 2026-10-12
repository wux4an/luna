-- @std.http.client: HTTP requests (docs/specs/std-http.md, "Client").
-- `client.fetch` for any request with the default client, `client.new` for
-- a configured one. HTTP/1.1 over @std.net and @std.tls, through the parts
-- in src/std/http/internal/ (the wire: h1.lua over the native core).

local form = require("@std.http.internal.form")
local gzip = require("@std.compress.gzip")
local h1 = require("@std.http.internal.h1")
local headers = require("@std.http.internal.headers")
local json = require("@std.json")
local multipart = require("@std.http.internal.multipart")
local net = require("@std.net")
local options = require("@std.http.internal.options")
local time = require("@std.time")
local tls = require("@std.tls")
local url = require("@std.url")
local zlib = require("@std.compress.zlib")

---@class std.http.client_module
local M = {}

local USER_AGENT = "luna-http/1"
local DEFAULTS = {timeout = 30, connect_timeout = 10, max_response_bytes = 64 * 1024 * 1024}
-- What the wire may send back: a response head and its fields.
local LIMITS = {head_bytes = 64 * 1024, fields = 200}

local bad = options.bad

-- Content encodings ----------------------------------------------------------------

-- gzip always; brotli and zstd when the program loaded their modules
-- (docs/specs/std-http.md, decision 17): a client does not carry brotli's
-- 850 KB unless the program asked for it.
local function decoders()
    local list = {gzip = gzip, ["x-gzip"] = gzip, deflate = zlib}
    list.br = package.loaded["@std.compress.brotli"]
    list.zstd = package.loaded["@std.compress.zstd"]
    return list
end

local function accept_encoding()
    local list = decoders()
    local names = {}
    if list.br then names[#names + 1] = "br" end
    if list.zstd then names[#names + 1] = "zstd" end
    names[#names + 1] = "gzip"
    return table.concat(names, ", ")
end

-- Responses -------------------------------------------------------------------------

---A response.
---@class std.http.response
---@field status integer
---@field ok boolean 2xx
---@field headers std.http.headers
---@field url string the URL that answered (after redirects)
---@field redirected boolean
---@field version string "1.1"
---@field reason string
---@field package _reader std.http.h1_reader
---@field package _received integer
---@field package _max integer?
---@field package _buffer string
---@field package _body string?
---@field package _done boolean?
---@field package _closed boolean?
---@field package _decoder table?
---@field package _timeout fun(): number
---@field package _release fun(reusable: boolean)
local Response = {}
Response.__index = Response

local function fail(func, message, code)
    if message and not message:find("^http") then message = "http." .. func .. ": " .. message end
    return nil, message, code
end

-- The next piece of the body, decoded, within the limit; nil at the end.
local function next_piece(self)
    if self._done then return nil end
    while true do
        local piece, message, code = self._reader:body(self._timeout())
        if message then
            self:_finish(false)
            return fail("fetch", message, code)
        end
        if piece == nil then
            local rest = ""
            if self._decoder then
                local tail, m, c = self._decoder:finish()
                if not tail then
                    self:_finish(false)
                    return fail("fetch", m, c)
                end
                rest = tail
            end
            self:_finish(true)
            if rest ~= "" then return rest end
            return nil
        end
        if self._decoder then
            local out, m, c = self._decoder:write(piece)
            if not out then
                self:_finish(false)
                return fail("fetch", m, c)
            end
            piece = out
        end
        self._received = self._received + #piece
        if self._max and self._received > self._max then
            self:_finish(false)
            return nil, ("http.fetch: a response larger than %d bytes"):format(self._max), "too_long"
        end
        if piece ~= "" then return piece end
    end
end

function Response:_finish(reusable)
    if self._done then return end
    self._done = true
    self._release(reusable and self._reader.keep_alive ~= false)
end

-- Reads the whole body (once).
function Response:_load()
    if self._body then return self._body end
    local out = {}
    while true do
        local piece, message, code = next_piece(self)
        if not piece then
            if message then return nil, message, code end
            break
        end
        out[#out + 1] = piece
    end
    self._body = table.concat(out)
    return self._body
end

---The body, as received (decoded from its Content-Encoding).
---@return string? body
---@return string? message
---@return string? code
function Response:body()
    return self:_load()
end

-- A Latin-1 string as UTF-8.
local function latin1(s)
    return (s:gsub("[\128-\255]", function(c)
        local b = c:byte()
        return string.char(0xC0 + math.floor(b / 64), 0x80 + b % 64)
    end))
end

---The body as text in UTF-8 (a Latin-1 charset converted).
---@return string?
---@return string?
---@return string?
function Response:text()
    local body, message, code = self:_load()
    if not body then return nil, message, code end
    local content_type = self.headers["content-type"] or ""
    local charset = (content_type:match("[Cc][Hh][Aa][Rr][Ss][Ee][Tt]=\"?([%w%-_]+)") or ""):lower()
    if charset == "iso-8859-1" or charset == "latin1" or charset == "latin-1" then return latin1(body) end
    return body
end

---The body decoded as JSON.
---@return any
---@return string?
---@return string?
function Response:json()
    local body, message, code = self:_load()
    if not body then return nil, message, code end
    local value, m, c = json.decode(body)
    if m then return fail("json", m, c) end
    return value
end

local function check_open(self, func)
    if self._closed then error(("http.response:%s: the response is closed"):format(func), 3) end
    if self._body then error(("http.response:%s: the body was read whole"):format(func), 3) end
end

---Up to `n` bytes of a streamed body (what has arrived), or nil at its end.
---@param n integer
---@return string?
---@return string?
---@return string?
function Response:read(n)
    check_open(self, "read")
    if type(n) ~= "number" or n < 1 then bad("response:read", "a positive size expected") end
    local buffer = self._buffer
    if buffer == "" then
        local piece, message, code = next_piece(self)
        if not piece then return nil, message, code end
        buffer = piece
    end
    self._buffer = buffer:sub(n + 1)
    return buffer:sub(1, n)
end

---The pieces of a streamed body, as they arrive (raises on an error).
---@return fun(): string?
function Response:chunks()
    check_open(self, "chunks")
    return function()
        if self._buffer ~= "" then
            local piece = self._buffer
            self._buffer = ""
            return piece
        end
        local piece, message = next_piece(self)
        if message then error(message, 2) end
        return piece
    end
end

---The lines of a streamed body, without "\n" or "\r\n" (raises on an
---error).
---@return fun(): string?
function Response:lines()
    check_open(self, "lines")
    local pending, ended = {}, false
    return function()
        while true do
            local buffer = self._buffer
            local at = buffer:find("\n", 1, true)
            if at then
                self._buffer = buffer:sub(at + 1)
                pending[#pending + 1] = buffer:sub(1, at - 1)
                local line = table.concat(pending):gsub("\r$", "")
                pending = {}
                return line
            end
            if ended then
                if buffer == "" and #pending == 0 then return nil end
                self._buffer = ""
                pending[#pending + 1] = buffer
                local line = table.concat(pending)
                pending = {}
                return line
            end
            pending[#pending + 1] = buffer
            self._buffer = ""
            local piece, message = next_piece(self)
            if message then error(message, 2) end
            if piece then self._buffer = piece else ended = true end
        end
    end
end

---Ends a streamed response before its end (the connection is not reused).
function Response:close()
    if self._closed then return end
    self._closed = true
    self:_finish(false)
end

-- Requests --------------------------------------------------------------------------

---A client.
---@class std.http.client
---@field package base_url string?
---@field package headers std.http.headers?
---@field package query table?
---@field package timeout number
---@field package connect_timeout number
---@field package max_response_bytes integer
---@field package decompress boolean
---@field package tls table?
---@field package unix string?
---@field package redirects integer
---@field package retry table?
---@field package idle table<string, table[]>
---@field package per_host integer
---@field package pool_idle number
---@field package cookies std.http.jar?
local Client = {}
Client.__index = Client

local FETCH = {method = true, headers = true, query = true, body = true, json = true, form = true, multipart = true,
               timeout = true, connect_timeout = true, stream = true, max_response_bytes = true, decompress = true,
               tls = true, redirects = true, retry = true, cookies = true}
local NEW = {base_url = true, headers = true, query = true, timeout = true, connect_timeout = true,
             max_response_bytes = true, decompress = true, tls = true, unix = true, redirects = true, retry = true,
             pool = true, cookies = true}

local function merge_headers(h, extra, func, level)
    if extra == nil then return end
    if type(extra) ~= "table" then bad(func, "headers: a table expected", level + 1) end
    local ok, err = pcall(function()
        local given = headers.is(extra) and extra or headers.new(extra)
        local seen = {}
        for name in given:pairs() do
            local lower = name:lower()
            if not seen[lower] then
                seen[lower] = true
                h:remove(name)
            end
        end
        for name, value in given:pairs() do h:add(name, value) end
    end)
    if not ok then error(("bad argument to '%s' (%s)"):format(func, tostring(err):gsub("^.-%((.*)%)$", "%1")),
                         level + 2) end
end

-- The request's body: the bytes (or a source of pieces) and its type.
local function body_of(opts, func, level)
    local given = 0
    for _, key in ipairs({"body", "json", "form", "multipart"}) do
        if opts[key] ~= nil then given = given + 1 end
    end
    if given > 1 then bad(func, "give one of body, json, form and multipart", level + 1) end
    if opts.json ~= nil then return json.encode(opts.json), "application/json" end
    if opts.form ~= nil then
        if type(opts.form) ~= "table" then bad(func, "form: a table expected", level + 1) end
        return form.encode(opts.form), "application/x-www-form-urlencoded"
    end
    if opts.multipart ~= nil then
        if type(opts.multipart) ~= "table" then bad(func, "multipart: a table expected", level + 1) end
        local content_type, pieces = multipart.build(opts.multipart)
        local i, current = 0, nil
        return function()
            while true do
                if current then
                    local chunk = current()
                    if chunk then return chunk end
                    current = nil
                end
                i = i + 1
                local piece = pieces[i]
                if piece == nil then return nil end
                if type(piece) == "function" then current = piece else return piece end
            end
        end, content_type
    end
    local body = opts.body
    if body == nil or type(body) == "string" then return body end
    if type(body) == "function" then return body end
    if type(body) == "table" and type(body.read) == "function" then
        return function() return body:read(65536) end
    end
    bad(func, "body: a string, a function or a reader expected", level + 1)
end

local IDEMPOTENT = {GET = true, HEAD = true, OPTIONS = true, PUT = true, DELETE = true, TRACE = true}
local REDIRECTS = {[301] = true, [302] = true, [303] = true, [307] = true, [308] = true}
local RETRY = {max = true, on = true, backoff = true, max_delay = true, methods = true}
local ERROR_CODES = {timeout = true, refused = true, reset = true, closed = true, not_found = true,
                     unreachable = true, tls = true}

-- A retry policy from options: {max, on_status, on_code, backoff, max_delay, methods}.
local function retry_policy(given, func, level)
    if given == nil then return nil end
    if type(given) ~= "table" then bad(func, "retry: a table expected", level + 1) end
    options.check(given, RETRY, func .. " (retry)", level + 1)
    local policy = {max = given.max or 0, on_status = {}, on_code = {}, backoff = given.backoff or "exponential",
                    max_delay = given.max_delay or 30}
    if type(policy.max) ~= "number" or policy.max % 1 ~= 0 or policy.max < 0 then
        bad(func, "retry.max: a whole number of retries expected", level + 1)
    end
    for _, item in ipairs(given.on or {502, 503, 504, "timeout", "refused"}) do
        if type(item) == "number" and item >= 100 and item <= 599 then
            policy.on_status[item] = true
        elseif ERROR_CODES[item] then
            policy.on_code[item] = true
        else
            bad(func, ("retry.on: a status code or an error code (timeout, refused…) expected, got %s"):format(
                tostring(item)), level + 1)
        end
    end
    if policy.backoff ~= "exponential" and policy.backoff ~= "constant" then
        bad(func, "retry.backoff: \"exponential\" or \"constant\" expected", level + 1)
    end
    options.seconds(policy.max_delay, "retry.max_delay", func, level + 1)
    if given.methods ~= nil then
        if type(given.methods) ~= "table" then bad(func, "retry.methods: a list of methods expected", level + 1) end
        policy.methods = {}
        for _, m in ipairs(given.methods) do policy.methods[m] = true end
    end
    return policy
end

-- The pool: idle connections per origin, the most recent first.
local function take_idle(self, key)
    local list = self.idle[key]
    if not list then return nil end
    local now = time.monotonic()
    while #list > 0 do
        local entry = table.remove(list)
        if now - entry.used < self.pool_idle then return entry end
        entry.conn:close()
    end
    return nil
end

local function put_idle(self, key, entry)
    local list = self.idle[key]
    if not list then
        list = {}
        self.idle[key] = list
    end
    if #list >= self.per_host then
        entry.conn:close()
        return
    end
    entry.used = time.monotonic()
    list[#list + 1] = entry
end

-- A new connection to the request's origin: {conn, reader}, or nil, message, code.
local function connect(self, req, deadline)
    local left = deadline - time.monotonic()
    if left <= 0 then return nil, "http.fetch: timed out", "timeout" end
    local limit = math.min(left, self.connect_timeout)
    local conn, message, code
    if self.unix then
        conn, message, code = net.unix.connect(self.unix)
    elseif req.scheme == "https" then
        local opts = {timeout = limit, alpn = {"http/1.1"}}
        for key, value in pairs(req.tls or {}) do opts[key] = value end
        conn, message, code = tls.connect(req.host, req.port, opts)
    else
        conn, message, code = net.tcp.connect(req.host, req.port, {timeout = limit})
    end
    if not conn then return fail("fetch", message, code) end
    return {conn = conn, reader = h1.reader(conn, "response", LIMITS)}
end

-- Writes all of `data` before the deadline.
local function send(entry, data, deadline)
    local left = deadline - time.monotonic()
    if left <= 0 then return nil, "http.fetch: timed out", "timeout" end
    local ok, message, code = entry.conn:write(data, {timeout = left})
    if not ok then return fail("fetch", message, code) end
    return true
end

-- Sends the request's head and body on `entry`.
local function send_request(req, entry, deadline)
    local body = req.body()
    local h = req.headers
    if type(body) == "string" then
        if #body > 0 or req.method == "POST" or req.method == "PUT" or req.method == "PATCH" then
            h:set("Content-Length", #body)
        else
            h:remove("Content-Length")
        end
        h:remove("Transfer-Encoding")
    elseif body then
        h:remove("Content-Length")
        h:set("Transfer-Encoding", "chunked")
    else
        h:remove("Content-Length")
        h:remove("Transfer-Encoding")
    end
    local head = h1.request_head(req.method, req.target, h)
    if type(body) == "string" and #body <= 65536 then return send(entry, head .. body, deadline) end
    local ok, message, code = send(entry, head, deadline)
    if not ok then return nil, message, code end
    if type(body) == "string" then return send(entry, body, deadline) end
    if not body then return true end
    while true do
        local piece = body()
        if piece == nil then return send(entry, h1.last_chunk(), deadline) end
        if type(piece) ~= "string" then error("http.fetch: the body's source gave a " .. type(piece), 0) end
        if #piece > 0 then
            ok, message, code = send(entry, h1.chunk(piece), deadline)
            if not ok then return nil, message, code end
        end
    end
end

-- One exchange on one URL: the response (its head read), or nil, message, code.
local function exchange(self, req, deadline)
    local key = (self.unix and "unix:" .. self.unix .. "|" or "") .. req.scheme .. "://" .. req.host .. ":" .. req.port
    for attempt = 1, 2 do
        local entry = take_idle(self, key)
        local reused = entry ~= nil
        local message, code
        if not entry then
            entry, message, code = connect(self, req, deadline)
            if not entry then return nil, message, code end
        end
        local function close() entry.conn:close() end
        local ok
        ok, message, code = send_request(req, entry, deadline)
        local response
        if ok then
            local reader = entry.reader
            while true do
                if req.method == "HEAD" then reader:skip_body() end
                local left = deadline - time.monotonic()
                if left <= 0 then
                    response, message, code = nil, "http.fetch: timed out", "timeout"
                    break
                end
                response, message, code = reader:head(left)
                if not response then
                    if not message then message, code = "http.fetch: the server closed the connection", "closed" end
                    break
                end
                if response.status >= 200 or response.status == 101 then break end
                while reader:body(left) do end   -- 1xx: an interim response
            end
        end
        if response then
            local reader = entry.reader
            local res = setmetatable({status = response.status,
                                      ok = response.status >= 200 and response.status < 300,
                                      headers = response.headers, url = req.href, redirected = false,
                                      version = response.version, reason = response.reason, _reader = reader,
                                      _received = 0, _max = req.max, _buffer = ""}, Response)
            res._timeout = function()
                local left = deadline - time.monotonic()
                return left > 0 and left or 0.001
            end
            res._release = function(reusable)
                if reusable then put_idle(self, key, entry) else close() end
            end
            local encoding = req.decompress
                and (response.headers["content-encoding"] or ""):lower():match("^%s*(%S+)%s*$")
            local decoder = encoding and decoders()[encoding]
            if decoder then res._decoder = decoder.decompressor({max = req.max}) end
            if not reader.in_body then res:_finish(true) end
            return res
        end
        close()
        -- A reused connection the server had closed while it was idle: the
        -- request did not reach it, so it goes again on a new connection.
        local stale = reused and (code == "closed" or code == "reset")
        if not (stale and req.replayable and attempt == 1) then return fail("fetch", message, code) end
    end
end

-- Reads (a little of) a response that will not be returned, so its
-- connection can be reused, or closes it.
local function discard(res)
    if res._done then return end
    local length = tonumber(res.headers["content-length"] or "")
    if length and length <= 65536 then
        res:_load()
    else
        res:close()
    end
end

-- Seconds a Retry-After asks for, or nil.
local function retry_after(res)
    local value = res.headers["retry-after"]
    if not value then return nil end
    local seconds = tonumber(value:match("^%s*(%d+)%s*$") or "")
    if seconds then return seconds end
    local dates = require("@std.http.internal.dates")
    local at = dates.parse(value)
    return at and math.max(0, at - os.time()) or nil
end

-- The exchange with the retries the policy allows.
local function with_retries(self, req, deadline)
    local policy = req.retry
    local res, message, code = exchange(self, req, deadline)
    if not policy or policy.max == 0 or not req.replayable then return res, message, code end
    local allowed = policy.methods and policy.methods[req.method]
        or (not policy.methods and (IDEMPOTENT[req.method] or req.headers["idempotency-key"] ~= nil))
    if not allowed then return res, message, code end
    for attempt = 1, policy.max do
        local again = (res and policy.on_status[res.status]) or (not res and policy.on_code[code])
        if not again then return res, message, code end
        local delay = policy.backoff == "constant" and policy.max_delay
            or math.min(policy.max_delay, 0.5 * 2 ^ (attempt - 1)) * math.random()
        if res then
            local asked = retry_after(res)
            if asked then
                if asked > policy.max_delay then return res end
                delay = asked
            end
        end
        if time.monotonic() + delay >= deadline then return res, message, code end
        if res then discard(res) end
        time.sleep(delay)
        res, message, code = exchange(self, req, deadline)
    end
    return res, message, code
end

local SENSITIVE = {"Authorization", "Cookie", "Proxy-Authorization"}

-- A cookie jar (@std.http.jar, or anything with its `header` and `set`):
-- the client never requires the jar's module, so a program without
-- cookies carries no Public Suffix List.
local function check_jar(value, func, level)
    if value == nil then return nil end
    if type(value) ~= "table" or type(value.header) ~= "function" or type(value.set) ~= "function" then
        bad(func, "cookies: a jar expected (require(\"@std.http.jar\").new())", level + 1)
    end
    return value
end

local function origin_of(parsed)
    return parsed.scheme .. "://" .. parsed.host
end

local function fetch(self, u, opts, level)
    local func = "fetch"
    if type(u) ~= "string" then bad(func, "a URL expected", level) end
    opts = options.check(opts, FETCH, func, level)
    local href = u
    if self.base_url then
        local resolved = url.resolve(self.base_url, u)
        if not resolved then bad(func, ("a URL expected, got %q"):format(u), level) end
        href = resolved
    end
    local parsed = url.parse(href)
    if not parsed then bad(func, ("a URL expected, got %q"):format(u), level) end
    if parsed.scheme ~= "http" and parsed.scheme ~= "https" then
        bad(func, ("an http or https URL expected, got %q"):format(u), level)
    end
    local method = opts.method or "GET"
    if type(method) ~= "string" or not method:match("^[!#$%%&'*+%-.^_`|~%w]+$") then
        bad(func, "method: a token expected (\"GET\", \"POST\"…)", level)
    end
    local timeout = opts.timeout and options.seconds(opts.timeout, "timeout", func, level) or self.timeout
    local max = opts.max_response_bytes and options.size(opts.max_response_bytes, "max_response_bytes", func, level)
        or self.max_response_bytes
    local decompress = self.decompress
    if opts.decompress ~= nil then decompress = opts.decompress end
    local redirects = self.redirects
    if opts.redirects ~= nil then
        redirects = opts.redirects
        if type(redirects) ~= "number" or redirects % 1 ~= 0 or redirects < 0 then
            bad(func, "redirects: a whole number expected", level)
        end
    end
    local retry = self.retry
    if opts.retry ~= nil then retry = retry_policy(opts.retry, func, level) end
    local jar = self.cookies
    if opts.cookies ~= nil then jar = check_jar(opts.cookies, func, level) end

    local query = parsed.query
    for _, extra in pairs({self.query or false, opts.query or false}) do
        if extra and next(extra) then
            local encoded = url.query.encode(extra)
            query = query and query ~= "" and query .. "&" .. encoded or encoded
        end
    end
    if query then href = parsed.scheme .. "://" .. parsed.host .. parsed.path .. "?" .. query end

    local h = headers.new()
    h:add("Host", parsed.host)
    h:add("User-Agent", USER_AGENT)
    h:add("Accept", "*/*")
    if decompress then h:add("Accept-Encoding", accept_encoding()) end
    merge_headers(h, self.headers, func, level)
    merge_headers(h, opts.headers, func, level)
    -- The body, made again for each attempt when it can be (a string, JSON,
    -- a form, multipart); a function or a reader is sent once.
    local own_cookie = h.cookie ~= nil
    local first, content_type = body_of(opts, func, level)
    if content_type and not h["content-type"] then h:add("Content-Type", content_type) end
    local replayable = first == nil or type(first) == "string" or opts.multipart ~= nil
    local used = false
    local function body()
        if not used then
            used = true
            return first
        end
        if opts.multipart ~= nil then return (body_of(opts, func, level)) end
        return first
    end

    local req = {method = method, href = href, scheme = parsed.scheme, host = parsed.hostname:gsub("^%[(.*)%]$", "%1"),
                 port = parsed.port or (parsed.scheme == "https" and 443 or 80),
                 target = parsed.path .. (query and "?" .. query or ""), headers = h, body = body,
                 replayable = replayable, max = max, decompress = decompress, retry = retry,
                 tls = opts.tls or self.tls}
    local deadline = time.monotonic() + timeout
    local res, message, code
    local hops = 0
    while true do
        if jar and not own_cookie then
            local cookie = jar:header(req.href)
            if cookie then h:set("Cookie", cookie) else h:remove("Cookie") end
        end
        res, message, code = with_retries(self, req, deadline)
        if not res then return nil, message, code end
        if jar then
            for _, value in ipairs(res.headers:all("set-cookie")) do jar:set(req.href, value) end
        end
        local location = REDIRECTS[res.status] and res.headers.location
        if not location or redirects == 0 then break end
        local status = res.status
        if (status == 307 or status == 308) and not req.replayable then break end
        if hops == redirects then
            res:close()
            return nil, ("http.fetch: more than %d redirects"):format(redirects), "redirects"
        end
        local next_href = url.resolve(req.href, location)
        local next_url = next_href and url.parse(next_href)
        if not next_url or (next_url.scheme ~= "http" and next_url.scheme ~= "https") then break end
        discard(res)
        hops = hops + 1
        if origin_of(next_url) ~= origin_of(url.parse(req.href)) then
            for _, name in ipairs(SENSITIVE) do h:remove(name) end
            own_cookie = false
        end
        if status == 303 and req.method ~= "HEAD" or (status == 301 or status == 302) and req.method == "POST" then
            req.method = "GET"
            req.body = function() return nil end
            req.replayable = true
            h:remove("Content-Type")
        end
        h:set("Host", next_url.host)
        req.href, req.scheme = next_url.href, next_url.scheme
        req.host = next_url.hostname:gsub("^%[(.*)%]$", "%1")
        req.port = next_url.port or (next_url.scheme == "https" and 443 or 80)
        req.target = next_url.path .. (next_url.query and "?" .. next_url.query or "")
    end
    res.redirected = hops > 0
    if opts.stream then return res end
    local loaded
    loaded, message, code = res:_load()
    if not loaded then return nil, message, code end
    return res
end

---Sends a request with this client's settings: a response, or `nil,
---message, code` (`not_found`, `refused`, `timeout`, `reset`,
---`certificate`, `tls`, `too_long`, `invalid`, `closed`).
---@param u string a URL, relative to `base_url` when the client has one
---@param opts? {method?: string, headers?: table, query?: table, body?: string|function|table, json?: any, form?: table, multipart?: table, timeout?: number, connect_timeout?: number, stream?: boolean, max_response_bytes?: integer|string, decompress?: boolean, tls?: table}
---@return std.http.response?
---@return string?
---@return string?
function Client:fetch(u, opts)
    return fetch(self, u, opts, 2)
end

---Closes the client's idle connections.
function Client:close()
    for key, list in pairs(self.idle) do
        for _, entry in ipairs(list) do entry.conn:close() end
        self.idle[key] = nil
    end
end

---A client with settings for every request: `base_url`, `headers`,
---`query`, `timeout` (30 s: the whole request), `connect_timeout` (10 s),
---`max_response_bytes` (64 MiB), `decompress` (true), `tls` (@std.tls's
---client options), `unix` (a socket path every request goes to).
---
---```lua
---local github = client.new({base_url = "https://api.github.com", headers = {Accept = "application/vnd.github+json"}})
---local repo = assert(github:fetch("/repos/lua/lua")):json()
---```
---@param opts? {base_url?: string, headers?: table, query?: table, timeout?: number, connect_timeout?: number, max_response_bytes?: integer|string, decompress?: boolean, tls?: table, unix?: string}
---@return std.http.client
function M.new(opts)
    opts = options.check(opts, NEW, "client.new")
    local self = setmetatable({timeout = DEFAULTS.timeout, connect_timeout = DEFAULTS.connect_timeout,
                               max_response_bytes = DEFAULTS.max_response_bytes, decompress = true, redirects = 10,
                               idle = {}, per_host = 16, pool_idle = 90}, Client)
    if opts.redirects ~= nil then
        if type(opts.redirects) ~= "number" or opts.redirects % 1 ~= 0 or opts.redirects < 0 then
            bad("client.new", "redirects: a whole number expected")
        end
        self.redirects = opts.redirects
    end
    self.retry = retry_policy(opts.retry, "client.new", 1)
    self.cookies = check_jar(opts.cookies, "client.new", 1)
    if opts.pool ~= nil then
        options.check(opts.pool, {per_host = true, idle = true}, "client.new (pool)")
        if opts.pool.per_host ~= nil then
            if type(opts.pool.per_host) ~= "number" or opts.pool.per_host % 1 ~= 0 or opts.pool.per_host < 0 then
                bad("client.new", "pool.per_host: a whole number expected")
            end
            self.per_host = opts.pool.per_host
        end
        if opts.pool.idle ~= nil then self.pool_idle = options.seconds(opts.pool.idle, "pool.idle", "client.new") end
    end
    if opts.base_url ~= nil then
        local parsed = type(opts.base_url) == "string" and url.parse(opts.base_url)
        if not parsed or (parsed.scheme ~= "http" and parsed.scheme ~= "https") then
            bad("client.new", "base_url: an http or https URL expected")
        end
        self.base_url = parsed.href
    end
    if opts.headers ~= nil then
        local ok, h = pcall(headers.new, opts.headers)
        if not ok then bad("client.new", "headers: " .. tostring(h)) end
        self.headers = h
    end
    if opts.query ~= nil then
        if type(opts.query) ~= "table" then bad("client.new", "query: a table expected") end
        self.query = opts.query
    end
    if opts.timeout ~= nil then self.timeout = options.seconds(opts.timeout, "timeout", "client.new") end
    if opts.connect_timeout ~= nil then
        self.connect_timeout = options.seconds(opts.connect_timeout, "connect_timeout", "client.new")
    end
    if opts.max_response_bytes ~= nil then
        self.max_response_bytes = options.size(opts.max_response_bytes, "max_response_bytes", "client.new")
    end
    if opts.decompress ~= nil then self.decompress = opts.decompress and true or false end
    if opts.tls ~= nil then
        if type(opts.tls) ~= "table" then bad("client.new", "tls: a table of @std.tls's options expected") end
        self.tls = opts.tls
    end
    if opts.unix ~= nil then
        if type(opts.unix) ~= "string" then bad("client.new", "unix: a socket path expected") end
        self.unix = opts.unix
    end
    return self
end

local default

---Sends a request with the default client: a response, or `nil, message,
---code`. A 4xx or 5xx is a response (`res.ok` is false), not an error.
---
---```lua
---local res, err, code = client.fetch("https://api.github.com/repos/lua/lua")
---if not res then print(err, code) return end
---print(res.status, res:json().stargazers_count)
---```
---@param u string
---@param opts? {method?: string, headers?: table, query?: table, body?: string|function|table, json?: any, form?: table, multipart?: table, timeout?: number, connect_timeout?: number, stream?: boolean, max_response_bytes?: integer|string, decompress?: boolean, tls?: table}
---@return std.http.response?
---@return string?
---@return string?
function M.fetch(u, opts)
    default = default or M.new()
    return fetch(default, u, opts, 2)
end

return M
