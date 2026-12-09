-- Sends HTTP requests: one call with the default client, or a client with
-- settings for many requests.
--
-- [`fetch`] sends a request with the default client, and [`new`] makes a
-- configured client. A response body is read at once, or as a stream. Errors
-- return `nil, message, code`, and a 4xx or 5xx status is a response, not an
-- error.
--
-- # Examples
--
-- ```lua no-run
-- local client = require("@std.http.client")
-- local res, err, code = client.fetch("https://api.github.com/repos/lua/lua")
-- if not res then print(err, code) return end
-- print(res.status, res:json().stargazers_count)
-- ```
--
-- # Topics
--
-- ## One request
-- - [`fetch`]
--
-- ## Clients and sockets
-- - [`new`]
-- - [`websocket`]

-- HTTP/1.1 over @std.net and @std.tls, through the parts in
-- src/std/http/internal/ (the wire: h1.lua over the native core). The
-- specification is internals/specs/std-http.md ("Client").

local gzip = require("@std.compress.gzip")
local zlib = require("@std.compress.zlib")
local encoding = require("@std.encoding")
local form = require("@std.http.internal.form")
local h1 = require("@std.http.internal.h1")
local headers = require("@std.http.internal.headers")
local multipart = require("@std.http.internal.multipart")
local options = require("@std.http.internal.options")
local json = require("@std.json")
local net = require("@std.net")
local time = require("@std.time")
local tls = require("@std.tls")
local url = require("@std.url")

--- The table of the client module: its functions, and the clients they make.
---
--- # Examples
---
--- ```lua no-run
--- local client = require("@std.http.client")
--- local api = client.new({base_url = "https://api.example.com", timeout = 10})
--- ```
---@class std.http.client_module
local M = {}

local USER_AGENT = "luna-http/1"
local DEFAULTS = { timeout = 30, connect_timeout = 10, max_response_bytes = 64 * 1024 * 1024 }
-- What the wire may send back: a response head and its fields.
local LIMITS = { head_bytes = 64 * 1024, fields = 200 }

local bad = options.bad

-- Content encodings ----------------------------------------------------------------

-- gzip always; brotli and zstd when the program loaded their modules
-- (internals/specs/std-http.md, decision 17): a client does not carry brotli's
-- 850 KB unless the program asked for it.
local function decoders()
  local list = { gzip = gzip, ["x-gzip"] = gzip, deflate = zlib }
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

--- A response: the status and the headers, and the body, read at once or streamed.
---
--- A response comes from [`fetch`]. A 4xx or 5xx status is a response too, so
--- check `ok` or `status`, not only for `nil`.
---
--- # Examples
---
--- ```lua no-run
--- # local client = require("@std.http.client")
--- local res = assert(client.fetch("https://example.com/"))
--- local status = res.status --> 200
--- local text = res:text() --> ...
--- ```
---@class std.http.response
---@field status integer the status code, such as 200
---@field ok boolean whether the status is 2xx
---@field headers std.http.headers the response headers
---@field url string the URL that answered (after redirects)
---@field redirected boolean whether the response came after a redirect
---@field version string the HTTP version, such as `"1.1"`
---@field reason string the reason phrase, such as `OK`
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
---@field package _last_event_id string?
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

--- Returns the body, as received and decoded from its `Content-Encoding`.
---
--- The body is read in full the first time, and kept after that. A streamed
--- response has no body to read at once: use [`read`] or [`lines`] for it.
---
--- # Examples
---
--- ```lua no-run
--- # local client = require("@std.http.client")
--- local res = assert(client.fetch("https://example.com/"))
--- local html = assert(res:body())
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the body cannot be read, for example
--- `too_long` past the client's `max_response_bytes`.
---@return string? body the body, as bytes
---@return string? message why it failed
---@return string? code a stable code, see Errors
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

--- Returns the body as UTF-8 text: a Latin-1 charset is converted.
---
--- # Examples
---
--- ```lua no-run
--- # local client = require("@std.http.client")
--- local res = assert(client.fetch("https://example.com/"))
--- local text = assert(res:text())
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the body cannot be read, as [`body`]
--- reports it.
---@return string? text the body as UTF-8 text
---@return string? message why it failed
---@return string? code a stable code, see Errors
function Response:text()
  local body, message, code = self:_load()
  if not body then return nil, message, code end
  local content_type = self.headers["content-type"] or ""
  local charset = (content_type:match("[Cc][Hh][Aa][Rr][Ss][Ee][Tt]=\"?([%w%-_]+)") or ""):lower()
  if charset == "iso-8859-1" or charset == "latin1" or charset == "latin-1" then return latin1(body) end
  return body
end

--- Returns the body decoded as JSON.
---
--- # Examples
---
--- ```lua no-run
--- # local client = require("@std.http.client")
--- local res = assert(client.fetch("https://api.github.com/repos/lua/lua"))
--- local stars = assert(res:json()).stargazers_count
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the body cannot be read, or when it is not
--- JSON.
---@return any value the decoded value
---@return string? message why it failed
---@return string? code a stable code, see Errors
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

--- Returns up to `n` bytes of a streamed body: what has arrived, waiting for at
--- least one byte.
---
--- It returns `nil` at the end of the body.
---
--- # Examples
---
--- ```lua no-run
--- # local client = require("@std.http.client")
--- local res = assert(client.fetch("https://example.com/big", {stream = true}))
--- local piece = res:read(4096)
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the body cannot be read.
---@param n integer the most bytes to return
---@return string? piece the bytes, or `nil` at the end of the body
---@return string? message why it failed
---@return string? code a stable code, see Errors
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

