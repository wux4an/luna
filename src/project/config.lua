-- Projects: the Luna.toml schema, its validation and the discovery of the
-- project root (docs/specs/project.md). Shared by build, run, test and init.
local internal = require("luna.internal")
local targets = require("luna.build.targets")
local toml = require("@std.toml")

local config = {}

config.FILE = "Luna.toml"

local OPTIMIZE = {speed = true, size = true, debug = true}

local function is_array(value)
    return type(value) == "table" and getmetatable(value) == toml.array
end

local function is_table(value)
    return type(value) == "table" and getmetatable(value) == nil
end

-- A clean relative path that cannot leave the root.
local function clean_path(path)
    if path == "" or path:sub(1, 1) == "/" or path:sub(-1) == "/" then
        return false
    end
    for component in (path .. "/"):gmatch("([^/]*)/") do
        if component == "" or component == "." or component == ".." then
            return false
        end
    end
    return true
end

local PATH_RULE = "must be a relative path inside the project, without . or .. components"

-- Unknown keys, in a stable order.
local function check_keys(tbl, allowed, prefix, kind)
    local unknown = {}
    for key in pairs(tbl) do
        if not allowed[key] then
            unknown[#unknown + 1] = tostring(key)
        end
    end
    table.sort(unknown)
    if unknown[1] then
        return ("%s%s: unknown %s"):format(prefix, unknown[1], kind)
    end
end

local function whole(value, minimum)
    return type(value) == "number" and value == math.floor(value) and value >= minimum
end

-- The field validators: each returns the value (with its default) or
-- nil, "<problem>".
local function string_field(value, default)
    if value == nil then
        return default
    end
    if type(value) ~= "string" then
        return nil, "must be a string"
    end
    return value
end

local function path_field(value, default)
    local path, err = string_field(value, default)
    if not path then
        return nil, err
    end
    if not clean_path(path) then
        return nil, PATH_RULE
    end
    return path
end

local function string_array(value, default)
    if value == nil then
        return default
    end
    if not is_array(value) then
        return nil, "must be an array of strings"
    end
    local out = {}
    for i, item in ipairs(value) do
        if type(item) ~= "string" then
            return nil, "must be an array of strings"
        end
        out[i] = item
    end
    return out
end

local SCHEMA = {
    package = {
        required = true,
        fields = {
            name = function(value)
                if value == nil then return nil, "required" end
                if type(value) ~= "string" then return nil, "must be a string" end
                if #value > 64 or not value:match("^[a-z][a-z0-9_-]*$") then
                    return nil, "must match [a-z][a-z0-9_-]* (at most 64 characters)"
                end
                return value
            end,
            version = function(value)
                if value == nil then return nil, "required" end
                if type(value) ~= "string" then return nil, "must be a string" end
                local core, rest = value:match("^(%d+%.%d+%.%d+)(.*)$")
                if not core or not (rest == "" or rest:match("^[-+][0-9A-Za-z.+-]+$")) then
                    return nil, "must be MAJOR.MINOR.PATCH (e.g. 0.1.0)"
                end
                return value
            end,
            description = function(value) return string_field(value, nil) end,
        },
        order = {"name", "version", "description"},
    },
    build = {
        fields = {
            entry = function(value) return path_field(value, "src/main.lua") end,
            output = function(value) return path_field(value, "dist") end,
            optimize = function(value)
                if value == nil then return "speed" end
                if not OPTIMIZE[value] then return nil, "must be speed, size or debug" end
                return value
            end,
            targets = function(value)
                local list, err = string_array(value, {})
                if not list then return nil, err end
                for _, spec in ipairs(list) do
                    local ok, target_err = targets.resolve(spec, internal.host_triple())
                    if not ok then return nil, target_err end
                end
                return list
            end,
        },
        order = {"entry", "output", "optimize", "targets"},
    },
    test = {
        fields = {
            paths = function(value)
                local list, err = string_array(value, {"tests", "src"})
                if not list then return nil, err end
                for _, path in ipairs(list) do
                    if not clean_path(path) then return nil, path .. ": " .. PATH_RULE end
                end
                return list
            end,
            timeout = function(value)
                if value == nil then return 60 end
                if not whole(value, 0) then return nil, "must be a whole number of seconds, 0 or more" end
                return value
            end,
            jobs = function(value)
                if value == nil then return 0 end
                if not whole(value, 0) then return nil, "must be a whole number, 0 or more" end
                return value
            end,
        },
        order = {"paths", "timeout", "jobs"},
    },
}

local TABLES = {"package", "build", "test"}

-- decoded: the table from toml.decode -> config | nil, "Luna.toml: <problem>"
function config.validate(decoded)
    local allowed = {}
    for _, name in ipairs(TABLES) do allowed[name] = true end
    local err = check_keys(decoded, allowed, "", "table")
    if err then
        return nil, config.FILE .. ": " .. err
    end
    local result = {}
    for _, name in ipairs(TABLES) do
        local section, spec = decoded[name], SCHEMA[name]
        if section == nil and spec.required then
            return nil, ("%s: %s: required table"):format(config.FILE, name)
        end
        section = section or {}
        if not is_table(section) then
            return nil, ("%s: %s: must be a table"):format(config.FILE, name)
        end
        local fields = {}
        for field in pairs(spec.fields) do fields[field] = true end
        err = check_keys(section, fields, name .. ".", "key")
        if err then
            return nil, config.FILE .. ": " .. err
        end
        local out = {}
        for _, field in ipairs(spec.order) do
            local value, problem = spec.fields[field](section[field])
            if problem then
                return nil, ("%s: %s.%s: %s"):format(config.FILE, name, field, problem)
            end
            out[field] = value
        end
        result[name] = out
    end
    return result
end

-- dir: where to start -> absolute path of the nearest directory (dir or an
-- ancestor) that holds a Luna.toml | nil
function config.find(dir)
    local current = internal.realpath(dir)
    while current do
        local info = internal.stat(current .. "/" .. config.FILE)
        if info and info.type == "file" then
            return current
        end
        if current == "/" then
            return nil
        end
        current = current:match("^(.*)/[^/]*$")
        if current == "" then
            current = "/"
        end
    end
    return nil
end

-- root: absolute path of the project -> config (with .root) | nil, error
function config.load(root)
    local handle, open_err = io.open(root .. "/" .. config.FILE, "rb")
    if not handle then
        return nil, open_err
    end
    local text = handle:read("*a")
    handle:close()
    local decoded, err = toml.decode(text)
    if not decoded then
        local line, message = err:match("^toml%.decode: line (%d+): (.*)$")
        return nil, line and ("%s:%s: %s"):format(config.FILE, line, message)
            or (config.FILE .. ": " .. err:gsub("^toml%.decode: ", ""))
    end
    local result
    result, err = config.validate(decoded)
    if not result then
        return nil, err
    end
    result.root = root
    return result
end

return config
