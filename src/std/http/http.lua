-- @std.http: what the client and the server share (internals/specs/std-http.md).
-- Each side is a module of its own, @std.http.client and @std.http.server
-- (src/std/http/<module>.lua), over the parts in src/std/http/internal/
-- (@std.http.internal.<part>, for @std code only) and the native core's
-- parts (src/std/http/{h1,h2}.c).

local HEADERS = require("@std.http.internal.headers")
local REGISTRY = require("@std.http.internal.status")

---@class std.http
local http = {}

local function bad(func, message, level)
  error(("bad argument to 'http.%s' (%s)"):format(func, message), (level or 1) + 2)
end

local function is_code(code)
  return type(code) == "number" and code % 1 == 0 and code >= 100 and code <= 599
end

-- A header's name is a token (RFC 9110 §5.1); a value never carries CR,
-- LF or NUL (response splitting).
local function check_header(name, value, func)
  if type(name) ~= "string" or not name:match("^[!#$%%&'*+%-.^_`|~%w]+$") then
    bad(func, ("header name %q is not a token"):format(tostring(name)), 3)
  end
  if type(value) ~= "string" or value:find("[\r\n%z]") then
    bad(func, ("header %s: a string without CR, LF or NUL expected"):format(name), 3)
  end
end

-- Status codes ----------------------------------------------------------------------

local TEXT = {}

---Status codes by name (IANA's registry: `http.status.not_found` is 404),
---and what to ask of a code.
---
---```lua no-run
---# local c, user ---@type std.http.context, table
---return c:status(http.status.created):json(user)
---```
---@class std.http.status
---@field [string] integer a code by its name (`created` is 201)
local status = {}

for _, entry in ipairs(REGISTRY) do
  status[entry[2]] = entry[1]
  TEXT[entry[1]] = entry[3]
end

---The registered reason phrase of `code` (`"Not Found"`), or `nil`.
---@param code integer
---@return string?
function status.text(code)
  return TEXT[code]
end

local function class(low, high, name)
  return function(code)
    if not is_code(code) then bad("status." .. name, "a status code expected, got " .. tostring(code)) end
    return code >= low and code <= high
  end
end

---1xx. @type fun(code: integer): boolean
status.is_informational = class(100, 199, "is_informational")
---2xx. @type fun(code: integer): boolean
status.is_success = class(200, 299, "is_success")
---3xx. @type fun(code: integer): boolean
status.is_redirect = class(300, 399, "is_redirect")
---4xx. @type fun(code: integer): boolean
status.is_client_error = class(400, 499, "is_client_error")
---5xx. @type fun(code: integer): boolean
status.is_server_error = class(500, 599, "is_server_error")

http.status = status

-- Errors ----------------------------------------------------------------------------

---An HTTP error: a value a handler returns (or raises), which `on_error`
---turns into a response.
---@class std.http.error_value
---@field status integer
---@field message string
---@field details any
---@field headers table<string, string>?
---@field cause any
local Error = {}
Error.__index = Error

function Error:__tostring()
  local text = TEXT[self.status]
  local head = text and ("%d %s"):format(self.status, text) or tostring(self.status)
  if self.message == text then return head end
  return head .. ": " .. self.message
end

local OPTIONS = { headers = true, cause = true, retry_after = true, allow = true }

local function new_error(code, message, details, opts, func)
  if message ~= nil and type(message) ~= "string" then bad(func, "message: a string expected", 2) end
  local err = setmetatable({
    status = code,
    message = message or TEXT[code] or ("Error " .. code),
    details = details,
  }, Error)
  if opts == nil then return err end
  if type(opts) ~= "table" then bad(func, "options: a table expected", 2) end
  for key in pairs(opts) do
    if not OPTIONS[key] then bad(func, ("unknown option '%s'"):format(tostring(key)), 2) end
  end
  local headers = {}
  if opts.headers ~= nil then
    if type(opts.headers) ~= "table" then bad(func, "headers: a table expected", 2) end
    for name, value in pairs(opts.headers) do
      check_header(name, value, func)
      headers[name] = value
    end
  end
  if opts.retry_after ~= nil then
    local after = opts.retry_after
    if code ~= 429 and code ~= 503 then bad(func, "retry_after: only for 429 and 503", 2) end
    if type(after) ~= "number" or after % 1 ~= 0 or after < 0 then
      bad(func, "retry_after: whole seconds expected", 2)
    end
    headers["Retry-After"] = tostring(after)
  end
  if opts.allow ~= nil then
    if type(opts.allow) ~= "table" then bad(func, "allow: a list of methods expected", 2) end
    for _, method in ipairs(opts.allow) do check_header("Allow", method, func) end
    headers.Allow = table.concat(opts.allow, ", ")
  end
  if next(headers) then err.headers = headers end
  err.cause = opts.cause
  return err
end

---HTTP errors by name, one function per 4xx and 5xx code:
---`http.error.<name>(message?, details?, opts?)` (`opts.headers`,
---`opts.cause`, `opts.retry_after` for 429 and 503, `opts.allow` for 405).
---
---```lua no-run
---# local app ---@type any
---# local users ---@type any
---app:get("/users/:id<int>", function(c)
---    local user = users[c:param_int("id")]
---    if not user then return http.error.not_found("no such user") end
---    return c:json(user)
---end)
---```
---@class std.http.error_options
---@field headers? table<string, string>
---@field cause? any
---@field retry_after? integer whole seconds, for 429 and 503
---@field allow? string[] the methods, for 405

---@class std.http.error
---@field bad_gateway fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field bad_request fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field conflict fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field content_too_large fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field expectation_failed fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field failed_dependency fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field forbidden fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field gateway_timeout fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field gone fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field http_version_not_supported fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field insufficient_storage fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field internal_server_error fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field length_required fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field locked fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field loop_detected fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field method_not_allowed fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field misdirected_request fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field network_authentication_required fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field not_acceptable fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field not_extended fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field not_found fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field not_implemented fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field payment_required fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field precondition_failed fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field precondition_required fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field proxy_authentication_required fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field range_not_satisfiable fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field request_header_fields_too_large fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field request_timeout fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field service_unavailable fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field too_early fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field too_many_requests fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field unauthorized fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field unavailable_for_legal_reasons fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field unprocessable_content fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field unsupported_media_type fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field upgrade_required fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field uri_too_long fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
---@field variant_also_negotiates fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
local errors = {}

for _, entry in ipairs(REGISTRY) do
  local code, name = entry[1], entry[2]
  if code >= 400 then
    errors[name] = function(message, details, opts)
      return new_error(code, message, details, opts, "error." .. name)
    end
  end
end

---An error of any 4xx or 5xx code.
---
---```lua
---return http.error.new(499, "client closed request")
---```
---@param code integer
---@param message? string
---@param details? any
---@param opts? std.http.error_options
---@return std.http.error_value
function errors.new(code, message, details, opts)
  if not is_code(code) or code < 400 then bad("error.new", "a 4xx or 5xx status code expected") end
  return new_error(code, message, details, opts, "error.new")
end

---Whether `value` is an HTTP error.
---@param value any
---@return boolean
function errors.is(value)
  return getmetatable(value) == Error
end

http.error = errors

-- Headers ---------------------------------------------------------------------------

---A headers value: case-insensitive names, repeated values kept apart.
---
---```lua
---local h = http.headers({Accept = "application/json"})
---h:add("Vary", "Accept")
---print(h.accept, h["vary"])
---```
---@param t? table<string, string|number|(string|number)[]>
---@return std.http.headers
function http.headers(t)
  return HEADERS.new(t)
end

return http
