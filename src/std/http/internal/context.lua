-- @std.http's context (internals/specs/std-http.md, "The context"): a new
-- table per request, with what the request carries and the builders of
-- the response, which is a value a handler returns. Internal: the server
-- makes contexts (@std.http.server).

local fs = require("@std.fs")
local http = require("@std.http")
local cookies = require("@std.http.internal.cookies")
local dates = require("@std.http.internal.dates")
local form = require("@std.http.internal.form")
local headers = require("@std.http.internal.headers")
local multipart = require("@std.http.internal.multipart")
local negotiate = require("@std.http.internal.negotiate")
local json = require("@std.json")
local mime = require("@std.mime")
local net = require("@std.net")
local template = require("@std.template")
local time = require("@std.time")
local url = require("@std.url")

local M = {}

local TEXT = http.status.text

---A response: what a handler returns.
---@class std.http.response_value
---@field status integer
---@field headers std.http.headers
---@field body string?
---@field stream (fun(write: fun(data: string): boolean?))?
---@field error any the error it answers, if any
local Response = {}
Response.__index = Response
M.Response = Response

---Whether `value` is a response.
function M.is_response(value)
  return getmetatable(value) == Response
end

---A request's context.
---@class std.http.context
---@field package request table the parsed head
---@field package _params table<string, string>
---@field package _status integer?
---@field package _headers std.http.headers
---@field package _info table the connection's (remote, port, secure, conn, settings)
---@field package _route table? the matched route
---@field package _domain table<string, string>? the host pattern's parameters
local Context = {}
Context.__index = Context
M.Context = Context

---A context for a request (its head from the wire) on `app`.
---@param app table
---@param request table
---@param conn_info table {remote = ip, port; secure; reader}
function M.new(app, request, conn_info)
  return setmetatable({
    app = app,
    request = request,
    locals = {},
    _params = {},
    _info = conn_info,
    _headers = headers.new(),
    _cleanup = {},
  }, Context)
end

-- The request ---------------------------------------------------------------------

---The method: `"GET"`, `"POST"`…
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:post("/", function(c) return c:text(c:method()) end)
--- app:test({method = "POST", path = "/"}).body_text --> "POST"
--- ```
---@return string
function Context:method()
  return self.request.method
end

---The path of a request target, without its query, its dot segments
---resolved ("/a/./b/../c" is "/a/c"; "." and ".." also when encoded), still
---percent-encoded; an absolute-form target ("http://host/path") gives its
---path. Nil when ".." would climb above the root, or the target is no path.
---@param target string
---@return string?
function M.normalize(target)
  if target == "*" then return "*" end
  local path = target:match("^[^?#]*")
  local rest = path:match("^[%a][%w+.%-]*://[^/]*(.*)$")
  if rest then path = rest ~= "" and rest or "/" end
  if path:sub(1, 1) ~= "/" then return nil end
  -- Repeated slashes merge (as nginx's merge_slashes): "//host/x" never
  -- reaches a Location as another host.
  if not path:find(".", 1, true) and not path:find("%", 1, true) and not path:find("//", 1, true) then return path end
  local out, dir = {}, false
  for raw in path:gmatch("[^/]+") do
    local seg = url.decode(raw)
    if seg == "." then
      dir = true
    elseif seg == ".." then
      if #out == 0 then return nil end
      out[#out] = nil
      dir = true
    else
      out[#out + 1] = raw
      dir = false
    end
  end
  local result = "/" .. table.concat(out, "/")
  if #out > 0 and (dir or path:sub(-1) == "/") then result = result .. "/" end
  return result
end

---The path, without the query (percent-encoded, its dot segments
---resolved).
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/docs/a", function(c) return c:text(c:path()) end)
--- app:test({method = "GET", path = "/docs/a?x=1"}).body_text --> "/docs/a"
--- ```
---@return string
function Context:path()
  local path = self._path
  if not path then
    path = self.request.path or M.normalize(self.request.target) or "/"
    self._path = path
  end
  return path
end

---The target as the client sent it: path and query.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/a", function(c) return c:text(c:original_url()) end)
--- app:test({method = "GET", path = "/a?x=1"}).body_text --> "/a?x=1"
--- ```
---@return string
function Context:original_url()
  return self.request.target
end

---"HTTP/1.1" or "HTTP/2".
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:text(c:protocol()) end)
--- app:test({method = "GET", path = "/"}).body_text --> "HTTP/1.1"
--- ```
---@return string
function Context:protocol()
  return "HTTP/" .. self.request.version
end

-- Whether the peer is a proxy the server was told to trust.
local function trusted_peer(self)
  local proxy = self._info.settings and self._info.settings.proxy
  if not proxy or not self._info.remote then return nil end
  local ip = net.ip(self._info.remote)
  if not ip then return nil end
  for _, cidr in ipairs(proxy.trusted) do
    if cidr:contains(ip) then return proxy end
  end
  return nil
end

-- (for mw.proxy: whether the peer is a proxy listen's `proxy` trusts)
Context._trusted_peer = trusted_peer

---"https" on TLS, or behind a trusted proxy that says so (X-Forwarded-Proto).
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:text(c:scheme()) end)
--- app:test({method = "GET", path = "/"}).body_text --> "http"
--- ```
---@return "http"|"https"
function Context:scheme()
  if self._info.secure then return "https" end
  if trusted_peer(self) then
    -- The rightmost value: the one the trusted proxy added.
    local proto = (self.request.headers["x-forwarded-proto"] or ""):lower():match("(%a+)%s*$")
    if proto == "https" then return "https" end
  end
  return "http"
end

---Whether the request came over TLS (or through a trusted proxy's https).
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:text(tostring(c:secure())) end)
--- app:test({method = "GET", path = "/"}).body_text --> "false"
--- ```
---@return boolean
function Context:secure()
  return self:scheme() == "https"
end

---The Host header (name and port), or "".
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:text(c:host()) end)
--- app:test({method = "GET", path = "/", headers = {host = "example.com:8080"}}).body_text --> "example.com:8080"
--- ```
---@return string
function Context:host()
  return self.request.headers.host or ""
end

---The host's name, without the port.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:text(c:hostname()) end)
--- app:test({method = "GET", path = "/", headers = {host = "example.com:8080"}}).body_text --> "example.com"
--- ```
---@return string
function Context:hostname()
  local host = self:host():lower()
  if host:sub(1, 1) == "[" then return host:match("^%[[^%]]*%]") or host end
  return (host:gsub(":%d*$", ""))
end

---The port the client asked for (from Host), or the listener's.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:text(tostring(c:port())) end)
--- app:test({method = "GET", path = "/", headers = {host = "example.com:8080"}}).body_text --> "8080"
--- ```
---@return integer?
function Context:port()
  local port = self:host():match(":(%d+)$")
  if port then return tonumber(port) end
  return self._info.secure and 443 or 80
end

---The scheme and host: "https://example.com".
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:text(c:base_url()) end)
--- app:test({method = "GET", path = "/", headers = {host = "example.com"}}).body_text --> "http://example.com"
--- ```
---@return string
function Context:base_url()
  return self:scheme() .. "://" .. self:host()
end

