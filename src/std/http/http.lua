-- HTTP clients and servers, and the parts they share: status codes, HTTP
-- errors and headers.
--
-- A program serves with [`@std.http.server`] and requests with
-- [`@std.http.client`]. A handler returns, or raises, an HTTP error value,
-- and the server turns it into a response. Functions that can fail return
-- `nil, message, code`.
--
-- # Examples
--
-- ```lua no-run
-- local http = require("@std.http")
-- print(http.status.not_found, http.status.text(404))
-- ```
--
-- # Topics
--
-- ## Status codes
-- - [`status`]
--
-- ## Errors
-- - [`error`]
--
-- ## Headers
-- - [`headers`]
--
-- ## Sides
-- - [`@std.http.server`]
-- - [`@std.http.client`]
-- - [`@std.http.middleware`]
-- - [`@std.http.acme`]

-- Each side is a module of its own, @std.http.client and @std.http.server
-- (src/std/http/<module>.lua), over the parts in src/std/http/internal/
-- (@std.http.internal.<part>, for @std code only) and the native core's parts
-- (src/std/http/{h1,h2}.c). The specification is internals/specs/std-http.md.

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

--- The status codes by name, from IANA's registry, and the checks of a code's class.
---
--- The names are the reason phrases in snake case: `http.status.not_found` is
--- 404. A status code is an integer from 100 to 599.
---
--- # Examples
---
--- ```lua
--- http.status.not_found --> 404
--- http.status.text(404) --> "Not Found"
--- http.status.is_client_error(404) --> true
--- ```
---
--- ```lua no-run
--- # local c, user ---@type std.http.context, table
--- return c:status(http.status.created):json(user)
--- ```
---@class std.http.status
---@field [string] integer a code by its name (`created` is 201)
local status = {}

for _, entry in ipairs(REGISTRY) do
  status[entry[2]] = entry[1]
  TEXT[entry[1]] = entry[3]
end

--- Returns the reason phrase of a status code, or `nil` for an unregistered one.
---
--- # Examples
---
--- ```lua
--- http.status.text(404) --> "Not Found"
--- http.status.text(299) --> nil
--- ```
---@param code integer the status code
---@return string? phrase the reason phrase, such as `Not Found`
function status.text(code)
  return TEXT[code]
end

local function class(low, high, name)
  return function(code)
    if not is_code(code) then bad("status." .. name, "a status code expected, got " .. tostring(code)) end
    return code >= low and code <= high
  end
end

--- Returns `true` if `code` is 100 to 199, an informational status.
---
--- # Examples
---
--- ```lua
--- http.status.is_informational(100) --> true
--- ```
---
--- # Raises
---
--- Raises if `code` is not an integer from 100 to 599.
---@type fun(code: integer): boolean
status.is_informational = class(100, 199, "is_informational")

--- Returns `true` if `code` is 200 to 299, a success.
---
--- # Examples
---
--- ```lua
--- http.status.is_success(204) --> true
--- ```
---
--- # Raises
---
--- Raises if `code` is not an integer from 100 to 599.
---@type fun(code: integer): boolean
status.is_success = class(200, 299, "is_success")

--- Returns `true` if `code` is 300 to 399, a redirect.
---
--- # Examples
---
--- ```lua
--- http.status.is_redirect(301) --> true
--- ```
---
--- # Raises
---
--- Raises if `code` is not an integer from 100 to 599.
---@type fun(code: integer): boolean
status.is_redirect = class(300, 399, "is_redirect")

--- Returns `true` if `code` is 400 to 499, a client error.
---
--- # Examples
---
--- ```lua
--- http.status.is_client_error(404) --> true
--- ```
---
--- # Raises
---
--- Raises if `code` is not an integer from 100 to 599.
---@type fun(code: integer): boolean
status.is_client_error = class(400, 499, "is_client_error")

--- Returns `true` if `code` is 500 to 599, a server error.
---
--- # Examples
---
--- ```lua
--- http.status.is_server_error(503) --> true
--- ```
---
--- # Raises
---
--- Raises if `code` is not an integer from 100 to 599.
---@type fun(code: integer): boolean
status.is_server_error = class(500, 599, "is_server_error")

--- The status codes by name, with the checks of their classes.
http.status = status

-- Errors ----------------------------------------------------------------------------

---An HTTP error: a value a handler returns (or raises), which `on_error`
---turns into a response.
---@class std.http.error_value
---@field status integer the status code of the error
---@field message string the message of the JSON error body, or the reason phrase
---@field details any the data of the JSON error body, under `details`
---@field headers table<string, string>? the headers to add to the response
---@field cause any the Lua error that caused this one, for logs
local Error = {}
Error.__index = Error

