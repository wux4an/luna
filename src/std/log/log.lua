-- @std.log: structured logging (docs/specs/std-log.md). Levels, fields that
-- stay fields, text for people (colored on a terminal) and JSON Lines for
-- machines, named loggers with a level per name, configured in code and
-- from LUNA_LOG / LUNA_LOG_FORMAT. A log call never raises.
local fmt = require("@std.fmt")
local fs = require("@std.fs")
local json = require("@std.json")
local time = require("@std.time")
local tty = require("@std.tty")

---@class std.log
local log = {}

local LEVELS = {trace = 1, debug = 2, info = 3, warn = 4, error = 5, off = 6}
local LABELS = {"TRACE", "DEBUG", "INFO ", "WARN ", "ERROR"}
local NAMES = {"trace", "debug", "info", "warn", "error"}
local COLORS = {{fg = "gray"}, {fg = "blue"}, {fg = "green"}, {fg = "yellow"}, {fg = "red", bold = true}}

---@class std.log.options
---@field level? "trace"|"debug"|"info"|"warn"|"error"|"off" the lowest level written (default "info")
---@field format? "text"|"json"
---@field output? std.fs.file where records go (default fs.stderr)
---@field color? "auto"|boolean colors in text (auto: @std.tty's policy for the output)
---@field modules? table<string, string> a level per logger name ("db", or "db.pool" under it)
---@field time? "utc"|"local"|false the time of each record
---@field clock? fun(): number the current time, in seconds (time.now; for tests)

local config = {level = 3, format = "text", output = fs.stderr, color = "auto", modules = {}, time = "utc",
                clock = time.now}

-- LUNA_LOG ("debug,db=warn") and LUNA_LOG_FORMAT, which win over
-- configure: the person running the program can always change them.
local env_level, env_modules, env_format, env_problems = nil, {}, nil, {}
do
    local spec = os.getenv("LUNA_LOG")
    for entry in (spec or ""):gmatch("[^,%s]+") do
        local name, level = entry:match("^([^=]+)=(%a+)$")
        if name and LEVELS[level:lower()] then
            env_modules[name] = LEVELS[level:lower()]
        elseif LEVELS[entry:lower()] then
            env_level = LEVELS[entry:lower()]
        else
            env_problems[#env_problems + 1] = entry
        end
    end
    local format = os.getenv("LUNA_LOG_FORMAT")
    if format == "json" or format == "text" then
        env_format = format
    elseif format and format ~= "" then
        env_problems[#env_problems + 1] = "LUNA_LOG_FORMAT=" .. format
    end
end

local function level_number(level, func)
    local number = type(level) == "string" and LEVELS[level:lower()]
    if not number then
        error(("%s: unknown level %s"):format(func, tostring(level)), 3)
    end
    return number
end

---Configures every logger. Options not given keep their value.
---`LUNA_LOG` and `LUNA_LOG_FORMAT` win over `level`, `modules` and
---`format`.
---
---```lua
---log.configure({level = "debug", format = "json", modules = {db = "warn"}})
---```
---@param opts std.log.options
function log.configure(opts)
    if type(opts) ~= "table" then
        error(("bad argument #1 to 'configure' (table expected, got %s)"):format(type(opts)), 2)
    end
    for key in pairs(opts) do
        if config[key] == nil and key ~= "time" then
            error(("log.configure: unknown option '%s'"):format(tostring(key)), 2)
        end
    end
    if opts.level ~= nil then config.level = level_number(opts.level, "log.configure") end
    if opts.format ~= nil then
        if opts.format ~= "text" and opts.format ~= "json" then
            error(("log.configure: format must be \"text\" or \"json\", got %s"):format(tostring(opts.format)), 2)
        end
        config.format = opts.format
    end
    if opts.output ~= nil then config.output = opts.output end
    if opts.color ~= nil then
        if opts.color ~= "auto" and type(opts.color) ~= "boolean" then
            error("log.configure: color must be \"auto\", true or false", 2)
        end
        config.color = opts.color
    end
    if opts.modules ~= nil then
        local modules = {}
        for name, level in pairs(opts.modules) do modules[name] = level_number(level, "log.configure") end
        config.modules = modules
    end
    if opts.time ~= nil then
        if opts.time ~= "utc" and opts.time ~= "local" and opts.time ~= false then
            error("log.configure: time must be \"utc\", \"local\" or false", 2)
        end
        config.time = opts.time
    end
    if opts.clock ~= nil then config.clock = opts.clock end
end

-- The level a logger writes from: its name's (or a parent's: "db" for
-- "db.pool"), from LUNA_LOG first, then configure.
local function threshold(name)
    while name do
        local level = env_modules[name] or config.modules[name]
        if level then
            return level
        end
        name = name:match("^(.*)%.[^.]*$")
    end
    return env_level or config.level
end

---Whether a record of `level` from the logger `name` would be written:
---to skip computing expensive fields.
---
---```lua
---if log.enabled("debug") then log.debug("state", {dump = expensive()}) end
---```
---@param level "trace"|"debug"|"info"|"warn"|"error"
---@param name? string
---@return boolean
function log.enabled(level, name)
    return level_number(level, "log.enabled") >= threshold(name)
end

-- Text values: plain when they read unambiguously, quoted otherwise.
local function text_value(value)
    local kind = type(value)
    if kind == "string" then
        if value:match("^[%w%._/:@%+%-]+$") then
            return value
        end
        return (("%q"):format(value):gsub("\\\n", "\\n"))
    elseif kind == "number" then
        if value ~= value then
            return "nan"
        elseif value == math.huge or value == -math.huge then
            return value > 0 and "inf" or "-inf"
        end
        return value % 1 == 0 and value >= -2 ^ 53 and value <= 2 ^ 53 and ("%d"):format(value)
            or ("%.14g"):format(value)
    elseif kind == "boolean" or kind == "nil" then
        return tostring(value)
    end
    local ok, text = pcall(fmt.inspect, value, {indent = false})
    return ok and text or tostring(value)
end

local function json_value(value)
    local ok, text = pcall(json.encode, value)
    if ok then
        return text
    end
    return json.encode(tostring(value))
end

local function sorted_keys(t)
    local keys = {}
    for key in pairs(t) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b)
        local ta, tb = type(a), type(b)
        if ta ~= tb then return ta < tb end
        if ta == "string" or ta == "number" then return a < b end
        return tostring(a) < tostring(b)
    end)
    return keys
