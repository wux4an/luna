-- @std.http's headers values (docs/specs/std-http.md, "Headers values"):
-- case-insensitive, in the order given, repeated values kept apart.
-- Internal: the API is http.headers (@std.http).

---Headers of a request or a response: `h["content-type"]` and
---`h["Content-Type"]` are one; repeated values joined with `", "`
---(Set-Cookie: the first; `h:all` gives each).
---@class std.http.headers
---@field [string] string?
local Headers = {}
local methods = {}

-- Entries are three parallel lists: the name as given, its lower case,
-- the value. Requests carry a few dozen headers at most: a scan is cheaper
-- than keeping an index up to date.
-- Lower-case names of the names code uses most, made once.
local LOWER = {}
for _, name in ipairs({"Content-Type", "Content-Length", "Transfer-Encoding", "Connection", "Date", "Host",
                       "Set-Cookie", "Location", "Accept", "Accept-Encoding", "Content-Encoding", "Vary",
                       "Cache-Control", "ETag", "Last-Modified", "Authorization", "Cookie", "Allow",
                       "Retry-After", "Upgrade", "Expect"}) do
    LOWER[name] = name:lower()
    LOWER[name:lower()] = name:lower()
end

local function new()
    return setmetatable({_names = {}, _lower = {}, _values = {}, _n = 0}, Headers)
end

Headers.__index = function(self, key)
    local method = methods[key]
    if method then return method end
    if type(key) ~= "string" then return nil end
    return methods.get(self, key)
end

local function bad(func, message)
    error(("bad argument to 'headers:%s' (%s)"):format(func, message), 4)
end

local function check(name, value, func)
    if type(name) ~= "string" or not name:match("^[!#$%%&'*+%-.^_`|~%w]+$") then
        bad(func, ("header name %q is not a token"):format(tostring(name)))
    end
    if type(value) == "number" then value = tostring(value) end
    if type(value) ~= "string" then bad(func, ("header %s: a string expected, got %s"):format(name, type(value))) end
    if value:find("[\r\n%z]") then bad(func, ("header %s: a string without CR, LF or NUL expected"):format(name)) end
    return value
end

local function append(self, name, value)
    local n = self._n + 1
    self._n = n
    self._names[n], self._lower[n], self._values[n] = name, LOWER[name] or name:lower(), value
end

---The value of `name`, repeated values joined with `", "` (Set-Cookie:
---the first), or `nil`.
---@param name string
---@return string?
function methods.get(self, name)
    local lower, found = LOWER[name] or name:lower(), nil
    for i = 1, self._n do
        if self._lower[i] == lower then
            if lower == "set-cookie" then return self._values[i] end
            if found then
                if type(found) == "string" then found = {found} end
                found[#found + 1] = self._values[i]
            else
                found = self._values[i]
            end
        end
    end
    if type(found) == "table" then return table.concat(found, ", ") end
    return found
end

---Every value of `name`, in order.
---@param name string
---@return string[]
function methods.all(self, name)
    local lower, list = LOWER[name] or name:lower(), {}
    for i = 1, self._n do
        if self._lower[i] == lower then list[#list + 1] = self._values[i] end
    end
    return list
end

---Adds a value of `name` after the others.
---@param name string
---@param value string|number
function methods.add(self, name, value)
    append(self, name, check(name, value, "add"))
end

---Removes every value of `name`.
---@param name string
function methods.remove(self, name)
    local lower, n = LOWER[name] or name:lower(), 0
    local names, lowers, values = self._names, self._lower, self._values
    for i = 1, self._n do
        if lowers[i] ~= lower then
            n = n + 1
            names[n], lowers[n], values[n] = names[i], lowers[i], values[i]
        end
    end
    for i = n + 1, self._n do names[i], lowers[i], values[i] = nil, nil, nil end
    self._n = n
end

---Replaces every value of `name` with `value`.
---@param name string
---@param value string|number
function methods.set(self, name, value)
    value = check(name, value, "set")
    local lower = LOWER[name] or name:lower()
    local lowers, at = self._lower, nil
    for i = 1, self._n do
        if lowers[i] == lower then
            if at then
                methods.remove(self, name)
                append(self, name, value)
                return
            end
            at = i
        end
    end
    if at then
        self._names[at], self._values[at] = name, value
    else
        append(self, name, value)
    end
end

---Each name and value, in order (a repeated name once per value).
---@return fun(): string?, string?
function methods.pairs(self)
    local i = 0
    return function()
        i = i + 1
        if i <= self._n then return self._names[i], self._values[i] end
    end
end

local M = {}

-- For @std.http's own parsers: a value already checked by the wire.
M.append = append
M.methods = methods

---The first value of the lower-case `lower`, or nil: for @std.http's own
---hot paths (no method lookup, no case folding).
function M.first(self, lower)
    local lowers = self._lower
    for i = 1, self._n do
        if lowers[i] == lower then return self._values[i] end
    end
    return nil
end

---A headers value of lists the native parser made ({_names, _lower,
---_values, _n}).
function M.wrap(t)
    return setmetatable(t, Headers)
end

---Whether `lower` (a lower-case name) is present.
function M.has(self, lower)
    local lowers = self._lower
    for i = 1, self._n do
        if lowers[i] == lower then return true end
    end
    return false
end

---A headers value from a table (`{Accept = "…"}`, a list for several
---values), or empty.
---@param t? table<string, string|number|(string|number)[]>
---@return std.http.headers
function M.new(t)
    local self = new()
    if t == nil then return self end
    if type(t) ~= "table" then error("bad argument #1 to 'http.headers' (a table expected)", 2) end
    if getmetatable(t) == Headers then
        for i = 1, t._n do append(self, t._names[i], t._values[i]) end
        return self
    end
    local names = {}
    for name in pairs(t) do
        if type(name) ~= "string" then error("bad argument #1 to 'http.headers' (header names are strings)", 2) end
        names[#names + 1] = name
    end
    table.sort(names)   -- a table has no order: the same input gives the same bytes
    for _, name in ipairs(names) do
        local value = t[name]
        if type(value) == "table" then
            if #value == 0 then
                error(("bad argument #1 to 'http.headers' (header %s: a string expected, got an empty list)"):format(name), 2)
            end
            for _, v in ipairs(value) do append(self, name, check(name, v, "new")) end
        else
            append(self, name, check(name, value, "new"))
        end
    end
    return self
end

---Whether `value` is a headers value.
function M.is(value)
    return getmetatable(value) == Headers
end

return M
