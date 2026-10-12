-- @std.http's context (docs/specs/std-http.md, "The context"): a new
-- table per request, with what the request carries and the builders of
-- the response, which is a value a handler returns. Internal: the server
-- makes contexts (@std.http.server).

local cookies = require("@std.http.internal.cookies")
local form = require("@std.http.internal.form")
local headers = require("@std.http.internal.headers")
local http = require("@std.http")
local json = require("@std.json")
local mime = require("@std.mime")
local multipart = require("@std.http.internal.multipart")
local negotiate = require("@std.http.internal.negotiate")
local net = require("@std.net")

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
---@field app table the application
---@field locals table this request's data, for the next handlers
---@field package request table the parsed head
---@field package _params table<string, string>
---@field package _status integer?
---@field package _headers std.http.headers
local Context = {}
Context.__index = Context
M.Context = Context

---A context for a request (its head from the wire) on `app`.
---@param app table
---@param request table
---@param conn_info table {remote = ip, port; secure; reader}
function M.new(app, request, conn_info)
    return setmetatable({app = app, request = request, locals = {}, _params = {}, _info = conn_info,
                         _headers = headers.new(), _cleanup = {}}, Context)
end

-- The request ---------------------------------------------------------------------

---The method: `"GET"`, `"POST"`…
---@return string
function Context:method()
    return self.request.method
end

---The path, without the query (as the client sent it, percent-encoded).
---@return string
function Context:path()
    local path = self._path
    if not path then
        path = self.request.target:match("^[^?#]*")
        self._path = path
    end
    return path
end

---The target as the client sent it: path and query.
---@return string
function Context:original_url()
    return self.request.target
end

---"HTTP/1.1" or "HTTP/2".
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

---"https" on TLS, or behind a trusted proxy that says so (X-Forwarded-Proto).
---@return "http"|"https"
function Context:scheme()
    if self._info.secure then return "https" end
    if trusted_peer(self) then
        local proto = (self.request.headers["x-forwarded-proto"] or ""):lower():match("^%s*(%a+)")
        if proto == "https" then return "https" end
    end
    return "http"
end

---Whether the request came over TLS (or through a trusted proxy's https).
---@return boolean
function Context:secure()
    return self:scheme() == "https"
end

---The Host header (name and port), or "".
---@return string
function Context:host()
    return self.request.headers.host or ""
end

---The host's name, without the port.
---@return string
function Context:hostname()
    local host = self:host():lower()
    if host:sub(1, 1) == "[" then return host:match("^%[[^%]]*%]") or host end
    return (host:gsub(":%d*$", ""))
end

---The port the client asked for (from Host), or the listener's.
---@return integer?
function Context:port()
    local port = self:host():match(":(%d+)$")
    if port then return tonumber(port) end
    return self._info.secure and 443 or 80
end

---The scheme and host: "https://example.com".
---@return string
function Context:base_url()
    return self:scheme() .. "://" .. self:host()
end

---The whole URL of the request.
---@return string
function Context:full_url()
    return self:base_url() .. self.request.target
end

---The host's labels before the last `offset` ones (2 by default: the
---domain and its TLD): {"tobi", "ferrets"} for tobi.ferrets.example.com.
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