---The whole URL of the request.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/a", function(c) return c:text(c:full_url()) end)
--- app:test({method = "GET", path = "/a?x=1", headers = {host = "example.com"}}).body_text --> "http://example.com/a?x=1"
--- ```
---@return string
function Context:full_url()
  return self:base_url() .. self.request.target
end

---The host's labels before the last `offset` ones (2 by default: the
---domain and its TLD): {"tobi", "ferrets"} for tobi.ferrets.example.com.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:text(table.concat(c:subdomains(), ",")) end)
--- app:test({method = "GET", path = "/", headers = {host = "tobi.ferrets.example.com"}}).body_text --> "tobi,ferrets"
--- ```
---@param offset? integer
---@return string[]
function Context:subdomains(offset)
  offset = offset or 2
  local labels = {}
  local host = self:hostname()
  if net.ip((host:gsub("^%[(.*)%]$", "%1"))) then return labels end
  for label in host:gmatch("[^.]+") do labels[#labels + 1] = label end
  for _ = 1, math.min(offset, #labels) do labels[#labels] = nil end
  return labels
end

-- An address of X-Forwarded-For: an IP, also as "ip:port" or "[ipv6]:port"
-- (proxies that add the port); nil for anything else.
local function forwarded_ip(item)
  local ip = net.ip(item)
  if ip then return ip end
  local v6 = item:match("^%[([^%]]+)%]")
  if v6 then return net.ip(v6) end
  local v4 = item:match("^([%d.]+):%d+$")
  return v4 and net.ip(v4) or nil
end

-- The forwarded chain a trusted proxy reported (X-Forwarded-For), every
-- entry as written (trimmed), in order.
local function forwarded(self)
  local list = {}
  for _, value in ipairs(self.request.headers:all("x-forwarded-for")) do
    for item in value:gmatch("[^,]+") do
      local entry = item:match("^%s*(.-)%s*$")
      if entry ~= "" then list[#list + 1] = entry end
    end
  end
  return list
end

---The client's address: the peer's, unless the peer is a trusted proxy;
---then its header's, walked from the right past trusted addresses.
---Never a header taken as it is.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:text(tostring(c:ip())) end)
--- app:test({method = "GET", path = "/"}).body_text --> "127.0.0.1"
--- ```
---@return string
function Context:ip()
  local peer = self._info.remote or ""
  local proxy = trusted_peer(self)
  if not proxy then return peer end
  if proxy.header == "x-real-ip" then
    local ip = net.ip((self.request.headers["x-real-ip"] or ""):match("^%s*(.-)%s*$"))
    return ip and tostring(ip) or peer
  end
  -- From the right: past the trusted proxies, the first other entry is
  -- the client. One that does not parse is not skipped (review: skipping
  -- it gave the client's own left part); the peer is the answer then.
  local chain = forwarded(self)
  for i = #chain, 1, -1 do
    local ip = forwarded_ip(chain[i])
    if not ip then return peer end
    local inner = false
    for _, cidr in ipairs(proxy.trusted) do
      if cidr:contains(ip) then
        inner = true
        break
      end
    end
    if not inner then return tostring(ip) end
  end
  return chain[1] and tostring(forwarded_ip(chain[1])) or peer
end

---The forwarded chain, only from a trusted proxy (else empty).
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:text(tostring(#c:ips())) end)
--- app:test({method = "GET", path = "/"}).body_text --> "0"
--- ```
---@return string[]
function Context:ips()
  if not trusted_peer(self) then return {} end
  return forwarded(self)
end

---Whether the client is this machine (its address is a loopback one).
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:text(tostring(c:is_from_local())) end)
--- app:test({method = "GET", path = "/"}).body_text --> "true"
--- ```
---@return boolean
function Context:is_from_local()
  local ip = net.ip(self:ip())
  return ip ~= nil and ip:is_loopback()
end

---Whether the request says it is an XMLHttpRequest.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:text(tostring(c:xhr())) end)
--- app:test({method = "GET", path = "/", headers = {["x-requested-with"] = "XMLHttpRequest"}}).body_text --> "true"
--- ```
---@return boolean
function Context:xhr()
  return (self.request.headers["x-requested-with"] or ""):lower() == "xmlhttprequest"
end

---The User-Agent header, or "".
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:text(c:user_agent()) end)
--- app:test({method = "GET", path = "/", headers = {["user-agent"] = "curl/8"}}).body_text --> "curl/8"
--- ```
---@return string
function Context:user_agent()
  return self.request.headers["user-agent"] or ""
end

---The Referer header, or "".
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:text(c:referer()) end)
--- app:test({method = "GET", path = "/", headers = {referer = "https://example.com/"}}).body_text --> "https://example.com/"
--- ```
---@return string
function Context:referer()
  return self.request.headers.referer or ""
end

---The route that matched: {method, path, name} (nil before routing or for a 404).
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/users/:id", function(c) return c:text(c:route().path) end)
--- app:test({method = "GET", path = "/users/7"}).body_text --> "/users/:id"
--- ```
---@return {method: string, path: string, name: string?}?
function Context:route()
  local r = self._route
  if not r then return nil end
  return { method = r.method, path = r.path, name = r.name }
end

-- Typed values --------------------------------------------------------------------

local function raise_bad(what, name, expected)
  error(http.error.bad_request(("%s '%s': %s expected"):format(what, name, expected)), 0)
end

local PARSERS = {
  -- At most 15 digits: past 2^53 a number is no longer exact.
  int = function(v) return v:match("^%-?%d+$") and #v:gsub("^%-", "") <= 15 and tonumber(v) or nil end,
  float = function(v)
    local n = v:match("^%-?%d+%.?%d*$") and tonumber(v)
    if n and n == n and n ~= math.huge and n ~= -math.huge then return n end
    return nil
  end,
  bool = function(v)
    v = v:lower()
    if v == "true" or v == "1" or v == "on" or v == "yes" then return true end
    if v == "false" or v == "0" or v == "off" or v == "no" then return false end
    return nil
  end,
}
local EXPECTED = { int = "an integer", float = "a number", bool = "a boolean" }

---@return any
local function typed(what, kind, name, value, default)
  if value == nil or value == "" then return default end
  local parsed = PARSERS[kind](value)
  if parsed == nil then raise_bad(what, name, EXPECTED[kind]) end
  return parsed
end

---A route parameter (percent-decoded), or `default`.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/hello/:name", function(c) return c:text("hello " .. c:param("name")) end)
--- app:test({method = "GET", path = "/hello/ana"}).body_text --> "hello ana"
--- ```
---@param name string
---@param default? string
---@return string?
function Context:param(name, default)
  local value = self._params[name]
  if value == nil then return default end
  return value
end

---A route parameter as an integer (absent: `default`; malformed: a 400).
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/users/:id", function(c) return c:text(tostring(c:param_int("id") + 1)) end)
--- app:test({method = "GET", path = "/users/41"}).body_text --> "42"
--- ```
---@param name string
---@param default? integer
---@return integer?
function Context:param_int(name, default) return typed("param", "int", name, self._params[name], default) end

---As a number. @param name string @param default? number @return number?
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/area/:r", function(c) return c:text(tostring(c:param_float("r") * 2)) end)
--- app:test({method = "GET", path = "/area/1.5"}).body_text --> "3"
--- ```
function Context:param_float(name, default) return typed("param", "float", name, self._params[name], default) end

---As a boolean. @param name string @param default? boolean @return boolean?
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/flag/:on", function(c) return c:text(tostring(c:param_bool("on"))) end)
--- app:test({method = "GET", path = "/flag/yes"}).body_text --> "true"
--- ```
function Context:param_bool(name, default) return typed("param", "bool", name, self._params[name], default) end

---A domain parameter (`app:domain(":tenant.example.com")`).
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:domain(":tenant.example.com"):get("/", function(c) return c:text(c:domain_param("tenant")) end)
--- app:test({method = "GET", path = "/", headers = {host = "acme.example.com"}}).body_text --> "acme"
--- ```
---@param name string
---@return string?
function Context:domain_param(name)
  return self._domain and self._domain[name]
end

---Every query value: a string, or a list for a repeated name.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/tags", function(c) return c:text(table.concat(c:queries().tag, ",")) end)
--- app:test({method = "GET", path = "/tags?tag=a&tag=b"}).body_text --> "a,b"
--- ```
---@return table<string, string|string[]>
function Context:queries()
  local q = self._query
  if not q then
    local query = self.request.target:match("%?([^#]*)") or ""
    q = form.parse(query, { max_fields = 1000 }) or {}
    self._query = q
  end
  return q
end

local function first(value)
  if type(value) == "table" then return value[1] end
  return value
end

---A query value (the first of a repeated name), or `default`.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/search", function(c) return c:text(c:query("q", "nothing")) end)
--- app:test({method = "GET", path = "/search?q=lua"}).body_text --> "lua"
--- ```
---@param name string
---@param default? string
---@return string?
function Context:query(name, default)
  local value = first(self:queries()[name])
  if value == nil then return default end
  return value
end

---A query value as an integer (absent: `default`; malformed: a 400).
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/list", function(c) return c:text(tostring(c:query_int("page", 1))) end)
--- app:test({method = "GET", path = "/list?page=3"}).body_text --> "3"
--- ```
---@param name string
---@param default? integer
---@return integer?
function Context:query_int(name, default) return typed("query", "int", name, first(self:queries()[name]), default) end

---As a number. @param name string @param default? number @return number?
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/price", function(c) return c:text(tostring(c:query_float("max", 0.5))) end)
--- app:test({method = "GET", path = "/price?max=2.5"}).body_text --> "2.5"
--- ```
function Context:query_float(name, default) return typed("query", "float", name, first(self:queries()[name]), default) end