--- Returns an iterator over the pieces of a streamed body, as they arrive.
---
--- The iterator raises on an error, and it ends at the end of the body. In a
--- task, call it by hand: Lua 5.1 cannot wait inside a `for` iterator.
---
--- # Examples
---
--- ```lua no-run
--- # local client = require("@std.http.client")
--- local res = assert(client.fetch("https://example.com/big", {stream = true}))
--- for piece in res:chunks() do io.write(piece) end
--- ```
---@return fun(): string? next a function that returns the next piece, or `nil` at the end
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

--- Returns an iterator over the lines of a streamed body, without their `"\n"`
--- or `"\r\n"`.
---
--- The iterator raises on an error. In a task, call it by hand: Lua 5.1 cannot
--- wait inside a `for` iterator.
---
--- # Examples
---
--- ```lua no-run
--- # local client = require("@std.http.client")
--- local res = assert(client.fetch("https://example.com/log", {stream = true}))
--- for line in res:lines() do print(line) end
--- ```
---@return fun(): string? next a function that returns the next line, or `nil` at the end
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

-- The next line of a streamed body (without its end), within `max` bytes;
-- nil at the end of the body; or nil, message, code.
local function next_line(self, max)
  while true do
    local buffer = self._buffer
    local at = buffer:find("\n", 1, true)
    if at then
      self._buffer = buffer:sub(at + 1)
      return (buffer:sub(1, at - 1):gsub("\r$", ""))
    end
    if #buffer > max then return nil, ("http: an event larger than %d bytes"):format(max), "too_long" end
    local piece, message, code = next_piece(self)
    if not piece then
      if message then return nil, message, code end
      if buffer == "" then return nil end
      self._buffer = ""
      return buffer
    end
    self._buffer = buffer .. piece
  end
end

---The options of [`Response:event`].
---@class std.http.client.event_options
---@field max? integer the most bytes in one event; default 1048576 (1 MiB)

