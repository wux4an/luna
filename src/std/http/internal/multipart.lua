-- @std.http's multipart/form-data (RFC 7578): a parser fed in pieces, with
-- a limit on everything a client controls and files past `memory` spooled
-- to disk, never one growing string; and a builder for the client.
-- Internal.

local fs = require("@std.fs")
local mime = require("@std.mime")
local random = require("@std.random")

local M = {}

local DEFAULTS = {files = 16, file_bytes = 32 * 1024 * 1024, field_bytes = 1024 * 1024, fields = 1000,
                  fields_bytes = 8 * 1024 * 1024, header_bytes = 8192, memory = 1024 * 1024}
-- Transport padding after a delimiter (RFC 2046): a little, then invalid.
local MAX_PADDING = 1024

---The boundary of a multipart Content-Type, or nil (RFC 2046: 1 to 70
---characters).
---@param content_type string
---@return string?
function M.boundary(content_type)
    local t = mime.parse(content_type)
    if not t or t.type ~= "multipart" then return nil end
    local b = t.params and t.params.boundary
    if not b or #b < 1 or #b > 70 or b:find("[^%w'()+_,%-./:=? ]") then return nil end
    return b
end

-- Files ------------------------------------------------------------------------------

---An uploaded file.
---@class std.http.file
---@field name string the form field
---@field filename string as the client gave it (never a path to trust)
---@field type string
---@field size integer
---@field package _chunks string[] the content, in pieces
---@field path string? where it is on disk, once past the memory limit
local File = {}
File.__index = File

---Its content.
---@return string?
---@return string?
---@return string?
function File:read()
    if self.path then return fs.read(self.path) end
    return table.concat(self._chunks)
end

---Copies it to `path`.
---@param path string
---@return true?
---@return string?
---@return string?
function File:save(path)
    if self.path then return fs.copy(self.path, path) end
    return fs.write(path, table.concat(self._chunks))
end

-- Parsing ----------------------------------------------------------------------------

local Parser = {}
Parser.__index = Parser

local function percent_decode(s)
    return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