---As a boolean. @param name string @param default? boolean @return boolean?
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/debug", function(c) return c:text(tostring(c:query_bool("on", false))) end)
--- app:test({method = "GET", path = "/debug?on=true"}).body_text --> "true"
--- ```
function Context:query_bool(name, default) return typed("query", "bool", name, first(self:queries()[name]), default) end

---A request header (repeated values joined), or nil.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/who", function(c) return c:text(c:header("X-Name") or "nobody") end)
--- app:test({method = "GET", path = "/who", headers = {["x-name"] = "ana"}}).body_text --> "ana"
--- ```
---@param name string
---@return string?
function Context:header(name)
  return self.request.headers:get(name)
end

---The request's headers.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/agent", function(c) return c:text(c:headers()["user-agent"] or "none") end)
--- app:test({method = "GET", path = "/agent", headers = {["user-agent"] = "curl"}}).body_text --> "curl"
--- ```
---@return std.http.headers
function Context:headers()
  return self.request.headers
end

---The request's cookies.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:text(c:cookies().a .. c:cookies().b) end)
--- app:test({method = "GET", path = "/", headers = {cookie = "a=1; b=2"}}).body_text --> "12"
--- ```
---@return table<string, string>
function Context:cookies()
  local c = self._cookies
  if not c then
    c = cookies.parse(self.request.headers.cookie or "")
    self._cookies = c
  end
  return c
end

---A request cookie, or nil.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:text(c:cookie("session") or "none") end)
--- app:test({method = "GET", path = "/", headers = {cookie = "session=abc"}}).body_text --> "abc"
--- ```
---@param name string
---@return string?
function Context:cookie(name)
  return self:cookies()[name]
end

-- Negotiation ---------------------------------------------------------------------

---The offer the client prefers by Accept (`"json"`, `"html"`, a media
---type…), or nil.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:text(c:accepts("json", "html") or "none") end)
--- app:test({method = "GET", path = "/", headers = {accept = "text/html"}}).body_text --> "html"
--- ```
---@return string?
function Context:accepts(...)
  return negotiate.media(self.request.headers.accept, { ... })
end

---By Accept-Encoding. @return string?
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:text(c:accepts_encodings("br", "gzip") or "none") end)
--- app:test({method = "GET", path = "/", headers = {["accept-encoding"] = "gzip, deflate"}}).body_text --> "gzip"
--- ```
function Context:accepts_encodings(...) return negotiate.encoding(self.request.headers["accept-encoding"], { ... }) end

---By Accept-Language. @return string?
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:text(c:accepts_languages("es", "en") or "none") end)
--- app:test({method = "GET", path = "/", headers = {["accept-language"] = "es-ES,es;q=0.9"}}).body_text --> "es"
--- ```
function Context:accepts_languages(...) return negotiate.language(self.request.headers["accept-language"], { ... }) end

---By Accept-Charset. @return string?
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:text(c:accepts_charsets("utf-8") or "none") end)
--- app:test({method = "GET", path = "/", headers = {["accept-charset"] = "utf-8"}}).body_text --> "utf-8"
--- ```
function Context:accepts_charsets(...) return negotiate.charset(self.request.headers["accept-charset"], { ... }) end

---The request's media type (from Content-Type, lower case), or nil.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:post("/", function(c) return c:text(c:media_type() or "none") end)
--- app:test({method = "POST", path = "/", headers = {["content-type"] = "application/json; charset=utf-8"}, body = "{}"}).body_text --> "application/json"
--- ```
---@return string?
function Context:media_type()
  local t = mime.parse(self.request.headers["content-type"] or "")
  return t and (t.type .. "/" .. t.subtype):lower() or nil
end

---The request's charset (lower case), or nil.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:post("/", function(c) return c:text(c:charset() or "none") end)
--- app:test({method = "POST", path = "/", headers = {["content-type"] = "text/plain; charset=UTF-8"}, body = "x"}).body_text --> "utf-8"
--- ```
---@return string?
function Context:charset()
  local t = mime.parse(self.request.headers["content-type"] or "")
  return t and t.params and t.params.charset and t.params.charset:lower() or nil
end

---Whether the request's Content-Type is `kind` ("json", "form",
---"multipart", or a media type).
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:post("/", function(c) return c:text(tostring(c:is("json"))) end)
--- app:test({method = "POST", path = "/", json = {a = 1}}).body_text --> "true"
--- ```
---@param kind string
---@return boolean
function Context:is(kind)
  local want = negotiate.media_type(kind)
  local got = self:media_type()
  return want ~= nil and got == want
end

local FORMAT_ORDER = { "html", "json", "text", "xml" }

---One answer per type the client may accept: `{json = fn, html = fn,
---default = fn}`. With no type acceptable, `default`, or a 406.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:format({json = function() return c:json({ok = true}) end, text = function() return c:text("ok") end}) end)
--- app:test({method = "GET", path = "/", headers = {accept = "text/plain"}}).body_text --> "ok"
--- ```
---@param answers table<string, fun(): std.http.response_value>
function Context:format(answers)
  local offers, seen = {}, {}
  for _, kind in ipairs(FORMAT_ORDER) do
    if answers[kind] then
      offers[#offers + 1] = kind
      seen[kind] = true
    end
  end
  local rest = {}
  for kind in pairs(answers) do
    if not seen[kind] and kind ~= "default" then rest[#rest + 1] = kind end
  end
  table.sort(rest)
  for _, kind in ipairs(rest) do offers[#offers + 1] = kind end
  local chosen = negotiate.media(self.request.headers.accept, offers)
  if chosen then
    self:append_header("Vary", "Accept")
    return answers[chosen]()
  end
  if answers.default then return answers.default() end
  return http.error.not_acceptable()
end

-- The body ------------------------------------------------------------------------

local function body_limit(self)
  local limit = self._info.settings and self._info.settings.limits.body_bytes or self.app.body_limit
  if self._limit and self._limit < limit then limit = self._limit end
  return limit
end

-- The least rate a streamed body must arrive at (bytes per second), as
-- serve.lua holds a client that reads a file: the wait for a body that the
-- handler pulls piece by piece grows with what arrived.
local MIN_RATE = 8192

-- Starts reading the request's body (once per request) and returns `pull`,
-- a function that gives its next piece, or nil at its end, within the
-- limits, or raises an HTTP error (the same error again after a failure).
-- Nothing is read until the first pull: the body is pulled from the
-- connection (HTTP/1.1) or from the stream, whose window opens as the
-- pieces are taken (HTTP/2), so a slow handler holds the sender back.
--
-- With `streaming` the wait for the peer has a budget of the read timeout
-- plus the time a client at the least rate needs for what arrived, and only
-- the waiting counts, not the handler's own work between pulls; else one
-- deadline bounds the whole body (review: a fresh one per piece let a
-- client trickle a byte at a time for weeks).
local function body_puller(self, streaming)
  if self._body_read then error("http: the request's body was already read or is streamed", 0) end
  self._body_read = true
  local request, reader = self.request, self._info.reader
  local limit = body_limit(self)
  local length = request.content_length
  local function too_large()
    return http.error.content_too_large(("a body larger than %d bytes"):format(limit))
  end
  if length and length > limit then error(too_large(), 0) end
  local active = reader and reader.in_body
  local settings = self._info.settings
  local read_timeout = settings and settings.timeouts.read or 30
  local deadline = time.monotonic() + read_timeout
  local decoder = self._decoder
  local size, waited, ended = 0, 0, false
  local failure = nil
  local function fail(err)
    failure = err
    error(err, 0)
  end
  return function()
    if failure then error(failure, 0) end
    if ended or not active then return nil end
    if not self._continued and request.version == "1.1"
      and (request.headers.expect or ""):lower() == "100-continue" then
      self._continued = true
      local conn = self._info.conn
      if conn then conn:write("HTTP/1.1 100 Continue\r\n\r\n", { timeout = settings.timeouts.write }) end
    end
    while true do
      local left, started
      if streaming then
        left, started = read_timeout + size / MIN_RATE - waited, time.monotonic()
      else
        left = deadline - time.monotonic()
      end
      if left <= 0 then fail(http.error.request_timeout()) end
      local piece, message, code = reader:body(left)
      if started then waited = waited + (time.monotonic() - started) end
      if not piece then
        if message then
          if code == "timeout" then fail(http.error.request_timeout()) end
          fail(http.error.bad_request("the body could not be read: " .. tostring(message)))
        end
        ended = true
        if not decoder then return nil end
        piece, message, code = decoder:finish()
        decoder = nil
        if not piece then
          if code == "too_long" then fail(too_large()) end
          fail(http.error.bad_request("the body could not be decoded: " .. tostring(message)))
        end
        if piece == "" then return nil end
      elseif decoder then
        piece, message, code = decoder:write(piece)
        if not piece then
          if code == "too_long" then fail(too_large()) end
          fail(http.error.bad_request("the body could not be decoded: " .. tostring(message)))
        end
      end
      size = size + #piece
      if size > limit then fail(too_large()) end
      if piece ~= "" then return piece end
    end
  end
end

-- Gives each piece of the body to `take(piece)` as it arrives (within the
-- limits and one deadline), or raises an HTTP error; once per request.
local function each_piece(self, take)
  local pull = body_puller(self, false)
  local piece = pull()
  while piece do
    take(piece)
    piece = pull()
  end
end

-- The body's pieces (once): a list, or raises an HTTP error.
local function read_body(self)
  if self._body_pieces then return self._body_pieces end
  local pieces = {}
  each_piece(self, function(piece) pieces[#pieces + 1] = piece end)
  self._body_pieces = pieces
  return pieces
end

---The whole body (at most the body limit: a 413 past it).
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:post("/echo", function(c) return c:text(c:body()) end)
--- app:test({method = "POST", path = "/echo", body = "ping"}).body_text --> "ping"
--- ```
---@return string
function Context:body()
  local text = self._body_text
  if not text then
    text = table.concat(read_body(self))
    self._body_text = text
  end
  return text