--- The error as text: the status, the reason, and the message.
---
--- The message follows the status after a colon, unless it is the reason itself.
---
--- # Examples
---
--- ```lua
--- tostring(http.error.not_found("no such user")) --> "404 Not Found: no such user"
--- tostring(http.error.not_found()) --> "404 Not Found"
--- ```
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

--- The options of the error functions: headers, a cause, a retry time and the
--- allowed methods.
---@class std.http.error_options
---@field headers? table<string, string> the headers to add to the response
---@field cause? any the Lua error that caused this one, for logs
---@field retry_after? integer whole seconds, for 429 and 503
---@field allow? string[] the methods, for 405

--- HTTP errors by name: one function for each 4xx and 5xx status code.
---
--- Each function is `http.error.<name>(message?, details?, opts?)`, and it
--- returns an error value: `http.error.not_found("no such user")` is a 404. The
--- options are `headers`, `cause`, `retry_after` (for 429 and 503) and `allow`
--- (for 405).
---
--- # Examples
---
--- ```lua
--- local err = http.error.not_found("no such user")
--- err.status --> 404
--- err.message --> "no such user"
--- ```
---
--- ```lua no-run
--- # local app ---@type any
--- # local users ---@type any
--- app:get("/users/:id<int>", function(c)
---     local user = users[c:param_int("id")]
---     if not user then return http.error.not_found("no such user") end
---     return c:json(user)
--- end)
--- ```
---@class std.http.error
--- Returns a 502 Bad Gateway error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.bad_gateway()
--- err.status --> 502
--- err.message --> "Bad Gateway"
--- ```
---@field bad_gateway fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 400 Bad Request error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.bad_request()
--- err.status --> 400
--- err.message --> "Bad Request"
--- ```
---@field bad_request fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 409 Conflict error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.conflict()
--- err.status --> 409
--- err.message --> "Conflict"
--- ```
---@field conflict fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 413 Content Too Large error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.content_too_large()
--- err.status --> 413
--- err.message --> "Content Too Large"
--- ```
---@field content_too_large fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 417 Expectation Failed error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.expectation_failed()
--- err.status --> 417
--- err.message --> "Expectation Failed"
--- ```
---@field expectation_failed fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 424 Failed Dependency error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.failed_dependency()
--- err.status --> 424
--- err.message --> "Failed Dependency"
--- ```
---@field failed_dependency fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 403 Forbidden error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.forbidden()
--- err.status --> 403
--- err.message --> "Forbidden"
--- ```
---@field forbidden fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 504 Gateway Timeout error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.gateway_timeout()
--- err.status --> 504
--- err.message --> "Gateway Timeout"
--- ```
---@field gateway_timeout fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 410 Gone error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.gone()
--- err.status --> 410
--- err.message --> "Gone"
--- ```
---@field gone fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 505 HTTP Version Not Supported error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.http_version_not_supported()
--- err.status --> 505
--- err.message --> "HTTP Version Not Supported"
--- ```
---@field http_version_not_supported fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 507 Insufficient Storage error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.insufficient_storage()
--- err.status --> 507
--- err.message --> "Insufficient Storage"
--- ```
---@field insufficient_storage fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 500 Internal Server Error error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.internal_server_error()
--- err.status --> 500
--- err.message --> "Internal Server Error"
--- ```
---@field internal_server_error fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 411 Length Required error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.length_required()
--- err.status --> 411
--- err.message --> "Length Required"
--- ```
---@field length_required fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 423 Locked error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.locked()
--- err.status --> 423
--- err.message --> "Locked"
--- ```
---@field locked fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 508 Loop Detected error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.loop_detected()
--- err.status --> 508
--- err.message --> "Loop Detected"
--- ```
---@field loop_detected fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 405 Method Not Allowed error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.method_not_allowed()
--- err.status --> 405
--- err.message --> "Method Not Allowed"
--- ```
---@field method_not_allowed fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 421 Misdirected Request error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.misdirected_request()
--- err.status --> 421
--- err.message --> "Misdirected Request"
--- ```
---@field misdirected_request fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 511 Network Authentication Required error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.network_authentication_required()
--- err.status --> 511
--- err.message --> "Network Authentication Required"
--- ```
---@field network_authentication_required fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 406 Not Acceptable error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.not_acceptable()
--- err.status --> 406
--- err.message --> "Not Acceptable"
--- ```
---@field not_acceptable fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 510 Not Extended error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.not_extended()
--- err.status --> 510
--- err.message --> "Not Extended"
--- ```
---@field not_extended fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 404 Not Found error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.not_found()
--- err.status --> 404
--- err.message --> "Not Found"
--- ```
---@field not_found fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 501 Not Implemented error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.not_implemented()
--- err.status --> 501
--- err.message --> "Not Implemented"
--- ```
---@field not_implemented fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 402 Payment Required error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.payment_required()
--- err.status --> 402
--- err.message --> "Payment Required"
--- ```
---@field payment_required fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 412 Precondition Failed error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.precondition_failed()
--- err.status --> 412
--- err.message --> "Precondition Failed"
--- ```
---@field precondition_failed fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 428 Precondition Required error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.precondition_required()
--- err.status --> 428
--- err.message --> "Precondition Required"
--- ```
---@field precondition_required fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 407 Proxy Authentication Required error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.proxy_authentication_required()
--- err.status --> 407
--- err.message --> "Proxy Authentication Required"
--- ```
---@field proxy_authentication_required fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 416 Range Not Satisfiable error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.range_not_satisfiable()
--- err.status --> 416
--- err.message --> "Range Not Satisfiable"
--- ```
---@field range_not_satisfiable fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 431 Request Header Fields Too Large error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.request_header_fields_too_large()
--- err.status --> 431
--- err.message --> "Request Header Fields Too Large"
--- ```
---@field request_header_fields_too_large fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 408 Request Timeout error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.request_timeout()
--- err.status --> 408
--- err.message --> "Request Timeout"
--- ```
---@field request_timeout fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 503 Service Unavailable error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.service_unavailable()
--- err.status --> 503
--- err.message --> "Service Unavailable"
--- ```
---@field service_unavailable fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 425 Too Early error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.too_early()
--- err.status --> 425
--- err.message --> "Too Early"
--- ```
---@field too_early fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 429 Too Many Requests error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.too_many_requests()
--- err.status --> 429
--- err.message --> "Too Many Requests"
--- ```
---@field too_many_requests fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 401 Unauthorized error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.unauthorized()
--- err.status --> 401
--- err.message --> "Unauthorized"
--- ```
---@field unauthorized fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 451 Unavailable For Legal Reasons error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.unavailable_for_legal_reasons()
--- err.status --> 451
--- err.message --> "Unavailable For Legal Reasons"
--- ```
---@field unavailable_for_legal_reasons fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 422 Unprocessable Content error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.unprocessable_content()
--- err.status --> 422
--- err.message --> "Unprocessable Content"
--- ```
---@field unprocessable_content fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 415 Unsupported Media Type error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.unsupported_media_type()
--- err.status --> 415
--- err.message --> "Unsupported Media Type"
--- ```
---@field unsupported_media_type fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 426 Upgrade Required error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.upgrade_required()
--- err.status --> 426
--- err.message --> "Upgrade Required"
--- ```
---@field upgrade_required fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 414 URI Too Long error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.uri_too_long()
--- err.status --> 414
--- err.message --> "URI Too Long"
--- ```
---@field uri_too_long fun(message?: string, details?: any, opts?: std.http.error_options): std.http.error_value
--- Returns a 506 Variant Also Negotiates error value.
---
--- # Examples
---
--- ```lua
--- local err = http.error.variant_also_negotiates()
--- err.status --> 506
--- err.message --> "Variant Also Negotiates"
--- ```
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