end

-- The record's fields in order: the logger's (sorted) not given again,
-- then the call's (sorted).
local function ordered_fields(base, fields)
    local order = {}
    for _, key in ipairs(sorted_keys(base)) do
        if fields[key] == nil then order[#order + 1] = {key, base[key]} end
    end
    for _, key in ipairs(sorted_keys(fields)) do order[#order + 1] = {key, fields[key]} end
    return order
end

local function timestamp(now)
    if config.time == false then
        return nil
    end
    if config.time == "local" then
        return time.format(now, "%Y-%m-%dT%H:%M:%S.%3f%:z")
    end
    return time.format(now, "%Y-%m-%dT%H:%M:%S.%3fZ", {utc = true})
end

local function colored()
    if config.color == "auto" then
        local ok, depth = pcall(tty.colors, config.output)
        return ok and depth > 0
    end
    return config.color
end

local function format_record(level, name, msg, base, fields)
    local now = config.clock()
    local stamp = timestamp(now)
    local order = ordered_fields(base, fields)
    if (env_format or config.format) == "json" then
        local parts = {}
        if stamp then parts[#parts + 1] = '"time":' .. json.encode(stamp) end
        parts[#parts + 1] = '"level":"' .. NAMES[level] .. '"'
        if name then parts[#parts + 1] = '"logger":' .. json.encode(name) end
        parts[#parts + 1] = '"msg":' .. json.encode(msg)
        for _, field in ipairs(order) do
            parts[#parts + 1] = json.encode(tostring(field[1])) .. ":" .. json_value(field[2])
        end
        return "{" .. table.concat(parts, ",") .. "}\n"
    end
    local color = colored()
    local function paint(text, spec)
        if not color then return text end
        spec.depth = 16
        return tty.style(text, spec)
    end
    local parts = {}
    if stamp then parts[#parts + 1] = paint(stamp, {dim = true}) end
    parts[#parts + 1] = paint(LABELS[level], COLORS[level])
    parts[#parts + 1] = (name and name .. ": " or "") .. msg
    for _, field in ipairs(order) do
        parts[#parts + 1] = paint(tostring(field[1]) .. "=", {dim = true}) .. text_value(field[2])
    end
    return table.concat(parts, " ") .. "\n"
end

local function write_record(level, name, msg, base, fields)
    if #env_problems > 0 then
        local problems = env_problems
        env_problems = {}
        for _, entry in ipairs(problems) do
            write_record(4, "log", "invalid entry in LUNA_LOG or LUNA_LOG_FORMAT ignored", {}, {entry = entry})
        end
    end
    if level < threshold(name) then
        return
    end
    if type(msg) ~= "string" then
        msg = text_value(msg)
    end
    if fields == nil then
        fields = {}
    elseif type(fields) ~= "table" then
        fields = {value = fields}
    end
    local ok, line = pcall(format_record, level, name, msg, base, fields)
    if not ok then
        line = ("%s %s logging failed: %s\n"):format(LABELS[5], tostring(msg), tostring(line))
    end
    -- One write per record: lines of concurrent processes do not mix.
    pcall(function()
        config.output:write(line)
        if config.output.flush then config.output:flush() end
    end)
end

---@class std.log.logger
---@field name string?
---@field fields table
---@field trace fun(msg: string, fields?: table)
---@field debug fun(msg: string, fields?: table)
---@field info fun(msg: string, fields?: table)
---@field warn fun(msg: string, fields?: table)
---@field error fun(msg: string, fields?: table)
local Logger = {}
Logger.__index = Logger

local function new_logger(name, fields)
    local logger = setmetatable({name = name, fields = fields}, Logger)
    for level, level_name in ipairs(NAMES) do
        logger[level_name] = function(msg, call_fields)
            write_record(level, name, msg, fields, call_fields)
        end
    end
    return logger
end

local function copy_fields(fields, func)
    if fields == nil then
        return {}
    end
    if type(fields) ~= "table" then
        error(("bad argument to '%s' (table of fields expected, got %s)"):format(func, type(fields)), 3)
    end
    local copy = {}
    for key, value in pairs(fields) do copy[key] = value end
    return copy
end

---A logger with more fields on every record.
---
---```lua
---local request = log.named("http"):with({id = id})
---request.info("done", {status = 200})
---```
---@param fields table
---@return std.log.logger
function Logger:with(fields)
    local merged = copy_fields(self.fields, "with")
    for key, value in pairs(copy_fields(fields, "with")) do merged[key] = value end
    return new_logger(self.name, merged)
end

---A logger with a name (shown before the message; its level can be set
---in `modules`) and fields on every record.
---
---```lua
---local db = log.named("db", {pool = "main"})
---db.debug("query", {sql = sql, ms = 12})
---```
---@param name string
---@param fields? table
---@return std.log.logger
function log.named(name, fields)
    if type(name) ~= "string" then
        error(("bad argument #1 to 'named' (string expected, got %s)"):format(type(name)), 2)
    end
    return new_logger(name, copy_fields(fields, "named"))
end

local default = new_logger(nil, {})

---A record at a level, through the default logger (no name).
---
---```lua
---log.info("server started", {port = 8080})
---```
---@param msg string
---@param fields? table
function log.trace(msg, fields) default.trace(msg, fields) end
---@param msg string
---@param fields? table
function log.debug(msg, fields) default.debug(msg, fields) end
---@param msg string
---@param fields? table
function log.info(msg, fields) default.info(msg, fields) end
---@param msg string
---@param fields? table
function log.warn(msg, fields) default.warn(msg, fields) end
---@param msg string
---@param fields? table
function log.error(msg, fields) default.error(msg, fields) end

---A logger with fields and no name.
---@param fields table
---@return std.log.logger
function log.with(fields)
    return default:with(fields)
end

return log