-- The parameters of a Content-Disposition: {name = value}, quoted strings
-- unescaped, filename* (RFC 5987, UTF-8) decoded.
local function disposition(value)
    local kind, rest = value:match("^%s*([^;%s]+)%s*(.*)$")
    if not kind then return nil end
    local params = {}
    local i = 1
    while i <= #rest do
        local key, after = rest:match("^;%s*([^=%s;]+)%s*=%s*()", i)
        if not key then break end
        local val
        if rest:sub(after, after) == '"' then
            local j, buf = after + 1, {}
            while j <= #rest do
                local c = rest:sub(j, j)
                if c == "\\" then buf[#buf + 1] = rest:sub(j + 1, j + 1) j = j + 2
                elseif c == '"' then break
                else buf[#buf + 1] = c j = j + 1 end
            end
            val, i = table.concat(buf), j + 1
        else
            val = rest:match("^[^;]*", after)
            i = after + #val
            val = val:gsub("%s+$", "")
        end
        params[key:lower()] = val
        i = rest:find(";", i, true) or #rest + 1
    end
    if params["filename*"] then
        local encoded = params["filename*"]:match("^[Uu][Tt][Ff]%-8'[^']*'(.*)$")
        if encoded then params.filename = percent_decode(encoded) end
    end
    return kind:lower(), params
end

local function fail(self, message, code)
    self.failure = {"multipart: " .. message, code}
    self:cleanup()
    return nil, self.failure[1], code
end

-- A part's headers ended: decide what it is.
local function begin_part(self, block)
    local headers = {}
    for line in (block .. "\r\n"):gmatch("(.-)\r\n") do
        if line ~= "" then
            local name, value = line:match("^([^:%s]+):%s*(.-)%s*$")
            if not name then return fail(self, "a malformed part header", "invalid") end
            headers[name:lower()] = value
        end
    end
    local d = headers["content-disposition"]
    if not d then return fail(self, "a part without Content-Disposition", "invalid") end
    local kind, params = disposition(d)
    if kind ~= "form-data" or not params.name or params.name == "" then
        return fail(self, "a part that is not form-data with a name", "invalid")
    end
    if params.filename then
        self.file_count = self.file_count + 1
        if self.file_count > self.limits.files then
            return fail(self, ("more than %d files"):format(self.limits.files), "too_long")
        end
        local file = setmetatable({name = params.name, filename = params.filename,
                                   type = headers["content-type"] or "application/octet-stream", size = 0,
                                   _chunks = {}}, File)
        self.part = {file = file}
        local list = self.result.files[params.name]
        if not list then list = {} self.result.files[params.name] = list end
        list[#list + 1] = file
        self.result._files[#self.result._files + 1] = file
    else
        self.field_count = self.field_count + 1
        if self.field_count > self.limits.fields then
            return fail(self, ("more than %d fields"):format(self.limits.fields), "too_long")
        end
        self.part = {name = params.name, chunks = {}, size = 0}
    end
    return true
end

local function part_data(self, data)
    if data == "" then return true end
    local part = self.part
    local file = part.file
    if file then
        file.size = file.size + #data
        if file.size > self.limits.file_bytes then
            return fail(self, ("a file larger than %d bytes"):format(self.limits.file_bytes), "too_long")
        end
        if file._handle then
            local ok, message, code = file._handle:write(data)
            if not ok then return fail(self, message, code) end
        elseif file.size > self.limits.memory then
            local path, message, code = fs.temp_file({prefix = "luna-upload-"})
            if not path then return fail(self, message, code) end
            file.path = path
            local handle
            handle, message, code = fs.open(path, "w")
            if not handle then return fail(self, message, code) end
            file._handle = handle
            for _, chunk in ipairs(file._chunks) do handle:write(chunk) end
            file._chunks = nil
            local ok
            ok, message, code = handle:write(data)
            if not ok then return fail(self, message, code) end
        else
            file._chunks[#file._chunks + 1] = data
        end
    else
        part.size = part.size + #data
        if part.size > self.limits.field_bytes then
            return fail(self, ("a field larger than %d bytes"):format(self.limits.field_bytes), "too_long")
        end
        self.fields_size = self.fields_size + #data
        if self.fields_size > self.limits.fields_bytes then
            return fail(self, ("fields larger than %d bytes in all"):format(self.limits.fields_bytes), "too_long")
        end
        part.chunks[#part.chunks + 1] = data
    end
    return true
end

local function end_part(self)
    local part = self.part
    self.part = nil
    if part.file then
        if part.file._handle then
            part.file._handle:close()
            part.file._handle = nil
        end
        return true
    end
    local value, fields = table.concat(part.chunks), self.result.fields
    local old = fields[part.name]
    if old == nil then
        fields[part.name] = value
    elseif type(old) == "table" then
        old[#old + 1] = value
    else
        fields[part.name] = {old, value}
    end
    return true
end

---Feeds the next piece of the body: `true`, or `nil, message, code`
---(`"invalid"`, `"too_long"`).
---@param data string
function Parser:feed(data)
    if self.failure then return nil, self.failure[1], self.failure[2] end
    local buf = self.buffer .. data
    local delimiter, pos = self.delimiter, 1
    while true do
        local state = self.state
        if state == "preamble" or state == "body" then
            local at = buf:find(delimiter, pos, true)
            if not at then
                -- Keep what could be the start of a delimiter.
                local keep = math.max(pos, #buf - #delimiter + 2)
                if state == "body" then
                    local ok, message, code = part_data(self, buf:sub(pos, keep - 1))
                    if not ok then return nil, message, code end
                end
                self.buffer = buf:sub(keep)
                return true
            end
            if state == "body" then
                local ok, message, code = part_data(self, buf:sub(pos, at - 1))
                if not ok then return nil, message, code end
                ok, message, code = end_part(self)
                if not ok then return nil, message, code end
            end
            pos = at + #delimiter
            self.state = "after"
        elseif state == "after" then
            if #buf - pos + 1 < 2 then break end
            local two = buf:sub(pos, pos + 1)
            if two == "--" then
                self.state, pos = "epilogue", #buf + 1
            else
                -- Transport padding (spaces, tabs) may come before the CRLF.
                local stop = buf:find("[^ \t]", pos)
                if (stop or #buf + 1) - pos > MAX_PADDING then return fail(self, "too much padding", "invalid") end
                if not stop then break end
                if buf:sub(stop, stop + 1) == "\r\n" then
                    self.state, pos = "headers", stop + 2
                elseif #buf - stop + 1 < 2 then
                    break
                else
                    return fail(self, "a malformed delimiter", "invalid")
                end
            end
        elseif state == "headers" then
            if buf:sub(pos, pos + 1) == "\r\n" then
                local ok, message, code = begin_part(self, "")
                if not ok then return nil, message, code end
                self.state, pos = "body", pos + 2
            else
                local stop = buf:find("\r\n\r\n", pos, true)
                if not stop then
                    if #buf - pos + 1 > self.limits.header_bytes then
                        return fail(self, ("part headers larger than %d bytes"):format(self.limits.header_bytes),
                                    "too_long")
                    end
                    break
                end
                if stop - pos > self.limits.header_bytes then
                    return fail(self, ("part headers larger than %d bytes"):format(self.limits.header_bytes), "too_long")
                end
                local ok, message, code = begin_part(self, buf:sub(pos, stop - 1))
                if not ok then return nil, message, code end
                self.state, pos = "body", stop + 4
            end
        else -- epilogue
            pos = #buf + 1
            break
        end
    end
    self.buffer = buf:sub(pos)
    return true
end

---Ends the body: `{fields, files, cleanup}`, or `nil, message, "invalid"`
---if it did not end with its closing delimiter.
function Parser:finish()
    if self.failure then return nil, self.failure[1], self.failure[2] end
    if self.state ~= "epilogue" then return fail(self, "the body ended before its closing delimiter", "invalid") end
    return self.result
end

---Removes the files written to disk.
function Parser:cleanup()
    self.result.cleanup()
end

---A parser for a body with `boundary`. Limits (`opts`): `files` (16),
---`file_bytes` (32 MiB), `field_bytes` (1 MiB), `fields` (1000),
---`header_bytes` (8 KiB per part), `memory` (1 MiB: a larger file goes to
---a temporary file, removed by `result.cleanup()`).
---@param boundary string
---@param opts? table
function M.parser(boundary, opts)
    local limits = {}
    for key, value in pairs(DEFAULTS) do limits[key] = opts and opts[key] or value end
    local result = {fields = {}, files = {}, _files = {}}
    function result.cleanup()
        for _, file in ipairs(result._files) do
            if file._handle then file._handle:close() file._handle = nil end
            if file.path then fs.remove(file.path) end
        end
    end
    -- The body is read as if it started with CRLF, so the first delimiter
    -- is found like the others.
    return setmetatable({delimiter = "\r\n--" .. boundary, buffer = "\r\n", state = "preamble", limits = limits,
                         result = result, file_count = 0, field_count = 0, fields_size = 0}, Parser)
end

-- Building ---------------------------------------------------------------------------

local function quote(s)
    return '"' .. s:gsub('[\\"]', "\\%0"):gsub("[\r\n]", " ") .. '"'
end

---A body for `fields` (a string or number per field, a list for several,
---`{filename?, type?, content = string}` or `{path, filename?, type?}` for
---a file): its Content-Type and its pieces (strings, and functions that
---give a file's chunks).
---@param fields table
---@return string content_type
---@return (string|fun(): string?)[] pieces
function M.build(fields)
    local boundary = "luna-" .. random.bytes(12):gsub(".", function(c) return ("%02x"):format(c:byte()) end)
    local names = {}
    for name in pairs(fields) do names[#names + 1] = name end
    table.sort(names)
    local pieces = {}
    local function add(name, value)
        local head = "--" .. boundary .. "\r\nContent-Disposition: form-data; name=" .. quote(name)
        if type(value) == "table" then
            local filename = value.filename or (value.path and value.path:match("[^/]*$")) or name
            local t = value.type or mime.type(filename) or "application/octet-stream"
            if type(t) ~= "string" or t:find("[%c]") then error("multipart: a file's type without control characters expected", 3) end
            pieces[#pieces + 1] = head .. "; filename=" .. quote(filename) .. "\r\nContent-Type: " .. t .. "\r\n\r\n"
            if value.path then
                local path = value.path
                local file
                pieces[#pieces + 1] = function()
                    if not file then file = assert(fs.open(path, "r")) end
                    local chunk = file:read(65536)
                    if not chunk then file:close() end
                    return chunk
                end
            else
                pieces[#pieces + 1] = tostring(value.content or "")
            end
            pieces[#pieces + 1] = "\r\n"
        else
            pieces[#pieces + 1] = head .. "\r\n\r\n" .. tostring(value) .. "\r\n"
        end
    end
    for _, name in ipairs(names) do
        local value = fields[name]
        if type(value) == "table" and value[1] ~= nil then
            for _, v in ipairs(value) do add(name, v) end
        else
            add(name, value)
        end
    end
    pieces[#pieces + 1] = "--" .. boundary .. "--\r\n"
    return "multipart/form-data; boundary=" .. boundary, pieces
end

return M