end

---The body, piece by piece, read from the peer as the handler asks for it.
---See `c:body_reader()`.
---@class std.http.body_reader
---@field package _pull fun(): string? the next piece, or nil at the end
---@field package _rest string? what a `read` left of its last piece
---@field package _from integer where that rest starts
local BodyReader = {}
BodyReader.__index = BodyReader

---Returns up to `n` bytes of the body: what has arrived, waiting for at least
---one byte. It returns `nil` at the end of the body.
---
---A body that is too large, late or malformed raises the HTTP error that
---`c:body()` raises (413, 408, 400), so the application's `on_error` answers.
---
---# Examples
---
---```lua
---local server = require("@std.http.server")
---local app = server.app({stream_request_body = true})
---app:post("/count", function(c)
---  local body, n = c:body_reader(), 0
---  local piece = body:read(4)
---  while piece do
---    n = n + #piece
---    piece = body:read(4)
---  end
---  return c:text(tostring(n))
---end)
---app:test({method = "POST", path = "/count", body = "0123456789"}).body_text --> "10"
---```
---@param n? integer the most bytes to return; default 65536
---@return string? piece the bytes, or `nil` at the end of the body
function BodyReader:read(n)
  n = n or 65536
  if type(n) ~= "number" or n < 1 or n % 1 ~= 0 then
    error("bad argument #1 to 'read' (a positive whole number expected)", 2)
  end
  local rest = self._rest
  if not rest then
    rest = self._pull()
    if not rest then return nil end
    self._from = 1
  end
  local from = self._from
  if #rest - from < n then
    self._rest = nil
    return from == 1 and rest or rest:sub(from)
  end
  self._from = from + n
  self._rest = rest
  return rest:sub(from, from + n - 1)
end

---Returns an iterator over the pieces of the body, as they arrive.
---
---The iterator raises the HTTP error of `c:body()` when the body cannot be
---read, and it ends at the end of the body. In a task, call it by hand: Lua 5.1
---cannot wait inside a `for` iterator.
---
---# Examples
---
---```lua
---local server = require("@std.http.server")
---local app = server.app({stream_request_body = true})
---app:post("/upper", function(c)
---  local out = {}
---  local chunks = c:body_reader():chunks()
---  local piece = chunks()
---  while piece do
---    out[#out + 1] = piece:upper()
---    piece = chunks()
---  end
---  return c:text(table.concat(out))
---end)
---app:test({method = "POST", path = "/upper", body = "streamed"}).body_text --> "STREAMED"
---```
---@return fun(): string? next a function that returns the next piece, or `nil` at the end
function BodyReader:chunks()
  return function()
    local rest = self._rest
    if rest then
      self._rest = nil
      return self._from == 1 and rest or rest:sub(self._from)
    end
    return self._pull()
  end
end