--- Returns the next server-sent event of a streamed `text/event-stream` response.
---
--- The event is `{event, data, id, retry}`: `event` is `"message"` unless the
--- stream names it, and `id` is the last one the stream set. It returns `nil`
--- at the end of the stream.
---
--- # Examples
---
--- ```lua no-run
--- # local client = require("@std.http.client")
--- local res = assert(client.fetch("https://example.com/events", {stream = true}))
--- local event = res:event()
--- while event do
---   print(event.event, event.data)
---   event = res:event()
--- end
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when an event cannot be read, such as
--- `too_long` for an event larger than `opts.max`.
---@param opts? std.http.client.event_options the most bytes in one event, 1 MiB by default
---@return {event: string, data: string, id: string?, retry: integer?}? event the next event, or `nil` at the end
---@return string? message why it failed
---@return string? code a stable code, see Errors
function Response:event(opts)
  check_open(self, "event")
  local max = opts and opts.max or 1024 * 1024
  local data, kind, retry, size = nil, nil, nil, 0
  while true do
    local line, message, code = next_line(self, max)
    if not line then
      if message then return nil, message, code end
      return nil
    end
    size = size + #line
    if size > max then return nil, ("http: an event larger than %d bytes"):format(max), "too_long" end
    if line == "" then
      if data then
        return {
          event = kind or "message",
          data = table.concat(data, "\n"),
          id = self._last_event_id,
          retry = retry,
        }
      end
      kind, retry, size = nil, nil, 0
    elseif line:sub(1, 1) ~= ":" then
      local name, value = line:match("^([^:]*):? ?(.*)$")
      if name == "data" then
        data = data or {}
        data[#data + 1] = value
      elseif name == "event" then
        kind = value
      elseif name == "id" then
        if not value:find("%z") then self._last_event_id = value end
      elseif name == "retry" then
        if value:match("^%d+$") then retry = tonumber(value) end
      end
    end
  end
end

--- Ends a streamed response before its end. The connection is not reused.
---
--- # Examples
---
--- ```lua no-run
--- # local client = require("@std.http.client")
--- local res = assert(client.fetch("https://example.com/events", {stream = true}))
--- res:close()
--- ```
function Response:close()
  if self._closed then return end
  self._closed = true
  self:_finish(false)
end

-- Requests --------------------------------------------------------------------------

--- A client with settings for every request: a base URL, headers, timeouts,
--- redirects, retries, cookies and a proxy.
---
--- # Examples
---
--- ```lua
--- local client = require("@std.http.client")
--- local api = client.new({base_url = "https://api.example.com", timeout = 10})
--- api:close()
--- ```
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
---@field package h2conns table<string, table>
---@field package http2 boolean|"h2c"
---@field package proxy table|string|false|nil
---@field package log table?
local Client = {}
Client.__index = Client

local FETCH = {
  method = true,
  headers = true,
  query = true,
  body = true,
  json = true,
  form = true,
  multipart = true,
  timeout = true,
  connect_timeout = true,
  stream = true,
  max_response_bytes = true,
  decompress = true,
  tls = true,
  redirects = true,
  retry = true,
  cookies = true,
  proxy = true,
}
local NEW = {
  base_url = true,
  headers = true,
  query = true,
  timeout = true,
  connect_timeout = true,
  max_response_bytes = true,
  decompress = true,
  tls = true,
  unix = true,
  redirects = true,
  retry = true,
  pool = true,
  cookies = true,
  proxy = true,
  log = true,
  http2 = true,
}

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
  if not ok then
    error(("bad argument to '%s' (%s)"):format(func, tostring(err):gsub("^.-%((.*)%)$", "%1")),
      level + 2)
  end
end

-- The request's body: the bytes (or a source of pieces) and its type.
local function body_of(opts, func, level)
  local given = 0
  for _, key in ipairs({ "body", "json", "form", "multipart" }) do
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

local IDEMPOTENT = { GET = true, HEAD = true, OPTIONS = true, PUT = true, DELETE = true, TRACE = true }
local REDIRECTS = { [301] = true, [302] = true, [303] = true, [307] = true, [308] = true }
local RETRY = { max = true, on = true, backoff = true, max_delay = true, methods = true }
local ERROR_CODES = {
  timeout = true,
  refused = true,
  reset = true,
  closed = true,
  not_found = true,
  unreachable = true,
  tls = true,
}

-- A retry policy from options: {max, on_status, on_code, backoff, max_delay, methods}.
local function retry_policy(given, func, level)
  if given == nil then return nil end
  if type(given) ~= "table" then bad(func, "retry: a table expected", level + 1) end
  options.check(given, RETRY, func .. " (retry)", level + 1)
  local policy = {
    max = given.max or 0,
    on_status = {},
    on_code = {},
    backoff = given.backoff or "exponential",
    max_delay = given.max_delay or 30,
  }
  if type(policy.max) ~= "number" or policy.max % 1 ~= 0 or policy.max < 0 then
    bad(func, "retry.max: a whole number of retries expected", level + 1)
  end
  for _, item in ipairs(given.on or { 502, 503, 504, "timeout", "refused" }) do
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

-- Proxies ---------------------------------------------------------------------------

local PROXY_SCHEMES = { http = true, socks5 = true, socks5h = true }

-- A proxy option checked: "env", false, or a parsed proxy URL.
local function check_proxy(value, func, level)
  if value == nil or value == "env" or value == false then return value end
  local parsed = type(value) == "string" and url.parse(value)
  if not parsed or not PROXY_SCHEMES[parsed.scheme] or not parsed.hostname then
    bad(func, "proxy: \"env\", false or an http, socks5 or socks5h URL expected", level + 1)
  end
  return parsed
end

local function getenv(upper)
  local value = os.getenv(upper) or os.getenv(upper:lower())
  if value == "" then return nil end
  return value
end

-- NO_PROXY: names (a suffix match, with or without a leading dot), IP
-- networks, or "*".
local function bypassed(host)
  local list = getenv("NO_PROXY")
  if not list then return false end
  local ip = net.ip(host)
  for entry in list:gmatch("[^,%s]+") do
    if entry == "*" then return true end
    local cidr = ip and (net.cidr(entry) or (net.ip(entry) and net.cidr(entry .. (entry:find(":") and "/128" or "/32"))))
    if cidr then
      if cidr:contains(ip --[[@as std.net.ip]]) then return true end
    else
      local name = entry:gsub("^%.", ""):lower()
      if host == name or host:sub(- #name - 1) == "." .. name then return true end
    end
  end
  return false
end

-- The proxy for a request (a parsed URL), or nil.
local function proxy_for(self, req)
  local setting = req.proxy
  if setting == nil then setting = self.proxy end
  if setting == false or self.unix then return nil end
  if setting ~= nil and setting ~= "env" then return setting end
  local value
  if req.scheme == "https" then
    value = getenv("HTTPS_PROXY")
  elseif not os.getenv("REQUEST_METHOD") then
    -- Under CGI, HTTP_PROXY can come from a request's Proxy header (httpoxy).
    value = getenv("HTTP_PROXY")
  end
  value = value or getenv("ALL_PROXY")
  if not value or bypassed(req.host:lower()) then return nil end
  -- "proxy:3128" is an http proxy; an unusable value is an error, never a
  -- direct connection (review: traffic meant for a proxy left directly).
  if not value:match("^%a[%w+.%-]*://") then value = "http://" .. value end
  local parsed = url.parse(value)
  if not parsed or not PROXY_SCHEMES[parsed.scheme] or not parsed.hostname then return false end
  return parsed
end

local function credentials(proxy)
  if proxy.username == "" then return nil end
  return url.decode(proxy.username), url.decode(proxy.password)
end

-- Through an HTTP proxy, the tunnel of a CONNECT: true, or nil, message, code.
local function http_tunnel(conn, req, proxy, deadline)
  local h = headers.new()
  local authority = (req.host:find(":", 1, true) and "[" .. req.host .. "]" or req.host) .. ":" .. req.port
  h:add("Host", authority)
  local user, password = credentials(proxy)
  if user then h:add("Proxy-Authorization", "Basic " .. encoding.base64.encode(user .. ":" .. password)) end
  local ok, message, code = conn:write(h1.request_head("CONNECT", authority, h),
    { timeout = math.max(0.001, deadline - time.monotonic()) })
  if not ok then return nil, message, code end
  local reader = h1.reader(conn, "response", LIMITS)
  reader:skip_body()
  local head
  head, message, code = reader:head(math.max(0.001, deadline - time.monotonic()))
  if not head then return nil, message or "http.fetch: the proxy closed the connection", code or "closed" end
  if head.status < 200 or head.status > 299 then
    return nil, ("http.fetch: the proxy refused the tunnel (%d %s)"):format(head.status, head.reason), "refused"
  end
  if reader:pending() then
    return nil, "http.fetch: the proxy sent bytes before the tunnel was open", "invalid"
  end
  return true
end

local SOCKS_ERRORS = { [2] = "permission", [3] = "unreachable", [4] = "unreachable", [5] = "refused" }

-- Through a SOCKS5 proxy (RFC 1928, RFC 1929): true, or nil, message, code.
local function socks_tunnel(conn, req, proxy, deadline)
  local function left() return { timeout = math.max(0.001, deadline - time.monotonic()) } end
  local function failed(message, code) return nil, "http.fetch: SOCKS5: " .. message, code end
  local user, password = credentials(proxy)
  local ok, message, code = conn:write(user and "\5\2\0\2" or "\5\1\0", left())
  if not ok then return nil, message, code end
  local reply
  reply, message, code = conn:read_exact(2, left())
  if not reply then return nil, message, code end
  if reply:byte(1) ~= 5 or (reply:byte(2) ~= 0 and reply:byte(2) ~= 2) then
    return failed("no acceptable authentication", "refused")
  end
  if reply:byte(2) == 2 then
    if not user or #user > 255 or #password > 255 then return failed("the proxy wants a password", "refused") end
    ok, message, code = conn:write("\1" .. string.char(#user) .. user .. string.char(#password) .. password, left())
    if not ok then return nil, message, code end
    reply, message, code = conn:read_exact(2, left())
    if not reply then return nil, message, code end
    if reply:byte(1) ~= 1 or reply:byte(2) ~= 0 then return failed("the user or password was refused", "refused") end
  end
  local address
  if proxy.scheme == "socks5h" and not net.ip(req.host) then
    if #req.host > 255 then return failed("the host name is too long", "invalid") end
    address = "\3" .. string.char(#req.host) .. req.host
  else
    local ip = net.ip(req.host)
    if not ip then
      local list, m, c = net.resolve(req.host, { timeout = left().timeout })
      if not list then return nil, m, c end
      -- One address goes to the proxy: an IPv4 one when there is one
      -- (a proxy may have no IPv6 route).
      ip = net.ip(list[1])
      for _, address in ipairs(list) do
        local candidate = net.ip(address)
        if candidate and candidate.version == 4 then
          ip = candidate
          break
        end
      end
    end
    address = (ip.version == 4 and "\1" or "\4") .. ip:bytes()
  end
  ok, message, code = conn:write("\5\1\0" .. address .. string.char(math.floor(req.port / 256), req.port % 256),
    left())
  if not ok then return nil, message, code end
  reply, message, code = conn:read_exact(4, left())
  if not reply then return nil, message, code end
  if reply:byte(1) ~= 5 then return failed("a malformed reply", "invalid") end
  if reply:byte(2) ~= 0 then
    return failed(("the proxy could not connect (reply %d)"):format(reply:byte(2)),
      SOCKS_ERRORS[reply:byte(2)] or "refused")
  end
  local kind, skip = reply:byte(4), nil
  if kind == 1 then
    skip = 4
  elseif kind == 4 then
    skip = 16
  elseif kind == 3 then
    local n = conn:read_exact(1, left())
    if not n then return failed("a malformed reply", "invalid") end
    skip = n:byte()
  else
    return failed("a malformed reply", "invalid")
  end
  reply, message, code = conn:read_exact(skip + 2, left())
  if not reply then return nil, message, code end
  return true
end

-- A new connection to the request's origin: {conn, reader}, or nil, message, code.
local function connect(self, req, deadline)
  local left = deadline - time.monotonic()
  if left <= 0 then return nil, "http.fetch: timed out", "timeout" end
  local limit = math.min(left, self.connect_timeout)
  local conn, message, code
  local proxy = req.via
  local function tls_opts()
    local opts = {
      timeout = math.min(math.max(0.001, deadline - time.monotonic()), self.connect_timeout),
      alpn = self.http2 ~= false and { "h2", "http/1.1" } or { "http/1.1" },
    }
    for key, value in pairs(req.tls or {}) do opts[key] = value end
    return opts
  end
  if self.unix then
    conn, message, code = net.unix.connect(self.unix, { timeout = limit })
  elseif proxy then
    conn, message, code = net.tcp.connect(proxy.hostname:gsub("^%[(.*)%]$", "%1"),
      proxy.port or (proxy.scheme == "http" and 80 or 1080), { timeout = limit })
    if conn and (proxy.scheme ~= "http" or req.scheme == "https") then
      local ok
      if proxy.scheme == "http" then
        ok, message, code = http_tunnel(conn, req, proxy, deadline)
      else
        ok, message, code = socks_tunnel(conn, req, proxy, deadline)
      end
      if not ok then
        conn:close()
        conn = nil
      elseif req.scheme == "https" then
        local opts = tls_opts()
        opts.hostname = opts.hostname or req.host
        local raw = conn
        conn, message, code = tls.wrap(raw, opts)
        if not conn then raw:close() end
      end
    end
  elseif req.scheme == "https" then
    conn, message, code = tls.connect(req.host, req.port, tls_opts())
  else
    conn, message, code = net.tcp.connect(req.host, req.port, { timeout = limit })
  end
  if not conn then return fail("fetch", message, code) end
  if (conn.alpn and conn:alpn() == "h2") or (self.http2 == "h2c" and req.scheme == "http" and not proxy) then
    local h2 = require("@std.http.internal.h2")
    return { conn = conn, h2 = h2.client(conn, LIMITS) }
  end
  return { conn = conn, reader = h1.reader(conn, "response", LIMITS) }
end

-- A request on an HTTP/2 connection: the response (its head), or nil,
-- message, code.
local function exchange_h2(self, req, entry, key, deadline)
  local h = req.headers
  local list = { ":method", req.method, ":scheme", req.scheme, ":authority", headers.first(h, "host") or req.host,
    ":path", req.target }
  local h2 = require("@std.http.internal.h2")
  for _, part in ipairs({ h2.flat(h, true) }) do
    for i = 1, #part, 2 do
      if part[i] ~= "host" then
        list[#list + 1] = part[i]
        list[#list + 1] = part[i + 1]
      end
    end
  end
  local body = req.body()
  if type(body) == "function" then
    -- (a body from a source is gathered: HTTP/2 sends it as one buffer)
    local pieces = {}
    while true do
      local piece = body()
      if piece == nil then break end
      pieces[#pieces + 1] = piece
    end
    body = table.concat(pieces)
  end
  if body == "" and req.method ~= "POST" and req.method ~= "PUT" and req.method ~= "PATCH" then body = nil end
  local client = entry.h2
  local response, reader, code = client:request(list, body, deadline)
  if not response then
    if client.dead or client.goaway then self.h2conns[key] = nil end
    return fail("fetch", reader, code)
  end
  local res = setmetatable({
    status = response.status,
    ok = response.status >= 200 and response.status < 300,
    headers = response.headers,
    url = req.href,
    redirected = false,
    version = "2",
    reason = "",
    _reader = reader,
    _received = 0,
    _max = req.max,
    _buffer = "",
  }, Response)
  res._timeout = function()
    local left = deadline - time.monotonic()
    return left > 0 and left or 0.001
  end
  local id = reader.stream.id
  res._release = function(reusable)
    if not reusable then client:cancel(id) end
  end
  local encoding = req.decompress and (response.headers["content-encoding"] or ""):lower():match("^%s*(%S+)%s*$")
  local decoder = encoding and decoders()[encoding]
  if decoder then res._decoder = decoder.decompressor({ max = req.max }) end
  if not reader.in_body or req.method == "HEAD" then res:_finish(true) end
  return res
end

-- Writes all of `data` before the deadline.
local function send(entry, data, deadline)
  local left = deadline - time.monotonic()
  if left <= 0 then return nil, "http.fetch: timed out", "timeout" end
  local ok, message, code = entry.conn:write(data, { timeout = left })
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
  local target = req.target
  if req.via and req.via.scheme == "http" and req.scheme == "http" then
    -- Through an HTTP proxy, an http URL goes in absolute form.
    local parsed = url.parse(req.href)
    target = parsed.scheme .. "://" .. parsed.host .. parsed.path .. (parsed.query and "?" .. parsed.query or "")
    local user, password = credentials(req.via)
    if user then
      h:set("Proxy-Authorization", "Basic " .. encoding.base64.encode(user .. ":" .. password))
    end
  else
    h:remove("Proxy-Authorization")
  end
  local head = h1.request_head(req.method, target, h)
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
-- The TLS options as a stable string: a pooled connection is reused only
-- by requests that would have made it the same way (review: one made with
-- `insecure`, or another client certificate, served the next request).
local function tls_key(opts)
  if not opts then return "" end
  local keys = {}
  for key in pairs(opts) do keys[#keys + 1] = tostring(key) end
  table.sort(keys)
  local parts = {}
  for _, key in ipairs(keys) do
    local value = opts[key]
    if type(value) == "table" then
      local items = {}
      for k, v in pairs(value) do items[#items + 1] = tostring(k) .. "=" .. tostring(v) end
      table.sort(items)
      value = "{" .. table.concat(items, ",") .. "}"
    end
    parts[#parts + 1] = key .. "=" .. tostring(value)
  end
  return table.concat(parts, ";")
end

local function exchange(self, req, deadline)
  req.via = proxy_for(self, req)
  if req.via == false then
    return nil, "http.fetch: the proxy in the environment is not an http, socks5 or socks5h URL", "invalid"
  end
  local key = (self.unix and "unix:" .. self.unix .. "|" or "") .. (req.via and req.via.href .. "|" or "")
    .. req.scheme .. "://" .. req.host .. ":" .. req.port .. (req.scheme == "https" and "|" .. tls_key(req.tls) or "")
  -- An HTTP/2 connection to the origin carries every request at once.
  -- While a connection that may become HTTP/2 is being made to the
  -- origin, the other requests wait for it instead of each making one.
  local async = package.loaded["@std.async"]
  local maybe_h2 = self.http2 ~= false and (req.scheme == "https" or self.http2 == "h2c")
  local pending = self.h2pending and self.h2pending[key]
  if pending and async then
    local left = deadline - time.monotonic()
    if left > 0 then async.timeout(left, function() pending:wait() end) end
  end
  local shared = self.h2conns[key]
  if shared and not shared.h2.dead and not shared.h2.goaway then
    return exchange_h2(self, req, shared, key, deadline)
  end
  self.h2conns[key] = nil
  for attempt = 1, 2 do
    local entry = take_idle(self, key)
    local reused = entry ~= nil
    local message, code
    if not entry then
      local mine
      if maybe_h2 and async and not (self.h2pending and self.h2pending[key]) then
        self.h2pending = self.h2pending or {}
        mine = async.event()
        self.h2pending[key] = mine
      end
      local ok
      ok, entry, message, code = pcall(connect, self, req, deadline)
      if mine then
        self.h2pending[key] = nil
        if ok and entry and entry.h2 then self.h2conns[key] = entry end
        mine:set()
      end
      if not ok then error(entry, 0) end
      if not entry then return nil, message, code end
      if entry.h2 then
        self.h2conns[key] = entry
        return exchange_h2(self, req, entry, key, deadline)
      end
    end
    local function close() entry.conn:close() end
    local ok
    ok, message, code = send_request(req, entry, deadline)
    -- (a write to a connection that the server closed can fail itself, as on Windows, where the reset has arrived
    -- already: no byte of an answer came either, though `reader.received` still says what the last response did)
    local not_sent = not ok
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
        while reader:body(left) do end -- 1xx: an interim response
      end
    end
    if response then
      local reader = entry.reader
      local res = setmetatable({
        status = response.status,
        ok = response.status >= 200 and response.status < 300,
        headers = response.headers,
        url = req.href,
        redirected = false,
        version = response.version,
        reason = response.reason,
        _reader = reader,
        _received = 0,
        _max = req.max,
        _buffer = "",
      }, Response)
      res._timeout = function()
        local left = deadline - time.monotonic()
        return left > 0 and left or 0.001
      end
      res._release = function(reusable)
        if reusable and not reader.upgraded and response.status ~= 101 and not reader:pending() then
          put_idle(self, key, entry)
        else
          close()
        end
      end
      local encoding = req.decompress
        and (response.headers["content-encoding"] or ""):lower():match("^%s*(%S+)%s*$")
      local decoder = encoding and decoders()[encoding]
      if decoder then res._decoder = decoder.decompressor({ max = req.max }) end
      if not reader.in_body then res:_finish(true) end
      return res
    end
    close()
    -- A reused connection the server had closed while it was idle: no
    -- byte of a response came, so the request goes again on a new
    -- connection, when sending it twice is safe (an idempotent method,
    -- or an Idempotency-Key: review, a POST was sent twice).
    local stale = reused and (not_sent or not entry.reader.received) and (code == "closed" or code == "reset")
    local safe = IDEMPOTENT[req.method] or req.headers["idempotency-key"] ~= nil
    if not (stale and safe and req.replayable and attempt == 1) then return fail("fetch", message, code) end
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

local SENSITIVE = { "Authorization", "Cookie", "Proxy-Authorization" }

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

-- A URL for a log: no credentials, the query's values hidden.
local function masked(href)
  local parsed = url.parse(href)
  if not parsed then return "?" end
  local query = parsed.query and parsed.query:gsub("[^&]+", function(item)
    local name = item:match("^([^=]*)=")
    return name and name .. "=…" or "…"
  end)
  return parsed.scheme .. "://" .. parsed.host .. parsed.path .. (query and "?" .. query or "")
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
  local proxy = check_proxy(opts.proxy, func, level)

  local query = parsed.query
  for _, extra in pairs({ self.query or false, opts.query or false }) do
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

  local req = {
    method = method,
    href = href,
    scheme = parsed.scheme,
    host = parsed.hostname:gsub("^%[(.*)%]$", "%1"),
    port = parsed.port or (parsed.scheme == "https" and 443 or 80),
    target = parsed.path .. (query and "?" .. query or ""),
    headers = h,
    body = body,
    replayable = replayable,
    max = max,
    decompress = decompress,
    retry = retry,
    tls = opts.tls or self.tls,
    proxy = proxy,
  }
  local deadline = time.monotonic() + timeout
  local started = time.monotonic()
  local logger = self.log
  local function logged(res, message, code)
    if logger then
      local fields = { method = method, url = masked(req.href), ms = math.floor((time.monotonic() - started) * 1000) }
      if res then
        fields.status = res.status
        logger.info("http request", fields)
      else
        fields.error = code
        local warn = logger.warn or logger.info
        warn("http request failed", fields)
      end
    end
    return res, message, code
  end
  local res, message, code
  local hops = 0
  while true do
    if jar and not own_cookie then
      local cookie = jar:header(req.href)
      if cookie then h:set("Cookie", cookie) else h:remove("Cookie") end
    end
    res, message, code = with_retries(self, req, deadline)
    if not res then return logged(nil, message, code) end
    if jar then
      local values = res.headers:all("set-cookie")
      if #values > 0 then
        if jar.set_all then
          jar:set_all(req.href, values)
        else
          for _, value in ipairs(values) do jar:set(req.href, value) end
        end
      end
    end
    local location = REDIRECTS[res.status] and res.headers.location
    if not location or redirects == 0 then break end
    local status = res.status
    if (status == 307 or status == 308) and not req.replayable then break end
    if hops == redirects then
      res:close()
      return logged(nil, ("http.fetch: more than %d redirects"):format(redirects), "redirects")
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
  if opts.stream then return logged(res) end
  local loaded
  loaded, message, code = res:_load()
  if not loaded then return logged(nil, message, code) end
  return logged(res)
end

---The options of one request, [`Client:fetch`] and [`fetch`].
---@class std.http.client.request_options
---@field method? string the HTTP method; default `"GET"`
---@field headers? table the headers of this request, added to the client's; default nil: none
---@field query? table the query fields added to the URL; default nil: none
---@field body? string|function|table the body: text, a function that returns pieces, or a reader with `read`; default nil: no body
---@field json? any a value encoded as JSON, with the content type `application/json`; default nil: none
---@field form? table fields encoded as `application/x-www-form-urlencoded`; default nil: none
---@field multipart? table the parts of a `multipart/form-data` body; default nil: none
---@field timeout? number seconds for the whole request; default: the client's, 30
---@field connect_timeout? number seconds to connect; default: the client's, 10
---@field stream? boolean returns the response before its body is read; default false
---@field max_response_bytes? integer|string the largest response body; default: the client's, 67108864 (64 MiB)
---@field decompress? boolean decodes compressed response bodies; default: the client's, true
---@field tls? table the options of [`@std.tls`]'s client for this request; default nil: the client's
---@field redirects? integer the redirects followed, 0 for none; default: the client's, 10
---@field retry? {max?: integer, on?: (integer|string)[], backoff?: "exponential"|"constant", max_delay?: number, methods?: string[]} the retries of this request: `max` retries (default 0), `on` status codes and error codes such as `timeout` (default 502, 503, 504, `timeout`, `refused`), `backoff` (default `"exponential"`), `max_delay` seconds between tries (default 30), and `methods` (default: the idempotent methods, or requests with an `idempotency-key`); default nil: no retries
---@field cookies? table a jar for this request, in place of the client's; default: the client's jar
---@field proxy? string|false the proxy of this request, as in [`new`]; default: the client's, `"env"`

--- Sends a request with this client's settings, and returns its response.
---
--- A 4xx or 5xx status is a response, not an error. The request uses the
--- client's `base_url`, `headers`, `query`, timeouts and cookie jar, and the
--- options here add to them or replace them.
---
--- # Examples
---
--- ```lua no-run
--- local client = require("@std.http.client")
--- local api = client.new({base_url = "https://api.example.com"})
--- local res, err, code = api:fetch("/v1/items", {query = {page = 2}})
--- if res then print(res.status) end
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `not_found`: the host name has no address.
--- - `refused`: nothing listens on the port.
--- - `timeout`: a timeout ran out.
--- - `reset`: the server closed the connection.
--- - `certificate`: the certificate is expired, untrusted, or names another host.
--- - `tls`: the TLS handshake failed for another reason.
--- - `too_long`: the response is larger than `max_response_bytes`.
--- - `invalid`: the URL or an option is not valid.
--- - `closed`: the connection closed before the response was complete.
---@param u string a URL, relative to `base_url` when the client has one
---@param opts? std.http.client.request_options the request: its method, body and headers, and the settings to change for it
---@return std.http.response? res the response
---@return string? message why it failed
---@return string? code a stable code, see Errors
function Client:fetch(u, opts)
  return fetch(self, u, opts, 2)