--- Returns an error value for any 4xx or 5xx status code.
---
--- Use it for a code that has no function of its own, such as 499.
---
--- # Examples
---
--- ```lua
--- local err = http.error.new(499, "client closed request")
--- err.status --> 499
--- ```
---
--- # Raises
---
--- Raises if `code` is not a 4xx or 5xx status code.
---@param code integer the status code, from 400 to 599
---@param message? string the message; the reason phrase when nil
---@param details? any the data of the JSON error body
---@param opts? std.http.error_options the headers, the cause and the other options
---@return std.http.error_value error the error value
function errors.new(code, message, details, opts)
  if not is_code(code) or code < 400 then bad("error.new", "a 4xx or 5xx status code expected") end
  return new_error(code, message, details, opts, "error.new")
end

--- Returns `true` if `value` is an HTTP error value.
---
--- # Examples
---
--- ```lua
--- http.error.is(http.error.not_found()) --> true
--- http.error.is("not found") --> false
--- ```
---@param value any the value to check
---@return boolean is_error whether `value` is an HTTP error value
function errors.is(value)
  return getmetatable(value) == Error
end

--- The HTTP errors by name, and the functions that make and check them.
http.error = errors

-- Headers ---------------------------------------------------------------------------

--- Returns a headers table, with case-insensitive names.
---
--- A name can repeat: its values are kept apart, and `add` appends one.
---
--- # Examples
---
--- ```lua
--- local h = http.headers({Accept = "application/json"})
--- h:add("Vary", "Accept")
--- h.accept --> "application/json"
--- h["vary"] --> "Accept"
--- ```
---@param t? table<string, string|number|(string|number)[]> the headers to start with: a name maps to a value or a list of values
---@return std.http.headers headers the headers table
function http.headers(t)
  return HEADERS.new(t)
end

return http