---The request's body as a stream, for an application made with
---`stream_request_body = true`.
---
---Nothing is read before the handler asks: `read` and `chunks` take the body
---from the connection (or the HTTP/2 stream, whose window opens as the pieces
---are taken) while it arrives, so a body of any size never needs to be in memory.
---The limits hold as it streams: the body limit (413, also by `Content-Length`
---before anything is read, and `mw.body_limit`'s lower one), and a peer that
---sends below 8 KiB/s after the read timeout is a 408. `Expect: 100-continue` is
---answered at the first read. Once the body is streamed, `c:body()`, `c:form()`
---and `c:bind()` raise: a body is read once, whole or in pieces.
---
---# Examples
---
---```lua
---local http = require("@std.http")
---local server = require("@std.http.server")
---local app = server.app({stream_request_body = true})
---app:post("/upload", function(c)
---  local body = c:body_reader()
---  -- The first bytes decide; the rest of a refused upload is never read.
---  if body:read(4) ~= "PK\3\4" then return http.error.unsupported_media_type("a zip file expected") end
---  local size = 4
---  local piece = body:read()
---  while piece do
---    size = size + #piece
---    piece = body:read()
---  end
---  return c:text(tostring(size))
---end)
---app:test({method = "POST", path = "/upload", body = "PK\3\4 and more"}).body_text --> "13"
---app:test({method = "POST", path = "/upload", body = "not a zip"}).status --> 415
---```
---
---# Errors
---
---Raises if the application was not made with `stream_request_body = true`, or
---if the body was already read whole.
---@return std.http.body_reader reader the body, with `read(n)` and `chunks()`
function Context:body_reader()
  ---@diagnostic disable-next-line: invisible
  if not self.app.opts.stream_request_body then
    error("http: c:body_reader needs server.app({stream_request_body = true})", 2)
  end
  local reader = self._body_reader
  if not reader then
    reader = setmetatable({ _pull = body_puller(self, true), _from = 1 }, BodyReader)
    self._body_reader = reader
  end
  return reader
end

---The body decoded as JSON (a 400 if it is not JSON).
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:post("/add", function(c) local v = c:json_body() return c:text(tostring(v.a + v.b)) end)
--- app:test({method = "POST", path = "/add", json = {a = 1, b = 2}}).body_text --> "3"
--- ```
---@return any
function Context:json_body()
  local value, message = json.decode(self:body())
  if message then error(http.error.bad_request("the body is not JSON: " .. message), 0) end
  return value
end

-- The form's fields and files (once): urlencoded or multipart.
local function parse_form(self)
  if self._form then return self._form end
  if self:is("form") then
    local fields, message = form.parse(self:body())
    if not fields then error(http.error.content_too_large(message), 0) end
    self._form = { fields = fields, files = {} }
  elseif self:is("multipart") then
    local boundary = multipart.boundary(self.request.headers["content-type"])
    if not boundary then error(http.error.bad_request("multipart without a boundary"), 0) end
    local limits = self._info.settings and self._info.settings.limits or {}
    local parser = multipart.parser(boundary, {
      files = limits.multipart_files,
      file_bytes = limits.multipart_file_bytes,
    })
    self._cleanup[#self._cleanup + 1] = function() parser:cleanup() end
    -- The parts are parsed as they arrive: files past 1 MB go to disk and
    -- the body is never whole in memory (guarantee 2).
    local ok, message, code = true, nil, nil
    local function feed(piece)
      if ok then ok, message, code = parser:feed(piece) end
    end
    if self._body_pieces then
      for _, piece in ipairs(self._body_pieces) do feed(piece) end
    else
      each_piece(self, feed)
    end
    local result
    if ok ~= nil or message == nil then result, message, code = parser:finish() end
    if not result then
      if code == "too_long" then error(http.error.content_too_large(message), 0) end
      error(http.error.bad_request(message), 0)
    end
    self._form = { fields = result.fields, files = result.files }
  else
    error(http.error.bad_request("a form expected (urlencoded or multipart)"), 0)
  end
  return self._form
end

---The form's fields: urlencoded or multipart (a list for a repeated name).
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:post("/login", function(c) return c:text(c:form().user) end)
--- app:test({method = "POST", path = "/login", form = {user = "ana"}}).body_text --> "ana"
--- ```
---@return table<string, string|string[]>
function Context:form()
  return parse_form(self).fields
end

---An uploaded file of `field` (the first), or nil.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:post("/up", function(c) local f = c:form_file("doc") return c:text(f.filename .. ":" .. f:read()) end)
--- app:test({method = "POST", path = "/up", headers = {["content-type"] = "multipart/form-data; boundary=XX"}, body = '--XX\r\nContent-Disposition: form-data; name="doc"; filename="a.txt"\r\nContent-Type: text/plain\r\n\r\nhi\r\n--XX--\r\n'}).body_text --> "a.txt:hi"
--- ```
---@param field string
---@return std.http.file?
function Context:form_file(field)
  local list = parse_form(self).files[field]
  return list and list[1]
end

---Every file uploaded in `field`.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:post("/up", function(c) return c:text(tostring(#c:form_files("doc"))) end)
--- app:test({method = "POST", path = "/up", headers = {["content-type"] = "multipart/form-data; boundary=XX"}, body = '--XX\r\nContent-Disposition: form-data; name="doc"; filename="a.txt"\r\nContent-Type: text/plain\r\n\r\nhi\r\n--XX--\r\n'}).body_text --> "1"
--- ```
---@param field string
---@return std.http.file[]
function Context:form_files(field)
  return parse_form(self).files[field] or {}
end

-- Drops what a schema does not declare, at every depth (a field the
-- client added never reaches the application: no mass assignment; review:
-- nested tables kept theirs); a strict schema already refused it, one
-- with `rest` asked for it.
local function strip(schema, value)
  while schema and (schema.kind == "optional" or schema.kind == "nullable") do schema = schema.inner end
  if not schema or type(value) ~= "table" then return end
  if schema.kind == "table" and schema.fields then
    if not schema.opts.strict and not schema.opts.rest then
      for key in pairs(value) do
        if schema.fields[key] == nil then value[key] = nil end
      end
    end
    for key, sub in pairs(schema.fields) do strip(sub, value[key]) end
  elseif schema.kind == "list" and schema.item then
    for _, item in ipairs(value) do strip(schema.item, item) end
  end
end

local SOURCES = { body = true, query = true, params = true, header = true, cookie = true, form = true, all = true }

-- The table a source gives to bind.
local function source(self, from)
  if from == "query" then
    local t = {}
    for k, v in pairs(self:queries()) do t[k] = first(v) end
    return t
  elseif from == "params" then
    local t = {}
    for k, v in pairs(self._params) do t[k] = v end
    return t
  elseif from == "header" then
    local t = {}
    for name, value in self.request.headers:pairs() do t[name:lower():gsub("%-", "_")] = value end
    return t
  elseif from == "cookie" then
    return self:cookies()
  elseif from == "form" then
    return self:form()
  end
  -- the body, by its type
  if self:is("json") then
    local value = self:json_body()
    if type(value) ~= "table" then error(http.error.unprocessable_content("the body is not a JSON object"), 0) end
    return value
  end
  if self:is("form") or self:is("multipart") then return self:form() end
  if self:body() == "" then return {} end
  error(http.error.unsupported_media_type("JSON, urlencoded or multipart expected"), 0)
end

---The request validated by `schema` (@std.schema): the value, or a 422
---listing every error. `opts.from`: "body" (by Content-Type; the
---default), "query", "params", "header", "cookie", "form", or "all"
---(params, body, query, header, cookie: the first that has a key).
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- local schema = require("@std.schema")
--- local User = schema.table({name = schema.string({min = 1}), age = schema.integer()})
--- app:post("/users", function(c) local u = c:bind(User) return c:text(u.name .. ":" .. u.age) end)
--- app:test({method = "POST", path = "/users", json = {name = "ana", age = 30}}).body_text --> "ana:30"
--- ```
---@param s table a @std.schema schema
---@param opts? {from?: string}
---@return any
function Context:bind(s, opts)
  if type(s) ~= "table" or type(s.validate) ~= "function" then
    error("bad argument #1 to 'bind' (a @std.schema schema expected)", 2)
  end
  local from = opts and opts.from or "body"
  if not SOURCES[from] then error(("bad argument #2 to 'bind' (unknown source %q)"):format(tostring(from)), 2) end
  local input
  if from == "all" then
    input = {}
    for _, name in ipairs({ "cookie", "header", "query", "body", "params" }) do
      local ok, t = pcall(source, self, name)
      if ok and type(t) == "table" then
        for k, v in pairs(t) do input[k] = v end
      elseif not ok and http.error.is(t) and name == "body" then
        error(t, 0)
      end
    end
  else
    input = source(self, from)
  end
  local value, message, _, errors = s:validate(input)
  if value == nil and message then
    error(http.error.unprocessable_content(message, errors), 0)
  end
  strip(s, value)
  return value
end

-- Responses ------------------------------------------------------------------------

local function response(self, body, content_type)
  local h = self._headers
  if content_type and (h._n == 0 or not headers.has(h, "content-type")) then
    headers.append(h, "Content-Type", content_type)
  end
  return setmetatable({ status = self._status or 200, headers = h, body = body }, Response)
end
M.response = response

---Sets the status of the response built next, and returns the context
---(`c:status(201):json(user)`).
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:status(201):text("made") end)
--- app:test({method = "GET", path = "/"}).status --> 201
--- ```
---@param code integer
---@return std.http.context
function Context:status(code)
  if type(code) ~= "number" or code % 1 ~= 0 or code < 200 or code > 599 then
    -- (1xx are interim answers the server sends itself: a final 1xx
    -- would answer the next request too)
    error(("bad argument #1 to 'status' (a status code from 200 to 599 expected, got %s)"):format(tostring(code)), 2)
  end
  self._status = code
  return self
end

---Answers with text (`text/plain; charset=utf-8`).
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:text("hello") end)
--- app:test({method = "GET", path = "/"}).headers["content-type"] --> "text/plain; charset=utf-8"
--- ```
---@param s string
---@return std.http.response_value
function Context:text(s)
  if type(s) ~= "string" then error(("bad argument #1 to 'text' (string expected, got %s)"):format(type(s)), 2) end
  return response(self, s, "text/plain; charset=utf-8")
end

---Answers with HTML (`text/html; charset=utf-8`).
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:html("<h1>hi</h1>") end)
--- app:test({method = "GET", path = "/"}).headers["content-type"] --> "text/html; charset=utf-8"
--- ```
---@param s string
---@return std.http.response_value
function Context:html(s)
  if type(s) ~= "string" then error(("bad argument #1 to 'html' (string expected, got %s)"):format(type(s)), 2) end
  return response(self, s, "text/html; charset=utf-8")
end

---Answers with `value` encoded as JSON (`application/json; charset=utf-8`).
---
---```lua
---# local app = require("@std.http.server").app()
---# local http = require("@std.http")
---# local users = {[1] = {name = "Ana"}}
---app:get("/users/:id<int>", function(c)
---    local user = users[c:param_int("id")]
---    if not user then return http.error.not_found("no such user") end
---    return c:json(user)
---end)
---app:test({method = "GET", path = "/users/1"}):json().name --> "Ana"
---app:test({method = "GET", path = "/users/2"}).status --> 404
---```
---@param value any
---@return std.http.response_value
function Context:json(value)
  return response(self, json.encode(value), "application/json; charset=utf-8")
end

---Answers with bytes, of the type set before (`c:type`), or
---`application/octet-stream`.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:type("text/csv"):send("a,b") end)
--- app:test({method = "GET", path = "/"}).headers["content-type"] --> "text/csv; charset=utf-8"
--- ```
---@param data string
---@return std.http.response_value
function Context:send(data)
  if type(data) ~= "string" then error(("bad argument #1 to 'send' (string expected, got %s)"):format(type(data)), 2) end
  return response(self, data, "application/octet-stream")
end

---Answers with no body (204 unless a status was set).
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:delete("/x", function(c) return c:empty() end)
--- app:test({method = "DELETE", path = "/x"}).status --> 204
--- ```
---@return std.http.response_value
function Context:empty()
  local res = response(self, "")
  if not self._status then res.status = 204 end
  return res
end

