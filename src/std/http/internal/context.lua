-- @std.http's context (docs/specs/std-http.md, "The context"): a new
-- table per request, with what the request carries and the builders of
-- the response, which is a value a handler returns. Internal: the server
-- makes contexts (@std.http.server).

local headers = require("@std.http.internal.headers")
local http = require("@std.http")
local json = require("@std.json")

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
                         _headers = headers.new()}, Context)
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