end

--- Closes the client's idle connections.
---
--- # Examples
---
--- ```lua
--- local client = require("@std.http.client")
--- local api = client.new({base_url = "https://api.example.com"})
--- api:close()
--- ```
function Client:close()
  for key, list in pairs(self.idle) do
    for _, entry in ipairs(list) do entry.conn:close() end
    self.idle[key] = nil
  end
  for key, entry in pairs(self.h2conns) do
    entry.h2:close()
    self.h2conns[key] = nil
  end
end

---The options of [`new`].
---@class std.http.client.new_options
---@field base_url? string the URL that relative URLs are added to; default nil: none
---@field headers? table the headers of every request; default nil: none
---@field query? table the query fields of every request; default nil: none
---@field timeout? number seconds for the whole request; default 30
---@field connect_timeout? number seconds to connect; default 10
---@field max_response_bytes? integer|string the largest response body; default 67108864 (64 MiB)
---@field decompress? boolean decodes compressed response bodies; default true
---@field tls? table the options of [`@std.tls`]'s client for every request; default nil: none
---@field unix? string the path of a Unix socket that every request goes to; default nil: TCP
---@field redirects? integer the redirects followed in one request, 0 for none; default 10
---@field retry? {max?: integer, on?: (integer|string)[], backoff?: "exponential"|"constant", max_delay?: number, methods?: string[]} the retries of a failed request: `max` retries (default 0), `on` status codes and error codes such as `timeout` (default 502, 503, 504, `timeout`, `refused`), `backoff` (default `"exponential"`), `max_delay` seconds between tries (default 30), and `methods` (default: the idempotent methods, or requests with an `idempotency-key`); default nil: no retries
---@field pool? {per_host?: integer, idle?: number} the connection pool: `per_host` open connections per origin (default 16), and `idle` seconds an idle connection stays (default 90)
---@field cookies? table a jar from [`@std.http.jar`] that keeps the cookies; default nil: no cookies are kept
---@field proxy? string|false `"env"` for the environment's proxy, `false` for none, or an `http`, `socks5` or `socks5h` URL; default `"env"`
---@field log? table a logger with an `info` function, such as `@std.log`'s, that gets one line per request; default nil: no logging
---@field http2? boolean|"h2c" `true` offers HTTP/2 over TLS, `false` allows HTTP/1.1 only, `"h2c"` also uses HTTP/2 over cleartext; default true

