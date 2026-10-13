-- @std.archive's writing parts (docs/specs/std-archive.md): where an
-- archive goes (a path, written to a temporary and renamed at the end; a
-- stream; memory), an optional compressor on the way, and the names a
-- writer accepts. Internal.

local fs = require("@std.fs")
local path = require("@std.path")

local M = {}

-- What is gathered before one write to the target.
local BUFFER = 65536

---@class std.archive.output
---@field package api string
---@field package pending string[]
---@field package size integer
---@field package file std.fs.file?
---@field package temp string?
---@field package dest string?
---@field package stream any
---@field package memory string[]?
---@field package compressor std.compress.stream?
---@field package failure table?
---@field package done boolean?
local Output = {}
Output.__index = Output

---Whether `target` is a stream (an object with `write`).
function M.is_stream(target)
    local t = type(target)
    return (t == "table" or t == "userdata") and target.write ~= nil
end

---An output to `target`: a path (a temporary next to it until `finish`),
---a stream, or nil (memory). `api` prefixes messages. nil, message, code
---when the temporary cannot be made.
---@param target string|table|nil
---@param api string
---@return std.archive.output|nil
---@return string? message
---@return string? code
function M.open(target, api)
    local self = setmetatable({api = api, pending = {}, size = 0}, Output)
    if type(target) == "string" then
        local dir = path.dirname(target)
        local temp, message, code = fs.temp_file({dir = dir, prefix = "." .. path.basename(target) .. ".tmp-"})
        if not temp then return nil, message, code end
        local file
        file, message, code = fs.open(temp, "w")
        if not file then
            fs.remove(temp)
            return nil, message, code
        end
        self.file, self.temp, self.dest = file, temp, target
    elseif target == nil then
        self.memory = {}
    else
        self.stream = target
    end
    return self
end

---Compresses what goes out from now on with `format` (an @std.compress
---format module) at `level`.
function Output:compress(format, level)
    self.compressor = format.compressor({level = level})
end

local function failed(self, message, code)
    self.failure = {message, code}
    if self.file then
        self.file:close()
        self.file = nil
        fs.remove(self.temp)
    end
    return nil, message, code
end

-- Sends the gathered bytes to the target.
local function flush(self)
    if self.size == 0 then return true end
    local data = table.concat(self.pending)
    self.pending, self.size = {}, 0
    if self.memory then
        self.memory[#self.memory + 1] = data
        return true
    end
    local ok, message, code
    if self.file then
        ok, message, code = self.file:write(data)
    else
        ok, message, code = self.stream:write(data)
    end
    if not ok then return failed(self, message or (self.api .. ": the stream refused the data"), code or "io") end
    return true
end

local function raw_put(self, data)
    if data == "" then return true end
    self.pending[#self.pending + 1] = data
    self.size = self.size + #data
    if self.size >= BUFFER then return flush(self) end
    return true
end

---Sends `data` (through the compressor, if any): true, or nil, message,
---code (the output is then done for).
---@param data string
---@return true|nil
---@return string? message
---@return string? code
function Output:put(data)
    if self.failure then return nil, self.failure[1], self.failure[2] end
    if self.compressor then
        local out, message, code = self.compressor:write(data)
        if not out then return failed(self, message, code) end
        data = out
    end
    return raw_put(self, data)
end

---Ends the output: a path's temporary renamed over it (true), a stream's
---last bytes (true), or memory's bytes; or nil, message, code.
---@return true|string|nil
---@return string? message
---@return string? code
function Output:finish()
    if self.failure then return nil, self.failure[1], self.failure[2] end
    if self.compressor then
        local out, message, code = self.compressor:finish()
        if not out then return failed(self, message, code) end
        local ok
        ok, message, code = raw_put(self, out)
        if not ok then return nil, message, code end
    end
    local ok, message, code = flush(self)
    if not ok then return nil, message, code end
    self.done = true
    if self.memory then return table.concat(self.memory) end
    if self.file then
        local file = self.file
        self.file = nil
        ok, message, code = file:close()
        if ok then ok, message, code = fs.chmod(self.temp, "644") end
        if ok then ok, message, code = fs.rename(self.temp, self.dest) end
        if not ok then
            fs.remove(self.temp)
            self.failure = {message, code}
            return nil, message, code
        end
    end
    return true
end

---Abandons the output: a path's temporary is removed.
function Output:abort()
    if self.file then
        self.file:close()
        self.file = nil
        fs.remove(self.temp)
    end
    self.done = true
end

---Checks a name given to a writer: raises (at `level`) for an empty one,
---an absolute one, a `..` component or a NUL. The name without "./"
---components or repeated slashes.
---@param name any
---@param api string
---@param level integer
---@return string
function M.check_name(name, api, level)
    if type(name) ~= "string" then
        error(("%s: name: a string expected, got %s"):format(api, type(name)), level + 1)
    end
    local parts = {}
    if name:find("%z") or name:sub(1, 1) == "/" then
        error(("%s: name %q: absolute, or with a NUL"):format(api, name), level + 1)
    end
    for part in name:gmatch("[^/]+") do
        if part == ".." then error(("%s: name %q: a '..' component"):format(api, name), level + 1) end
        if part ~= "." then parts[#parts + 1] = part end
    end
    if #parts == 0 then error(("%s: name %q: empty"):format(api, name), level + 1) end
    return table.concat(parts, "/")
end

return M
