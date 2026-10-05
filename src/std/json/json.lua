-- @std.json: JSON (docs/specs/std-json.md, std-json-plus.md). The native
-- core (src/std/json/native.c, @std.json.native) has luna's decoder (exact
-- integers, JSONC, positions) and cJSON's encoder; JSON Lines are here.
local core = require("@std.json.native")
require("@std.int64") -- integers beyond 2^53 decode as int64 values

---@class std.json
local json = {}

--- Sentinel for JSON's `null`: `decode` returns it for each `null` and
--- `encode` writes it as `null`. That way a `null` keeps its place in
--- arrays and objects (a `nil` would erase it).
---
--- ```lua
--- local value = json.decode("[1,null]")
--- assert(value[2] == json.null)
--- ```
---@type userdata
json.null = core.null

--- Marks a table (or a new one, without an argument) as a JSON array and
--- returns it. Fails if the table already has another metatable.
---
--- ```lua
--- json.encode(json.array())  --> []
--- ```
---@generic T: table
---@param t? T
---@return T
function json.array(t)
    return core.array(t)
end

--- Encodes a Lua value as JSON.
---
--- A table is an array if it is marked with `json.array` or if its keys
--- are exactly `1..n`; otherwise it is an object (numeric keys are written
--- as strings). An empty unmarked table is `{}`. int64 values are written
--- exactly. Raises an error, with the value's path, on cycles,
--- NaN/infinity, functions, userdata or keys that are neither strings nor
--- numbers.
---
--- ```lua
--- json.encode({name = "luna", tags = json.array()})  --> {"name":"luna","tags":[]}
--- json.encode({a = {1}}, {pretty = true})
--- ```
---@param value any
---@param opts? {pretty?: boolean} `pretty`: indented with tabs
---@return string
function json.encode(value, opts)
    return core.encode(value, opts)
end

local function check_opts(opts, n, func)
    if opts == nil then return {} end
    if type(opts) ~= "table" then
        error(("bad argument #%d to '%s' (table expected, got %s)"):format(n, func, type(opts)), 3)
    end
    return opts
end

--- Decodes a JSON text. `null` is `json.null` and arrays come back marked
--- as arrays, so `json.encode(json.decode(s))` loses neither `[]` nor
--- `null`. Integers are exact: beyond ±2^53 they are `@std.int64` values
--- (`opts.int64 = false`: rounded numbers). `opts.comments` accepts JSONC:
--- `//` and `/* */` comments and trailing commas. On invalid text it
--- returns `nil`, a message with line and column, and `"invalid"`.
---
--- ```lua
--- local value, err = json.decode(text)
--- if not value then error(err) end  -- json.decode: line 3, column 8: unexpected character 'x'
--- local settings = assert(json.decode(jsonc, {comments = true}))
--- ```
---@param text string
---@param opts? {comments?: boolean, int64?: boolean}
---@return any? value
---@return string? err
---@return string? code a stable error code (docs/specs/std-conventions.md)
function json.decode(text, opts)
    if type(text) ~= "string" then
        error(("bad argument #1 to 'decode' (string expected, got %s)"):format(type(text)), 2)
    end
    opts = check_opts(opts, 2, "decode")
    return core.decode(text, opts.comments, opts.int64 ~= false)
end

-- The lines of a source: a string, a function that returns lines (like
-- fs.lines), an object with read_line (a file of @std.fs) or with
-- read("*l") (a file of io).
local function line_reader(source)
    if type(source) == "string" then
        local pos = 1
        return function()
            if pos > #source then return nil end
            local line_end = source:find("\n", pos, true)
            local line = source:sub(pos, (line_end or #source + 1) - 1)
            pos = (line_end or #source) + 1
            return line
        end
    end
    if type(source) == "function" then return source end
    local ok, read_line = pcall(function() return source.read_line end)
    if ok and type(read_line) == "function" then
        return function()
            local line, err = source:read_line()
            if line == nil and err then error("json.lines: " .. err, 2) end
            return line
        end
    end
    local read
    ok, read = pcall(function() return source.read end)
    if ok and type(read) == "function" then
        return function() return source:read("*l") end
    end
    error(("bad argument #1 to 'lines' (string, line iterator or readable expected, got %s)"):format(type(source)), 3)
end

--- Iterates over the values of JSON Lines: one value per line, blank
--- lines skipped. `source` is a string, a function that returns lines
--- (`fs.lines(path)`), an open file of `@std.fs` (`read_line`) or any
--- object with `read("*l")`. A line that does not decode is yielded as
--- `false, message, "invalid"` (naming the line; `nil` would end the
--- loop), and iteration goes on with the next one: check the second
--- value, as `false` is also a JSON value. Options are `decode`'s.
---
--- ```lua
--- for record, err in json.lines(assert(fs.open("events.jsonl"))) do
---     if err then error(err) end
---     print(record.type)
--- end
--- ```
---@param source string|(fun(): string?)|std.fs.file|{read: fun(self, format: string): string?}
---@param opts? {comments?: boolean, int64?: boolean}
---@return fun(): any, string?, string?
function json.lines(source, opts)
    local next_line = line_reader(source)
    opts = check_opts(opts, 2, "lines")
    local number = 0
    return function()
        while true do
            local line = next_line()
            if line == nil then return nil end
            number = number + 1
            line = line:gsub("\r$", "")
            if line:find("%S") then
                local value, err = core.decode(line, opts.comments, opts.int64 ~= false)
                if value == nil then
                    return false, ("json.lines: line %d, %s"):format(number, (err:gsub("^json%.decode: line 1, ", ""))),
                        "invalid"
                end
                return value
            end
        end
    end
end

--- Encodes each value of a list as compact JSON on its own line, each
--- followed by `\n` (JSON Lines).
---
--- ```lua
--- json.encode_lines({{a = 1}, {a = 2}})  --> '{"a":1}\n{"a":2}\n'
--- ```
---@param list any[]
---@return string
function json.encode_lines(list)
    if type(list) ~= "table" then
        error(("bad argument #1 to 'encode_lines' (table expected, got %s)"):format(type(list)), 2)
    end
    local out = {}
    for i = 1, #list do out[i] = core.encode(list[i]) .. "\n" end
    return table.concat(out)
end

return json