--- Returns a client with settings for every request.
---
--- The defaults are: `timeout` 30 seconds for the whole request,
--- `connect_timeout` 10 seconds, `max_response_bytes` 64 MiB, and `decompress`
--- on. `tls` takes the options of [`@std.tls`]'s client, and `unix` is a socket
--- path that every request goes to.
---
--- # Examples
---
--- ```lua
--- local github = client.new({base_url = "https://api.github.com", headers = {Accept = "application/vnd.github+json"}})
--- github:close()
--- ```
---
--- ```lua no-run
--- # local github = client.new({base_url = "https://api.github.com"})
--- local repo = assert(github:fetch("/repos/lua/lua")):json()
--- ```
---@param opts? std.http.client.new_options the settings: `base_url` is added to relative URLs
---@return std.http.client client the new client
function M.new(opts)
  opts = options.check(opts, NEW, "client.new")
  local self = setmetatable({
    timeout = DEFAULTS.timeout,
    connect_timeout = DEFAULTS.connect_timeout,
    max_response_bytes = DEFAULTS.max_response_bytes,
    decompress = true,
    redirects = 10,
    idle = {},
    per_host = 16,
    pool_idle = 90,
    h2conns = {},
    http2 = true,
  }, Client)
  if opts.http2 ~= nil then
    if opts.http2 ~= true and opts.http2 ~= false and opts.http2 ~= "h2c" then
      bad("client.new", "http2: true, false or \"h2c\" (HTTP/2 without TLS, by prior knowledge)")
    end
    self.http2 = opts.http2
  end
  if opts.redirects ~= nil then
    if type(opts.redirects) ~= "number" or opts.redirects % 1 ~= 0 or opts.redirects < 0 then
      bad("client.new", "redirects: a whole number expected")
    end
    self.redirects = opts.redirects
  end
  self.retry = retry_policy(opts.retry, "client.new", 1)
  self.cookies = check_jar(opts.cookies, "client.new", 1)
  self.proxy = check_proxy(opts.proxy, "client.new", 1)
  if opts.log ~= nil then
    if type(opts.log) ~= "table" or type(opts.log.info) ~= "function" then
      bad("client.new", "log: a logger expected (@std.log or log.named(\"http\"))")
    end
    self.log = opts.log
  end
  if opts.pool ~= nil then
    options.check(opts.pool, { per_host = true, idle = true }, "client.new (pool)")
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

