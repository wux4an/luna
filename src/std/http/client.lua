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
local Client = {}
Client.__index = Client

local FETCH = {method = true, headers = true, query = true, body = true, json = true, form = true, multipart = true,
               timeout = true, connect_timeout = true, stream = true, max_response_bytes = true, decompress = true,
               tls = true}
local NEW = {base_url = true, headers = true, query = true, timeout = true, connect_timeout = true,
             max_response_bytes = true, decompress = true, tls = true, unix = true}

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

-- The connection to an origin: {conn, reader}, or nil, message, code.
local function connect(self, target, deadline, tls_opts)
    local left = deadline - time.monotonic()
    if left <= 0 then return nil, "http.fetch: timed out", "timeout" end
    local limit = math.min(left, self.connect_timeout)
    local conn, message, code
    if self.unix then
        conn, message, code = net.unix.connect(self.unix)
    elseif target.scheme == "https" then
        local opts = {timeout = limit, alpn = {"http/1.1"}}
        for key, value in pairs(tls_opts or {}) do opts[key] = value end
        conn, message, code = tls.connect(target.host, target.port, opts)
    else
        conn, message, code = net.tcp.connect(target.host, target.port, {timeout = limit})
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

    local query = parsed.query
    for _, extra in pairs({self.query or false, opts.query or false}) do
        if extra and next(extra) then
            local encoded = url.query.encode(extra)
            query = query and query ~= "" and query .. "&" .. encoded or encoded
        end
    end
    local target = parsed.path .. (query and "?" .. query or "")
    if query then
        local with = parsed.scheme .. "://" .. parsed.host .. target
        href = with
    end

    local h = headers.new()
    h:add("Host", parsed.host)
    h:add("User-Agent", USER_AGENT)
    h:add("Accept", "*/*")
    if decompress then h:add("Accept-Encoding", accept_encoding()) end
    merge_headers(h, self.headers, func, level)
    merge_headers(h, opts.headers, func, level)
    local body, content_type = body_of(opts, func, level)
    if content_type and not h["content-type"] then h:add("Content-Type", content_type) end
    if type(body) == "string" then
        if #body > 0 or method == "POST" or method == "PUT" or method == "PATCH" then
            h:set("Content-Length", #body)
        end
    elseif body then
        h:set("Transfer-Encoding", "chunked")
    end

    local deadline = time.monotonic() + timeout
    local host = parsed.hostname:gsub("^%[(.*)%]$", "%1")
    local port = parsed.port or (parsed.scheme == "https" and 443 or 80)
    local entry, message, code = connect(self, {scheme = parsed.scheme, host = host, port = port}, deadline,
                                         opts.tls or self.tls)
    if not entry then return nil, message, code end
    local function close() entry.conn:close() end

    local head = h1.request_head(method, target, h)
    local ok
    if type(body) == "string" and #body <= 65536 then
        ok, message, code = send(entry, head .. body, deadline)
    else
        ok, message, code = send(entry, head, deadline)
        if ok and type(body) == "string" then
            ok, message, code = send(entry, body, deadline)
        elseif ok and body then
            while ok do
                local piece = body()
                if piece == nil then
                    ok, message, code = send(entry, h1.last_chunk(), deadline)
                    break
                end
                if type(piece) ~= "string" then close() bad(func, "body: the source gave a non-string", level) end
                if #piece > 0 then ok, message, code = send(entry, h1.chunk(piece), deadline) end
            end
        end
    end
    if not ok then close() return nil, message, code end

    local reader = entry.reader
    local response
    while true do
        if method == "HEAD" then reader:skip_body() end
        local left = deadline - time.monotonic()
        if left <= 0 then close() return nil, "http.fetch: timed out", "timeout" end
        response, message, code = reader:head(left)
        if not response then
            close()
            if not message then return nil, "http.fetch: the server closed the connection", "closed" end
            return fail(func, message, code)
        end
        if response.status >= 200 or response.status == 101 then break end
        -- 1xx: an interim response; its (empty) body ends it.
        while reader:body(left) do end
    end

    local res = setmetatable({status = response.status, ok = response.status >= 200 and response.status < 300,
                              headers = response.headers, url = href, redirected = false, version = response.version,
                              reason = response.reason, _reader = reader, _received = 0, _max = max, _buffer = ""},
                             Response)
    res._timeout = function()
        local left = deadline - time.monotonic()
        return left > 0 and left or 0.001
    end
    res._release = function() close() end
    local encoding = decompress and (response.headers["content-encoding"] or ""):lower():match("^%s*(%S+)%s*$")
    local decoder = encoding and decoders()[encoding]
    if decoder then res._decoder = decoder.decompressor({max = max}) end
    if not reader.in_body then res:_finish(true) end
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
                               max_response_bytes = DEFAULTS.max_response_bytes, decompress = true}, Client)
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