-- The forwarded chain a trusted proxy reported (X-Forwarded-For), valid
-- addresses only.
local function forwarded(self)
    local list = {}
    for _, value in ipairs(self.request.headers:all("x-forwarded-for")) do
        for item in value:gmatch("[^,]+") do
            local address = item:match("^%s*(.-)%s*$")
            if net.ip(address) then list[#list + 1] = tostring(net.ip(address)) end
        end
    end
    return list
end

---The client's address: the peer's, unless the peer is a trusted proxy;
---then its header's, walked from the right past trusted addresses.
---Never a header taken as it is.
---@return string
function Context:ip()
    local peer = self._info.remote or ""
    local proxy = trusted_peer(self)
    if not proxy then return peer end
    if proxy.header == "x-real-ip" then
        local ip = net.ip((self.request.headers["x-real-ip"] or ""):match("^%s*(.-)%s*$"))
        return ip and tostring(ip) or peer
    end
    local chain = forwarded(self)
    for i = #chain, 1, -1 do
        local ip = net.ip(chain[i])
        local inner = false
        for _, cidr in ipairs(proxy.trusted) do
            if cidr:contains(ip) then inner = true break end
        end
        if not inner then return chain[i] end
    end
    return chain[1] or peer
end

---The forwarded chain, only from a trusted proxy (else empty).
---@return string[]
function Context:ips()
    if not trusted_peer(self) then return {} end
    return forwarded(self)
end

---Whether the client is this machine (its address is a loopback one).
---@return boolean
function Context:is_from_local()
    local ip = net.ip(self:ip())
    return ip ~= nil and ip:is_loopback()
end

---Whether the request says it is an XMLHttpRequest.
---@return boolean
function Context:xhr()
    return (self.request.headers["x-requested-with"] or ""):lower() == "xmlhttprequest"
end

---The User-Agent header, or "".
---@return string
function Context:user_agent()
    return self.request.headers["user-agent"] or ""
end

---The Referer header, or "".
---@return string
function Context:referer()
    return self.request.headers.referer or ""
end

---The route that matched: {method, path, name} (nil before routing or for a 404).
---@return {method: string, path: string, name: string?}?
function Context:route()
    local r = self._route
    if not r then return nil end
    return {method = r.method, path = r.path, name = r.name}
end

-- Typed values --------------------------------------------------------------------

local function raise_bad(what, name, expected)
    error(http.error.bad_request(("%s '%s': %s expected"):format(what, name, expected)), 0)
end

local PARSERS = {
    int = function(v) return v:match("^%-?%d+$") and tonumber(v) or nil end,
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
local EXPECTED = {int = "an integer", float = "a number", bool = "a boolean"}

local function typed(what, kind, name, value, default)
    if value == nil or value == "" then return default end
    local parsed = PARSERS[kind](value)
    if parsed == nil then raise_bad(what, name, EXPECTED[kind]) end
    return parsed
end

---A route parameter (percent-decoded), or `default`.
---@param name string
---@param default? string
---@return string?
function Context:param(name, default)
    local value = self._params[name]
    if value == nil then return default end
    return value
end

---A route parameter as an integer (absent: `default`; malformed: a 400).
---@param name string
---@param default? integer
---@return integer?
function Context:param_int(name, default) return typed("param", "int", name, self._params[name], default) end
---As a number. @param name string @param default? number @return number?
function Context:param_float(name, default) return typed("param", "float", name, self._params[name], default) end
---As a boolean. @param name string @param default? boolean @return boolean?
function Context:param_bool(name, default) return typed("param", "bool", name, self._params[name], default) end

---A domain parameter (`app:domain(":tenant.example.com")`).
---@param name string
---@return string?
function Context:domain_param(name)
    return self._domain and self._domain[name]
end

---Every query value: a string, or a list for a repeated name.
---@return table<string, string|string[]>
function Context:queries()
    local q = self._query
    if not q then
        local query = self.request.target:match("%?([^#]*)") or ""
        q = form.parse(query, {max_fields = 1000}) or {}
        self._query = q
    end
    return q
end

local function first(value)
    if type(value) == "table" then return value[1] end
    return value
end

---A query value (the first of a repeated name), or `default`.
---@param name string
---@param default? string
---@return string?
function Context:query(name, default)
    local value = first(self:queries()[name])
    if value == nil then return default end
    return value
end

---A query value as an integer (absent: `default`; malformed: a 400).
---@param name string
---@param default? integer
---@return integer?
function Context:query_int(name, default) return typed("query", "int", name, first(self:queries()[name]), default) end
---As a number. @param name string @param default? number @return number?
function Context:query_float(name, default) return typed("query", "float", name, first(self:queries()[name]), default) end
---As a boolean. @param name string @param default? boolean @return boolean?
function Context:query_bool(name, default) return typed("query", "bool", name, first(self:queries()[name]), default) end

---A request header (repeated values joined), or nil.
---@param name string
---@return string?
function Context:header(name)
    return self.request.headers:get(name)
end

---The request's headers.
---@return std.http.headers
function Context:headers()
    return self.request.headers
end

---The request's cookies.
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
---@param name string
---@return string?
function Context:cookie(name)
    return self:cookies()[name]
end

-- Negotiation ---------------------------------------------------------------------

---The offer the client prefers by Accept (`"json"`, `"html"`, a media
---type…), or nil.
---@return string?
function Context:accepts(...)
    return negotiate.media(self.request.headers.accept, {...})
end
---By Accept-Encoding. @return string?
function Context:accepts_encodings(...) return negotiate.encoding(self.request.headers["accept-encoding"], {...}) end
---By Accept-Language. @return string?
function Context:accepts_languages(...) return negotiate.language(self.request.headers["accept-language"], {...}) end
---By Accept-Charset. @return string?
function Context:accepts_charsets(...) return negotiate.charset(self.request.headers["accept-charset"], {...}) end

---The request's media type (from Content-Type, lower case), or nil.
---@return string?
function Context:media_type()
    local t = mime.parse(self.request.headers["content-type"] or "")
    return t and (t.type .. "/" .. t.subtype):lower() or nil
end

---The request's charset (lower case), or nil.
---@return string?
function Context:charset()
    local t = mime.parse(self.request.headers["content-type"] or "")
    return t and t.params and t.params.charset and t.params.charset:lower() or nil
end

---Whether the request's Content-Type is `kind` ("json", "form",
---"multipart", or a media type).
---@param kind string
---@return boolean
function Context:is(kind)
    local want = negotiate.media_type(kind)
    local got = self:media_type()
    return want ~= nil and got == want
end

local FORMAT_ORDER = {"html", "json", "text", "xml"}

---One answer per type the client may accept: `{json = fn, html = fn,
---default = fn}`. With no type acceptable, `default`, or a 406.
---@param answers table<string, fun(): std.http.response_value>
function Context:format(answers)
    local offers, seen = {}, {}
    for _, kind in ipairs(FORMAT_ORDER) do
        if answers[kind] then offers[#offers + 1] = kind seen[kind] = true end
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
    return self._info.settings and self._info.settings.limits.body_bytes or self.app.body_limit
end

-- Reads the body's pieces (once): a list, or raises an HTTP error.
local function read_body(self)
    if self._body_pieces then return self._body_pieces end
    local request, reader = self.request, self._info.reader
    local limit = body_limit(self)
    local length = request.content_length
    if length and length > limit then
        error(http.error.content_too_large(("a body larger than %d bytes"):format(limit)), 0)
    end
    local pieces, size = {}, 0
    if reader and reader.in_body then
        if not self._continued and (request.headers.expect or ""):lower() == "100-continue" then
            self._continued = true
            local conn = self._info.conn
            if conn then conn:write("HTTP/1.1 100 Continue\r\n\r\n", {timeout = self._info.settings.timeouts.write}) end
        end
        local timeout = self._info.settings and self._info.settings.timeouts.read or 30
        while true do
            local piece, message, code = reader:body(timeout)
            if not piece then
                if message then
                    if code == "timeout" then error(http.error.request_timeout(), 0) end
                    error(http.error.bad_request("the body could not be read: " .. tostring(message)), 0)
                end
                break
            end
            size = size + #piece
            if size > limit then
                error(http.error.content_too_large(("a body larger than %d bytes"):format(limit)), 0)
            end
            pieces[#pieces + 1] = piece
        end
    elseif self._test_body then
        pieces[1] = self._test_body
        if #self._test_body > limit then
            error(http.error.content_too_large(("a body larger than %d bytes"):format(limit)), 0)
        end
    end
    self._body_pieces = pieces
    return pieces
end

---The whole body (at most the body limit: a 413 past it).
---@return string
function Context:body()
    local text = self._body_text
    if not text then
        text = table.concat(read_body(self))
        self._body_text = text
    end
    return text
end

---The body decoded as JSON (a 400 if it is not JSON).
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
        self._form = {fields = fields, files = {}}
    elseif self:is("multipart") then
        local boundary = multipart.boundary(self.request.headers["content-type"])
        if not boundary then error(http.error.bad_request("multipart without a boundary"), 0) end
        local limits = self._info.settings and self._info.settings.limits or {}
        local parser = multipart.parser(boundary, {files = limits.multipart_files,
                                                   file_bytes = limits.multipart_file_bytes})
        self._cleanup[#self._cleanup + 1] = function() parser:cleanup() end
        local ok, message, code
        for _, piece in ipairs(read_body(self)) do
            ok, message, code = parser:feed(piece)
            if not ok then break end
        end
        local result
        if ok ~= nil or message == nil then result, message, code = parser:finish() end
        if not result then
            if code == "too_long" then error(http.error.content_too_large(message), 0) end
            error(http.error.bad_request(message), 0)
        end
        self._form = {fields = result.fields, files = result.files}
    else
        error(http.error.bad_request("a form expected (urlencoded or multipart)"), 0)
    end
    return self._form
end

---The form's fields: urlencoded or multipart (a list for a repeated name).
---@return table<string, string|string[]>
function Context:form()
    return parse_form(self).fields
end

---An uploaded file of `field` (the first), or nil.
---@param field string
---@return std.http.file?
function Context:form_file(field)
    local list = parse_form(self).files[field]
    return list and list[1]
end

---Every file uploaded in `field`.
---@param field string
---@return std.http.file[]
function Context:form_files(field)
    return parse_form(self).files[field] or {}
end

local SOURCES = {body = true, query = true, params = true, header = true, cookie = true, form = true, all = true}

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
        for _, name in ipairs({"cookie", "header", "query", "body", "params"}) do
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
    -- What the schema does not declare is dropped (a field the client
    -- added never reaches the application: no mass assignment); a strict
    -- schema already refused it, one with `rest` asked for it.
    if s.kind == "table" and s.fields and type(value) == "table" and not s.opts.strict and not s.opts.rest then
        for key in pairs(value) do
            if s.fields[key] == nil then value[key] = nil end
        end
    end
    return value
end

-- Responses ------------------------------------------------------------------------

local function response(self, body, content_type)
    local h = self._headers
    if content_type and not h:get("Content-Type") then h:set("Content-Type", content_type) end
    return setmetatable({status = self._status or 200, headers = h, body = body}, Response)
end
M.response = response

---Sets the status of the response built next, and returns the context
---(`c:status(201):json(user)`).
---@param code integer
---@return std.http.context
function Context:status(code)
    if type(code) ~= "number" or code % 1 ~= 0 or code < 100 or code > 599 then
        error(("bad argument #1 to 'status' (a status code expected, got %s)"):format(tostring(code)), 2)
    end
    self._status = code
    return self
end

---Answers with text (`text/plain; charset=utf-8`).
---@param s string
---@return std.http.response_value
function Context:text(s)
    if type(s) ~= "string" then error(("bad argument #1 to 'text' (string expected, got %s)"):format(type(s)), 2) end
    return response(self, s, "text/plain; charset=utf-8")
end

---Answers with HTML (`text/html; charset=utf-8`).
---@param s string
---@return std.http.response_value
function Context:html(s)
    if type(s) ~= "string" then error(("bad argument #1 to 'html' (string expected, got %s)"):format(type(s)), 2) end
    return response(self, s, "text/html; charset=utf-8")
end

---Answers with `value` encoded as JSON (`application/json; charset=utf-8`).
---
---```lua
---app:get("/users/:id<int>", function(c)
---    local user = users[c:param_int("id")]
---    if not user then return http.error.not_found("no such user") end
---    return c:json(user)
---end)
---```
---@param value any
---@return std.http.response_value
function Context:json(value)
    return response(self, json.encode(value), "application/json; charset=utf-8")
end

---Answers with bytes, of the type set before (`c:type`), or
---`application/octet-stream`.
---@param data string
---@return std.http.response_value
function Context:send(data)
    if type(data) ~= "string" then error(("bad argument #1 to 'send' (string expected, got %s)"):format(type(data)), 2) end
    return response(self, data, "application/octet-stream")
end

---Answers with no body (204 unless a status was set).
---@return std.http.response_value
function Context:empty()
    local res = response(self, "")
    if not self._status then res.status = 204 end
    return res
end

---Sets a header of the response (replacing its values).
---@param name string
---@param value string|number
---@return std.http.context
function Context:set_header(name, value)
    self._headers:set(name, value)
    return self
end

---Adds a value to a header of the response.
---@param name string
---@param value string|number
---@return std.http.context
function Context:append_header(name, value)
    self._headers:add(name, value)
    return self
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
        res = setmetatable({status = err.status, headers = h,
                            body = json.encode({error = err.message, details = err.details})}, Response)
    else
        h:set("Content-Type", "text/plain; charset=utf-8")
        res = setmetatable({status = err.status, headers = h, body = err.message}, Response)
    end
    res.error = err
    return res
end

M.TEXT = TEXT

return M