---Sets a header of the response (replacing its values).
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:set_header("Cache-Control", "no-store"):text("ok") end)
--- app:test({method = "GET", path = "/"}).headers["cache-control"] --> "no-store"
--- ```
---@param name string
---@param value string|number
---@return std.http.context
function Context:set_header(name, value)
  self._headers:set(name, value)
  return self
end

---Adds a value to a header of the response.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:append_header("Vary", "Accept"):append_header("Vary", "Origin"):text("ok") end)
--- app:test({method = "GET", path = "/"}).headers["vary"] --> "Accept, Origin"
--- ```
---@param name string
---@param value string|number
---@return std.http.context
function Context:append_header(name, value)
  self._headers:add(name, value)
  return self
end

---Sets the response's Content-Type: a short name (`"json"`, `"html"`,
---`"text"`), an extension (`"csv"`) or a media type; text types get
---`charset=utf-8`.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:type("json"):send("{}") end)
--- app:test({method = "GET", path = "/"}).headers["content-type"] --> "application/json; charset=utf-8"
--- ```
---@param kind string
---@return std.http.context
function Context:type(kind)
  local t = negotiate.media_type(kind)
  if not t then error(("bad argument #1 to 'type' (unknown type %q)"):format(tostring(kind)), 2) end
  if t:match("^text/") or t == "application/json" or t == "application/xml" or t == "application/javascript" then
    t = t .. "; charset=utf-8"
  end
  self._headers:set("Content-Type", t)
  return self
end

---Adds names to Vary.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:vary("Accept-Language"):text("ok") end)
--- app:test({method = "GET", path = "/"}).headers["vary"] --> "Accept-Language"
--- ```
---@return std.http.context
function Context:vary(...)
  for _, name in ipairs({ ... }) do self._headers:add("Vary", name) end
  return self
end

---Sets Link from `{rel = url}` (sorted by rel).
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/p/2", function(c) return c:links({next = "/p/3"}):text("ok") end)
--- app:test({method = "GET", path = "/p/2"}).headers["link"] --> "</p/3>; rel=\"next\""
--- ```
---@param links table<string, string>
---@return std.http.context
function Context:links(links)
  local rels = {}
  for rel in pairs(links) do rels[#rels + 1] = rel end
  table.sort(rels)
  local parts = {}
  for _, rel in ipairs(rels) do parts[#parts + 1] = ("<%s>; rel=%q"):format(links[rel], rel) end
  self._headers:set("Link", table.concat(parts, ", "))
  return self
end

-- Content-Disposition with an ASCII name and, when it differs, the UTF-8
-- one (RFC 6266).
local function disposition(kind, name)
  local ascii = name:gsub("[\192-\253][\128-\191]*", "_"):gsub("[^%w%.%-_ ()]", "_")
  local value = ('%s; filename="%s"'):format(kind, ascii)
  if ascii ~= name then value = value .. "; filename*=UTF-8''" .. url.encode(name) end
  return value
end

---Marks the response as a download named `name` (Content-Disposition).
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:attachment("data.csv"):text("a,b") end)
--- app:test({method = "GET", path = "/"}).headers["content-disposition"] --> "attachment; filename=\"data.csv\""
--- ```
---@param name? string
---@return std.http.context
function Context:attachment(name)
  if name then
    self._headers:set("Content-Disposition", disposition("attachment", name))
    if not self._headers:get("Content-Type") then
      local t = mime.type(name)
      if t then self:type(t) end
    end
  else
    self._headers:set("Content-Disposition", "attachment")
  end
  return self
end

---Sets a cookie (Path=/ unless given). Options: `path`, `domain`,
---`expires`, `max_age`, `secure`, `http_only`, `same_site`, `partitioned`.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:set_cookie("session", "abc", {http_only = true}):text("ok") end)
--- app:test({method = "GET", path = "/"}).headers["set-cookie"] --> "session=abc; Path=/; HttpOnly"
--- ```
---@param name string
---@param value string
---@param opts? table
---@return std.http.context
function Context:set_cookie(name, value, opts)
  local o = { path = "/" }
  for k, v in pairs(opts or {}) do o[k] = v end
  self._headers:add("Set-Cookie", cookies.format(name, value, o))
  return self
end

---Asks the client to forget a cookie.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:clear_cookie("session"):text("bye") end)
--- app:test({method = "GET", path = "/"}).headers["set-cookie"] --> "session=; Path=/; Expires=Thu, 01 Jan 1970 00:00:00 GMT; Max-Age=0"
--- ```
---@param name string
---@param opts? {path?: string, domain?: string}
---@return std.http.context
function Context:clear_cookie(name, opts)
  local o = { path = opts and opts.path or "/", domain = opts and opts.domain, expires = 0, max_age = 0 }
  self._headers:add("Set-Cookie", cookies.format(name, "", o))
  return self
end

-- An entity tag matches one of a list (weak comparison).
local function etag_matches(list, etag)
  if not list or not etag then return false end
  if list:match("^%s*%*%s*$") then return true end
  local plain = etag:gsub("^W/", "")
  for tag in list:gmatch("[^,]+") do
    tag = tag:match("^%s*(.-)%s*$"):gsub("^W/", "")
    if tag == plain then return true end
  end
  return false
end