---The options of [`websocket`].
---@class std.http.client.websocket_options
---@field protocols? string[] the subprotocols offered, in order; default nil: none
---@field headers? table the extra headers of the handshake; default nil: none
---@field origin? string the `Origin` header of the handshake; default nil: none
---@field compress? boolean offers permessage-deflate; default nil: not offered
---@field max? integer|string the largest message; default 1048576 (1 MiB)
---@field timeout? number seconds for the handshake; default 30
---@field tls? table the options of [`@std.tls`]'s client; default nil: none
---@field proxy? string|false `"env"` for the environment's proxy, `false` for none, or an `http`, `socks5` or `socks5h` URL; default `"env"`
---@field ping? number seconds between pings; default nil: no pings

--- Opens a WebSocket connection to a URL, and returns the connection.
---
--- The URL is `ws://`, `wss://`, or `http(s)://`. The connection has the
--- methods `send`, `receive`, `ping` and `close`, and the field `protocol`.
--- The options are `protocols` (offered in order), `headers`, `origin`,
--- `compress` (offers permessage-deflate), `max` (1 MiB for a message),
--- `timeout` (for the handshake, 30 seconds), `tls`, `proxy` and `ping` (in
--- seconds; off by default).
---
--- # Examples
---
--- ```lua no-run
--- local ws = assert(client.websocket("wss://example.com/chat", {protocols = {"chat.v1"}}))
--- ws:send("hi")
--- print(ws:receive({timeout = 5}))
--- ws:close()
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when the handshake fails, with the codes of
--- [`fetch`].
---@param u string the URL of the WebSocket
---@param opts? std.http.client.websocket_options the handshake's options
---@return std.http.websocket? ws the connection
---@return string? message why it failed
---@return string? code a stable code, see Errors
function M.websocket(u, opts)
  local func = "client.websocket"
  opts = options.check(opts, {
    protocols = true,
    headers = true,
    origin = true,
    compress = true,
    max = true,
    timeout = true,
    tls = true,
    proxy = true,
    ping = true,
  }, func)
  if type(u) ~= "string" then bad(func, "a URL expected") end
  local ws = require("@std.http.internal.ws")
  local parsed = url.parse(u)
  local schemes = { ws = "http", wss = "https", http = "http", https = "https" }
  if not parsed or not schemes[parsed.scheme] then bad(func, ("a ws or wss URL expected, got %q"):format(u)) end
  local scheme = schemes[parsed.scheme]
  local self = default or M.new()
  default = self
  local timeout = opts.timeout and options.seconds(opts.timeout, "timeout", func) or 30
  local deadline = time.monotonic() + timeout
  local req = {
    scheme = scheme,
    host = parsed.hostname:gsub("^%[(.*)%]$", "%1"),
    port = parsed.port or (scheme == "https" and 443 or 80),
    tls = opts.tls,
    proxy = check_proxy(opts.proxy, func, 1),
  }
  req.href = scheme .. "://" .. parsed.host .. parsed.path .. (parsed.query and "?" .. parsed.query or "")
  req.via = proxy_for(self, req)
  if req.via == false then return nil, "http.websocket: the proxy in the environment is unusable", "invalid" end
  if req.via and req.via.scheme == "http" and scheme == "http" then
    -- (an HTTP proxy forwards requests; a WebSocket needs a tunnel)
    req.via = nil
  end
  local entry, message, code = connect(self, req, deadline)
  if not entry then return nil, message, code end
  local key = encoding.base64.encode(require("@std.random").bytes(16))
  local h = headers.new()
  h:add("Host", parsed.host)
  h:add("Upgrade", "websocket")
  h:add("Connection", "Upgrade")
  h:add("Sec-WebSocket-Key", key)
  h:add("Sec-WebSocket-Version", "13")
  if opts.protocols then h:add("Sec-WebSocket-Protocol", table.concat(opts.protocols, ", ")) end
  if opts.compress then h:add("Sec-WebSocket-Extensions", "permessage-deflate") end
  if opts.origin then h:add("Origin", opts.origin) end
  merge_headers(h, opts.headers, func, 1)
  local conn = entry.conn
  local function failed(m, c)
    conn:close()
    return nil, "http.websocket: " .. m, c
  end
  local ok
  ok, message, code = conn:write(h1.request_head("GET", parsed.path .. (parsed.query and "?" .. parsed.query or ""), h),
    { timeout = math.max(0.001, deadline - time.monotonic()) })
  if not ok then return failed(tostring(message), code) end
  local reader = entry.reader
  local head
  head, message, code = reader:head(math.max(0.001, deadline - time.monotonic()))
  if not head then return failed(message or "the server closed the connection", code or "closed") end
  if head.status ~= 101 then return failed(("the server answered %d, not 101"):format(head.status), "refused") end
  local rh = head.headers
  if not ws.has_token(rh.upgrade, "websocket") or not ws.has_token(rh.connection, "upgrade") then
    return failed("not a WebSocket upgrade", "invalid")
  end
  if rh["sec-websocket-accept"] ~= ws.accept_key(key) then return failed("a wrong Sec-WebSocket-Accept", "invalid") end
  local protocol = rh["sec-websocket-protocol"]
  if protocol then
    local offered = false
    for _, p in ipairs(opts.protocols or {}) do if p == protocol then offered = true end end
    if not offered then return failed("the server chose a subprotocol not offered", "invalid") end
  end
  local agreed
  local params = ws.deflate_params(rh["sec-websocket-extensions"])
  if params then
    if not opts.compress or (params.client_max_window_bits and params.client_max_window_bits ~= "15") then
      return failed("an extension not offered", "invalid")
    end
    agreed = {
      own_takeover = params.client_no_context_takeover == nil,
      peer_takeover = params.server_no_context_takeover == nil,
    }
  elseif rh["sec-websocket-extensions"] then
    return failed("an extension not offered", "invalid")
  end
  local max = opts.max and options.size(opts.max, "max", func) or 1024 * 1024
  return ws.new(conn, reader:rest(), "client", { max = max, deflate = agreed, protocol = protocol, ping = opts.ping })
end

--- Sends a request with the default client, and returns its response.
---
--- A 4xx or 5xx is a response (`res.ok` is false), not an error. The options
--- are those of [`client:fetch`].
---
--- # Examples
---
--- ```lua no-run
--- local res, err, code = client.fetch("https://api.github.com/repos/lua/lua")
--- if not res then print(err, code) return end
--- print(res.status, res:json().stargazers_count)
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` with the codes of `Client:fetch`.
---@param u string the URL to request
---@param opts? std.http.client.request_options the request: its method, body and headers, and the settings to change for it
---@return std.http.response? res the response
---@return string? message why it failed
---@return string? code a stable code, see Errors
function M.fetch(u, opts)
  default = default or M.new()
  return fetch(default, u, opts, 2)
end

return M
