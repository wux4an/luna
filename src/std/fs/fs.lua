-- @std.fs: files and directories (docs/specs/std-fs.md). A mixed module:
-- this file is the API and its annotations; the system calls are in the
-- native core (src/std/fs/native.c, @std.fs.native).
--
-- Functions that can fail return `nil, message, code`
-- (docs/specs/std-conventions.md); wrong arguments raise.
local core = require("@std.fs.native")

---@class std.fs
local fs = {}

-- Programming errors point at the caller of the public function.
local function arg_error(n, func, expected, value)
    -- 1 this function, 2 the check, 3 the public function, 4 its caller
    error(("bad argument #%d to '%s' (%s expected, got %s)"):format(n, func, expected, type(value)), 4)
end

local function check_string(n, func, value)
    if type(value) ~= "string" then
        arg_error(n, func, "string", value)
    end
end

-- opts: nil or a table whose keys are all in `allowed`.
local function check_options(n, func, opts, allowed)
    if opts == nil then
        return {}
    end
    if type(opts) ~= "table" then
        arg_error(n, func, "table", opts)
    end
    for key in pairs(opts) do
        if not allowed[key] then
            error(("%s: unknown option %q"):format(func, tostring(key)), 3)
        end
    end
    return opts
end

-- A mode as an integer: "644", "0755", "4755" (octal strings; Lua 5.1 has
-- no octal literals) or the raw integer.
local function parse_mode(func, mode)
    if mode == nil then
        return nil
    end
    local value
    if type(mode) == "string" and mode:match("^[0-7][0-7][0-7][0-7]?$") then
        value = tonumber(mode, 8)
    elseif type(mode) == "number" and mode >= 0 and mode <= 4095 and mode % 1 == 0 then
        value = mode
    end
    if not value then
        error(("%s: invalid mode %s (an octal string such as \"644\")"):format(func, tostring(mode)), 3)
    end
    return value
end

--- Reads a whole file.
---
--- ```lua
--- local text, err, code = fs.read("config.toml")
--- if code == "not_found" then text = "" end
--- ```
---@param path string
---@return string? contents
---@return string? err
---@return string? code a stable error code (docs/specs/std-conventions.md)
function fs.read(path)
    check_string(1, "read", path)
    return core.read(path, "fs.read")
end

local WRITE_OPTIONS = {parents = true, mode = true, atomic = true}
local APPEND_OPTIONS = {parents = true, mode = true}

--- Writes `data` to a file, creating it or truncating it.
---
--- Options: `parents` creates missing directories; `mode` (`"600"`) sets
--- the permissions of a new file (an existing one keeps its mode);
--- `atomic` writes a temporary file, flushes it to disk and renames it over
--- `path`, so readers never see a partial file.
---
--- ```lua
--- assert(fs.write("out/report.txt", text, {parents = true, atomic = true}))
--- ```
---@param path string
---@param data string
---@param opts? {parents?: boolean, mode?: string|integer, atomic?: boolean}
---@return true? ok
---@return string? err
---@return string? code a stable error code (docs/specs/std-conventions.md)
function fs.write(path, data, opts)
    check_string(1, "write", path)
    check_string(2, "write", data)
    opts = check_options(3, "fs.write", opts, WRITE_OPTIONS)
    local mode = parse_mode("fs.write", opts.mode)
    return core.write(path, data, false, mode, opts.atomic, opts.parents, "fs.write")
end

--- Appends `data` to a file, creating it if missing.
---
--- ```lua
--- assert(fs.append("app.log", "started\n"))
--- ```
---@param path string
---@param data string
---@param opts? {parents?: boolean, mode?: string|integer}
---@return true? ok
---@return string? err
---@return string? code a stable error code (docs/specs/std-conventions.md)
function fs.append(path, data, opts)
    check_string(1, "append", path)
    check_string(2, "append", data)
    opts = check_options(3, "fs.append", opts, APPEND_OPTIONS)
    local mode = parse_mode("fs.append", opts.mode)
    return core.write(path, data, true, mode, false, opts.parents, "fs.append")
end

return fs