---Whether the client's cached copy is current: its If-None-Match matches
---the response's ETag, or (without one) its If-Modified-Since is not
---older than Last-Modified. Only for GET and HEAD.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) c:set_header("ETag", '"v1"') if c:fresh() then return c:status(304):empty() end return c:text("body") end)
--- app:test({method = "GET", path = "/", headers = {["if-none-match"] = '"v1"'}}).status --> 304
--- ```
---@return boolean
function Context:fresh()
  local method = self.request.method
  if method ~= "GET" and method ~= "HEAD" then return false end
  local req = self.request.headers
  local none_match = req["if-none-match"]
  if none_match then return etag_matches(none_match, self._headers:get("ETag")) end
  local since = req["if-modified-since"] and dates.parse(req["if-modified-since"])
  local modified = self._headers:get("Last-Modified") and dates.parse(self._headers:get("Last-Modified"))
  return since ~= nil and modified ~= nil and modified <= since
end

local MAX_RANGES = 16

---The ranges the client asks for in a body of `size` bytes: a list of
---`{first, last}` (0-based, inclusive), nil when it asks for none (or the
---Range cannot apply: then the whole body), or a 416 error.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) local r = c:range(100) return c:text(r and (r[1][1] .. "-" .. r[1][2]) or "all") end)
--- app:test({method = "GET", path = "/", headers = {range = "bytes=0-9"}}).body_text --> "0-9"
--- ```
---@param size integer
---@return {[1]: integer, [2]: integer}[]?
function Context:range(size)
  local header = self.request.headers.range
  if not header or (self.request.method ~= "GET" and self.request.method ~= "HEAD") then return nil end
  local if_range = self.request.headers["if-range"]
  if if_range then
    local etag, modified = self._headers:get("ETag"), self._headers:get("Last-Modified")
    if if_range:find('"', 1, true) then
      if not etag or etag:sub(1, 2) == "W/" or etag ~= if_range then return nil end
    elseif if_range ~= modified then
      return nil
    end
  end
  local spec = header:match("^%s*bytes%s*=%s*(.+)$")
  if not spec then return nil end
  local list, total = {}, 0
  for item in spec:gmatch("[^,]+") do
    if #list == MAX_RANGES then return nil end -- too many: the whole body
    local a, b = item:match("^%s*(%d*)%-(%d*)%s*$")
    if not a or (a == "" and b == "") then return nil end
    local first, last
    if a == "" then
      local n = tonumber(b)
      if n > 0 then first, last = math.max(0, size - n), size - 1 end -- "-0" asks for nothing
    else
      first = tonumber(a)
      last = b == "" and size - 1 or math.min(tonumber(b) or size - 1, size - 1)
      if b ~= "" and tonumber(b) < first then return nil end
    end
    if first and first < size then
      list[#list + 1] = { first, last }
      total = total + (last - first + 1)
    end
  end
  if #list == 0 then
    local err = http.error.range_not_satisfiable(nil, nil, { headers = { ["Content-Range"] = "bytes */" .. size } })
    error(err, 0)
  end
  -- Ranges that ask for more than the body (overlaps): the whole body.
  if total > size then return nil end
  return list
end

---Answers with a file: its type by extension, Last-Modified and a weak
---ETag, a 304 when the client's copy is current, ranges (206). A missing
---file is a 404.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- local fs = require("@std.fs")
--- local path = assert(fs.temp_file())
--- assert(fs.write(path, "file body"))
--- app:get("/f", function(c) return c:send_file(path) end)
--- app:test({method = "GET", path = "/f"}).body_text --> "file body"
--- ```
---@param path string
---@param opts? {type?: string, root?: string}
---@return std.http.response_value|std.http.error_value
function Context:send_file(path, opts)
  if type(path) ~= "string" then error("bad argument #1 to 'send_file' (a path expected)", 2) end
  if opts and opts.root then
    -- A path below `root` only (a parameter is not a safe path).
    if path:sub(1, 1) == "/" or path:find("%z") then return http.error.not_found() end
    for seg in path:gmatch("[^/]+") do
      if seg == ".." then return http.error.not_found() end
    end
    local root = fs.realpath(opts.root)
    local full = root and fs.realpath(opts.root .. "/" .. path)
    if not full or (full ~= root and full:sub(1, #root + 1) ~= root .. "/") then return http.error.not_found() end
    path = full
  end
  local info = fs.stat(path)
  if not info or info.type ~= "file" then return http.error.not_found() end
  local h = self._headers
  if not h:get("Content-Type") then
    local t = opts and opts.type or mime.type(path) or "application/octet-stream"
    if t:match("^text/") and not t:find("charset", 1, true) then t = t .. "; charset=utf-8" end
    h:set("Content-Type", t)
  end
  local mtime = math.floor(info.mtime)
  h:set("Last-Modified", dates.format(mtime))
  h:set("ETag", ('W/"%x-%x"'):format(info.size, mtime))
  h:set("Accept-Ranges", "bytes")
  if self:fresh() then
    h:remove("Content-Type")
    return setmetatable({ status = 304, headers = h, body = "" }, Response)
  end
  local ranges = self:range(info.size)
  local res = setmetatable({ status = self._status or 200, headers = h }, Response)
  if not ranges then
    res.file = { path = path, offset = 0, length = info.size }
    return res
  end
  res.status = 206
  if #ranges == 1 then
    local r = ranges[1]
    h:set("Content-Range", ("bytes %d-%d/%d"):format(r[1], r[2], info.size))
    res.file = { path = path, offset = r[1], length = r[2] - r[1] + 1 }
    return res
  end
  -- Several ranges: multipart/byteranges, sent from the file piece by
  -- piece (review: they were read into memory), with a random boundary.
  local boundary = "luna-" ..
    require("@std.random").bytes(12):gsub(".", function(b) return ("%02x"):format(b:byte()) end)
  local file_type = h:get("Content-Type")
  h:set("Content-Type", "multipart/byteranges; boundary=" .. boundary)
  local parts = {}
  for i, r in ipairs(ranges) do
    parts[#parts + 1] = (i > 1 and "\r\n" or "") ..
      ("--%s\r\nContent-Type: %s\r\nContent-Range: bytes %d-%d/%d\r\n\r\n"):format(
        boundary, file_type, r[1], r[2], info.size)
    parts[#parts + 1] = { path = path, offset = r[1], length = r[2] - r[1] + 1 }
  end
  parts[#parts + 1] = "\r\n--" .. boundary .. "--\r\n"
  res.parts = parts
  return res
end

---A file as a download named `name` (by default its own name).
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- local fs = require("@std.fs")
--- local path = assert(fs.temp_file())
--- assert(fs.write(path, "file body"))
--- app:get("/f", function(c) return c:download(path, "report.txt") end)
--- app:test({method = "GET", path = "/f"}).headers["content-disposition"] --> "attachment; filename=\"report.txt\""
--- ```
---@param path string
---@param name? string
---@return std.http.response_value|std.http.error_value
function Context:download(path, name)
  self:attachment(name or path:match("[^/]*$"))
  return self:send_file(path)
end

---Answers with what `fn(write)` writes, as it writes it (chunked).
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:stream(function(write) write("one,") write("two") end) end)
--- app:test({method = "GET", path = "/"}).body_text --> "one,two"
--- ```
---@param fn fun(write: fun(data: string): boolean?)
---@return std.http.response_value
function Context:stream(fn)
  if type(fn) ~= "function" then error("bad argument #1 to 'stream' (a function expected)", 2) end
  if not self._headers:get("Content-Type") then self._headers:set("Content-Type", "application/octet-stream") end
  return setmetatable({ status = self._status or 200, headers = self._headers, stream = fn }, Response)
end

-- One event in the text/event-stream format.
local function event_text(event)
  if type(event) == "string" then event = { data = event } end
  if type(event) ~= "table" then error("bad argument #1 to 'send' (a string or an event table expected)", 3) end
  local lines = {}
  local function field(name, value)
    if type(value) ~= "string" or value:find("[\r\n%z]") then
      error(("bad argument #1 to 'send' (%s: a single line expected)"):format(name), 4)
    end
    lines[#lines + 1] = name .. ": " .. value
  end
  if event.comment ~= nil then
    for line in (tostring(event.comment) .. "\n"):gmatch("([^\r\n]*)\r?\n") do lines[#lines + 1] = ": " .. line end
  end
  if event.event ~= nil then field("event", event.event) end
  if event.id ~= nil then field("id", tostring(event.id)) end
  if event.retry ~= nil then
    if type(event.retry) ~= "number" or event.retry % 1 ~= 0 or event.retry < 0 then
      error("bad argument #1 to 'send' (retry: whole milliseconds expected)", 3)
    end
    lines[#lines + 1] = ("retry: %d"):format(event.retry)
  end
  if event.data ~= nil then
    local data = event.data
    if type(data) ~= "string" then data = json.encode(data) end
    for line in (data .. "\n"):gmatch("([^\r\n]*)\r?\n") do lines[#lines + 1] = "data: " .. line end
  end
  if #lines == 0 then error("bad argument #1 to 'send' (an empty event)", 3) end
  return table.concat(lines, "\n") .. "\n\n"
end

---Answers with server-sent events: `fn(send)` sends each one, `send(e)`
---with a string (the data) or `{event, data, id, retry, comment}` (data
---may be a table: JSON), and returns false once the client left. With
---`opts.ping` (seconds), a comment keeps an idle stream open. The
---client's Last-Event-ID is `c:header("Last-Event-ID")`.
---
---```lua no-run
---# local app = require("@std.http.server").app()
---# local async = require("@std.async")
---app:get("/events", function(c)
---    return c:sse(function(send)
---        for i = 1, 10 do
---            if not send({event = "tick", id = i, data = {n = i}}) then break end
---            async.sleep(1)
---        end
---    end, {ping = 15})
---end)
---```
---@param fn fun(send: fun(event: string|table): boolean)
---@param opts? {ping?: number}
---@return std.http.response_value
function Context:sse(fn, opts)
  if type(fn) ~= "function" then error("bad argument #1 to 'sse' (a function expected)", 2) end
  local ping = opts and opts.ping
  if ping ~= nil and (type(ping) ~= "number" or ping <= 0) then
    error("bad argument #2 to 'sse' (ping: seconds expected)", 2)
  end
  local h = self._headers
  h:set("Content-Type", "text/event-stream")
  h:set("Cache-Control", "no-cache")
  h:set("X-Accel-Buffering", "no")
  return self:stream(function(write)
    local alive = true
    local function send(event)
      if not alive then return false end
      local ok = write(event_text(event))
      if not ok then alive = false end
      return ok == true
    end
    local pinger
    if ping then
      local async = require("@std.async")
      pinger = async.spawn(function()
        while alive do
          async.sleep(ping)
          if alive and not write(":\n\n") then alive = false end
        end
      end)
    end
    local ok, err = pcall(fn, send)
    alive = false
    if pinger and not pinger:done() then pinger:cancel() end
    if not ok then error(err, 0) end
  end)
end

---Answers with `element` encoded by @std.xml (which the program loads).
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- local xml = require("@std.xml")
--- app:get("/", function(c) return c:xml({tag = "a", attrs = {x = "1"}, "hi"}) end)
--- app:test({method = "GET", path = "/"}).body_text --> "<a x=\"1\">hi</a>"
--- ```
---@param element table
---@return std.http.response_value
function Context:xml(element)
  local xml = package.loaded["@std.xml"]
  if not xml then error("c:xml needs require(\"@std.xml\") in the program", 2) end
  return response(self, xml.encode(element), "application/xml; charset=utf-8")
end

-- A view name stays inside the views (no "..", not absolute).
local function safe_name(name)
  if type(name) ~= "string" or name:sub(1, 1) == "/" or name:find("%z") then return false end
  for seg in name:gmatch("[^/]+") do
    if seg == ".." then return false end
  end
  return true
end

-- The app's template family (compiled templates, cached).
local function views(app)
  local v = app._views
  if v then return v end
  ---@diagnostic disable-next-line: invisible
  local source = app.opts.views or "views"
  local loader
  if type(source) == "string" then
    local dir = source
    loader = function(name)
      if safe_name(name) then return fs.read(dir .. "/" .. name) end
      return nil, "a view name may not leave the views"
    end
  elseif type(source) == "table" and type(source.read) == "function" then
    loader = function(name)
      if safe_name(name) then return source:read(name) end
      return nil, "a view name may not leave the views"
    end
  else
    error("http: views: a directory or a file system (@std.embed) expected", 0)
  end
  v = { loader = loader, cache = {}, helpers = app.opts.helpers }
  app._views = v
  return v
end

---Renders a view (@std.template) with `data`, inside the app's layout if
---it has one: HTML.
---
--- # Examples
---
--- ```lua
--- local app = require("@std.http.server").app({views = {read = function(_, name) return "<p>hello <%= name %></p>" end}})
--- app:get("/", function(c) return c:render("page.lt", {name = "ana"}) end)
--- app:test({method = "GET", path = "/"}).body_text --> "<p>hello ana</p>"
--- ```
---@param name string
---@param data? table
---@return std.http.response_value
function Context:render(name, data)
  local v = views(self.app)
  local function compiled(file)
    local fn = v.cache[file]
    if not fn then
      local message
      fn, message = template.compile_file(file, { loader = v.loader, helpers = v.helpers })
      if not fn then error(("http: render %s: %s"):format(file, tostring(message)), 0) end
      v.cache[file] = fn
    end
    return fn
  end
  local html = compiled(name)(data or {})
  ---@diagnostic disable-next-line: invisible
  local layout = self.app.opts.layout
  if layout then
    local outer = {}
    for k, val in pairs(data or {}) do outer[k] = val end
    outer.content = html
    html = compiled(layout)(outer)
  end
  return response(self, html, "text/html; charset=utf-8")
end

local REDIRECTS = { [300] = true, [301] = true, [302] = true, [303] = true, [304] = true, [307] = true, [308] = true }

---@class std.http.redirect
---@field package c std.http.context
local Redirect = {}
Redirect.__index = Redirect

local function redirect_to(c, location, status)
  status = status or 303
  if not REDIRECTS[status] then error(("http: redirect: a 3xx status expected, got %s"):format(tostring(status)), 3) end
  c._headers:set("Location", location)
  return setmetatable({ status = status, headers = c._headers, body = "" }, Response)
end

---To a URL.
function Redirect:to(location, status) return redirect_to(self.c, location, status) end

---To a named route.
function Redirect:route(name, params, opts, status)
  return redirect_to(self.c, self.c.app:url_for(name, params, opts), status)
end

---To the Referer when it is of this origin, else to `fallback`.
function Redirect:back(fallback, status)
  local referer = self.c.request.headers.referer
  local base = self.c:base_url()
  if referer and (referer == base or referer:sub(1, #base + 1) == base .. "/") then
    local rest = referer:sub(#base + 1)
    if rest == "" then rest = "/" end
    -- "//evil.com" or "/\evil.com" would be another host to a browser.
    if not rest:match("^/[/\\]") then return redirect_to(self.c, rest, status) end
  end
  return redirect_to(self.c, fallback or "/", status)
end

---Keeps a message for the next request (needs the flash middleware).
function Redirect:with(key, value)
  local flash = self.c.locals._flash
  if not flash then error("http: redirect():with needs the flash middleware (mw.flash)", 2) end
  flash.out[key] = value
  return self
end

---Keeps the form's fields for the next request (needs mw.flash; never
---fields named like passwords, never files).
function Redirect:with_input()
  local flash = self.c.locals._flash
  if not flash then error("http: redirect():with_input needs the flash middleware (mw.flash)", 2) end
  local ok, fields = pcall(self.c.form, self.c)
  if ok then
    local kept = {}
    for k, v in pairs(fields) do
      if not tostring(k):lower():find("pass") and not tostring(k):lower():find("secret")
        and not tostring(k):lower():find("token") then
        kept[k] = v
      end
    end
    flash.input = kept
  end
  return self
end

---A redirect to `location` (303 unless `status`), or, without a
---location, a builder: `:to`, `:route`, `:back`, `:with`, `:with_input`.
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/old", function(c) return c:redirect("/new") end)
--- app:test({method = "GET", path = "/old"}).headers["location"] --> "/new"
--- ```
---@param location? string
---@param status? integer
function Context:redirect(location, status)
  if location ~= nil then return redirect_to(self, location, status) end
  return setmetatable({ c = self }, Redirect)
end

---A message the previous request kept (mw.flash), once.
---
--- # Examples
---
--- ```lua
--- # local server = require("@std.http.server")
--- local mw = require("@std.http.middleware")
--- local app = server.app()
--- app:use(mw.flash({secret = string.rep("k", 32)}))
--- app:post("/save", function(c) return c:redirect():with("notice", "saved"):with_input():to("/") end)
--- app:get("/", function(c) return c:text((c:flash("notice") or "none") .. "/" .. (c:old_input("name") or "none")) end)
--- local jar = require("@std.http.jar").new()
--- app:test({method = "POST", path = "/save", form = {name = "ana"}}, {cookies = jar}).status --> 303
--- app:test({method = "GET", path = "/"}, {cookies = jar}).body_text --> "saved/ana"
--- ```
---@param key string
function Context:flash(key)
  local flash = self.locals._flash
  if not flash then error("http: c:flash needs the flash middleware (mw.flash)", 2) end
  return flash.incoming[key]
end

---What the previous request's form had (mw.flash and with_input).
---
--- # Examples
---
--- ```lua
--- # local server = require("@std.http.server")
--- local mw = require("@std.http.middleware")
--- local app = server.app()
--- app:use(mw.flash({secret = string.rep("k", 32)}))
--- app:post("/save", function(c) return c:redirect():with("notice", "saved"):with_input():to("/") end)
--- app:get("/", function(c) return c:text((c:flash("notice") or "none") .. "/" .. (c:old_input("name") or "none")) end)
--- local jar = require("@std.http.jar").new()
--- app:test({method = "POST", path = "/save", form = {name = "ana"}}, {cookies = jar}).status --> 303
--- app:test({method = "GET", path = "/"}, {cookies = jar}).body_text --> "saved/ana"
--- ```
---@param name string
function Context:old_input(name)
  local flash = self.locals._flash
  if not flash then error("http: c:old_input needs the flash middleware (mw.flash)", 2) end
  return flash.old_input and flash.old_input[name]
end

---Sends 103 Early Hints with these Link values before the response
---(HTTP/1.1; nothing on HTTP/1.0).
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) c:early_hints({"</app.css>; rel=preload; as=style"}) return c:text("page") end)
--- app:test({method = "GET", path = "/"}).body_text --> "page"
--- ```
---@param links string[]
function Context:early_hints(links)
  local conn = self._info.conn
  if not conn or self.request.version ~= "1.1" then return self end
  local h = headers.new()
  for _, link in ipairs(links) do h:add("Link", link) end
  local lines = { "HTTP/1.1 103 Early Hints\r\n" }
  for name, value in h:pairs() do lines[#lines + 1] = name .. ": " .. value .. "\r\n" end
  lines[#lines + 1] = "\r\n"
  conn:write(table.concat(lines), { timeout = self._info.settings.timeouts.write })
  return self
end

---Closes the connection without answering (abuse).
---
--- # Examples
---
--- ```lua
--- # local app = require("@std.http.server").app()
--- app:get("/", function(c) return c:drop() end)
--- local ok = pcall(app.test, app, {method = "GET", path = "/"})
--- ok --> false
--- ```
function Context:drop()
  return setmetatable({ status = 0, headers = self._headers, drop = true }, Response)
end

-- For the server: an error's response.
function M.error_response(self, err)
  local h = headers.new()
  if err.headers then
    for name, value in pairs(err.headers) do h:set(name, value) end
  end
  local accepts_json = (self.request.headers.accept or ""):find("json", 1, true)
  local res
  if accepts_json then
    h:set("Content-Type", "application/json; charset=utf-8")
    res = setmetatable({
      status = err.status,
      headers = h,
      body = json.encode({ error = err.message, details = err.details }),
    }, Response)
  else
    h:set("Content-Type", "text/plain; charset=utf-8")
    res = setmetatable({ status = err.status, headers = h, body = err.message }, Response)
  end
  res.error = err
  return res
end

M.TEXT = TEXT

return M
