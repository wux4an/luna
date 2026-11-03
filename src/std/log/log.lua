-- Writes log records: levels, named loggers, fields that stay fields, text
-- for people (colored on a terminal) or JSON Lines for machines.
--
-- A record is one line. `log.info("started", { port = 8080 })` writes
-- `INFO  started port=8080` through the default logger. A named logger
-- ([`named`]) adds its name. [`configure`] sets the level, the format, the
-- output and a level per name. The environment wins over the program:
-- `LUNA_LOG=debug,db=warn` sets the levels and `LUNA_LOG_FORMAT=json` the
-- format, whatever the program configures. A log call never raises.
--
-- # Examples
--
-- ```lua
-- # local lines = {}
-- # local output = { write = function(_, text) lines[#lines + 1] = text end, flush = function() end }
-- # log.configure({ level = "info", format = "text", color = false, time = false, modules = {}, output = output })
-- local db = log.named("db", { pool = "main" })
-- db.debug("query", { sql = "select 1", ms = 12 }) -- below the level: nothing
-- db.warn("slow query", { ms = 900 })
-- lines[1] --> "WARN  db: slow query pool=main ms=900\n"
-- ```
--
-- # Topics
--
-- ## Writing records
-- - [`trace`]
-- - [`debug`]
-- - [`info`]
-- - [`warn`]
-- - [`error`]
-- - [`named`]
-- - [`with`]
--
-- ## Configuring
-- - [`configure`]
-- - [`enabled`]

-- (Developer notes: a Lua module over @std.fmt, @std.json, @std.time and
-- @std.tty; internals/specs/std-log.md.)

local fmt = require("@std.fmt")
local fs = require("@std.fs")
local json = require("@std.json")
local time = require("@std.time")
local tty = require("@std.tty")

---@class std.log
local log = {}

local LEVELS = { trace = 1, debug = 2, info = 3, warn = 4, error = 5, off = 6 }
local LABELS = { "TRACE", "DEBUG", "INFO ", "WARN ", "ERROR" }
local NAMES = { "trace", "debug", "info", "warn", "error" }
local COLORS = { { fg = "gray" }, { fg = "blue" }, { fg = "green" }, { fg = "yellow" }, { fg = "red", bold = true } }

--- The options of [`configure`]: where records go and how they look.
---
--- # Examples
---
--- ```lua
--- # local lines = {}
--- # local output = { write = function(_, text) lines[#lines + 1] = text end, flush = function() end }
--- local options = { level = "warn", format = "json", time = false, output = output }
--- log.configure(options)
--- log.warn("disk low", { free = 5 })
--- lines[1] --> '{"level":"warn","msg":"disk low","free":5}\n'
--- ```
---@class std.log.options
---@field level? "trace"|"debug"|"info"|"warn"|"error"|"off" the lowest level written (default "info")
---@field format? "text"|"json" the text for people, or JSON Lines for machines; `"text"` by default
---@field output? std.fs.file where records go (default fs.stderr)
---@field color? "auto"|boolean colors in text (auto: @std.tty's policy for the output)
---@field modules? table<string, string> a level per logger name ("db", or "db.pool" under it)
---@field time? "utc"|"local"|false the time of each record
---@field clock? fun(): number the current time, in seconds (time.now; for tests)

local config = {
  level = 3,
  format = "text",
  output = fs.stderr,
  color = "auto",
  modules = {},
  time = "utc",
  clock = time.now,
}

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

--- Sets how records are written: level, format, output, colors and time.
---
--- Options not given keep their value. `LUNA_LOG` and `LUNA_LOG_FORMAT` win
--- over `level`, `modules` and `format`. A `modules` table replaces the one
--- set before.
---
--- # Examples
---
--- ```lua
--- # local lines = {}
--- # local output = { write = function(_, text) lines[#lines + 1] = text end, flush = function() end }
--- log.configure({ level = "warn", format = "json", time = false, output = output })
--- log.warn("disk low", { free = 5 })
--- lines[1] --> '{"level":"warn","msg":"disk low","free":5}\n'
--- ```
---
--- With a level for one logger name, and the names under it:
---
--- ```lua
--- # local lines = {}
--- # local output = { write = function(_, text) lines[#lines + 1] = text end, flush = function() end }
--- # log.configure({ level = "warn", format = "text", color = false, time = false, modules = {}, output = output })
--- log.configure({ modules = { db = "debug" } })
--- log.named("db").debug("query")
--- lines[1] --> "DEBUG db: query\n"
--- ```
---
--- # Raises
---
--- Raises for an option that is not in [`std.log.options`], or for a `level`,
--- `format`, `color` or `time` value that is not allowed.
---
--- ```lua should-raise
--- log.configure({ speed = 1 })
--- ```
---@param opts std.log.options the options to set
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

--- Returns `true` if a record at `level` from the logger `name` would be written.
---
--- Use it to skip costly fields: the record is not built when this is `false`.
---
--- # Examples
---
--- ```lua
--- # local lines = {}
--- # local output = { write = function(_, text) lines[#lines + 1] = text end, flush = function() end }
--- # log.configure({ level = "info", format = "text", color = false, time = false, modules = {}, output = output })
--- log.enabled("debug") --> false
--- log.enabled("warn") --> true
--- ```
---
--- ```lua
--- # local function expensive() return {} end
--- if log.enabled("debug") then log.debug("state", {dump = expensive()}) end
--- ```
---
--- # Raises
---
--- Raises if `level` is not a level name.
---
--- ```lua should-raise
--- log.enabled("loud")
--- ```
---@param level "trace"|"debug"|"info"|"warn"|"error" the level to test
---@param name? string the logger's name; its level applies, or the default one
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
  local ok, text = pcall(fmt.inspect, value, { indent = false })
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
    if fields[key] == nil then order[#order + 1] = { key, base[key] } end
  end
  for _, key in ipairs(sorted_keys(fields)) do order[#order + 1] = { key, fields[key] } end
  return order
end

local function timestamp(now)
  if config.time == false then
    return nil
  end
  if config.time == "local" then
    return time.format(now, "%Y-%m-%dT%H:%M:%S.%3f%:z")
  end
  return time.format(now, "%Y-%m-%dT%H:%M:%S.%3fZ", { utc = true })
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
  if stamp then parts[#parts + 1] = paint(stamp, { dim = true }) end
  parts[#parts + 1] = paint(LABELS[level], COLORS[level])
  parts[#parts + 1] = (name and name .. ": " or "") .. msg
  for _, field in ipairs(order) do
    parts[#parts + 1] = paint(tostring(field[1]) .. "=", { dim = true }) .. text_value(field[2])
  end
  return table.concat(parts, " ") .. "\n"
end

local function write_record(level, name, msg, base, fields)
  if #env_problems > 0 then
    local problems = env_problems
    env_problems = {}
    for _, entry in ipairs(problems) do
      write_record(4, "log", "invalid entry in LUNA_LOG or LUNA_LOG_FORMAT ignored", {}, { entry = entry })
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
    fields = { value = fields }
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

--- A logger: writes records at each level, with a name and fields.
---
--- # Examples
---
--- ```lua
--- local db = log.named("db", { pool = "main" })
--- db.name --> "db"
--- ```
---@class std.log.logger
---@field name string? the name, or `nil` for a logger without one
---@field fields table the fields of every record
--- Writes a trace record: the lowest level, for detail that is rarely needed.
---
--- # Examples
---
--- ```lua
--- # local lines = {}
--- # local output = { write = function(_, text) lines[#lines + 1] = text end, flush = function() end }
--- # log.configure({ level = "trace", format = "text", color = false, time = false, modules = {}, output = output })
--- log.named("app").trace("entering", { fn = "load" })
--- lines[1] --> "TRACE app: entering fn=load\n"
--- ```
---@field trace fun(msg: string, fields?: table) writes a trace record
--- Writes a debug record, for what helps while a program is being fixed.
---
--- # Examples
---
--- ```lua
--- # local lines = {}
--- # local output = { write = function(_, text) lines[#lines + 1] = text end, flush = function() end }
--- # log.configure({ level = "debug", format = "text", color = false, time = false, modules = {}, output = output })
--- log.named("app").debug("cache miss", { key = "user:7" })
--- lines[1] --> "DEBUG app: cache miss key=user:7\n"
--- ```
---@field debug fun(msg: string, fields?: table) writes a debug record
--- Writes an info record, for what the person who runs the program should see.
---
--- # Examples
---
--- ```lua
--- # local lines = {}
--- # local output = { write = function(_, text) lines[#lines + 1] = text end, flush = function() end }
--- # log.configure({ level = "info", format = "text", color = false, time = false, modules = {}, output = output })
--- log.named("app").info("started", { port = 8080 })
--- lines[1] --> "INFO  app: started port=8080\n"
--- ```
---@field info fun(msg: string, fields?: table) writes an info record
--- Writes a warning record, for a problem that the program survives.
---
--- # Examples
---
--- ```lua
--- # local lines = {}
--- # local output = { write = function(_, text) lines[#lines + 1] = text end, flush = function() end }
--- # log.configure({ level = "info", format = "text", color = false, time = false, modules = {}, output = output })
--- log.named("app").warn("disk low", { free = 5 })
--- lines[1] --> "WARN  app: disk low free=5\n"
--- ```
---@field warn fun(msg: string, fields?: table) writes a warning record
--- Writes an error record, for a failure that the program reports.
---
--- # Examples
---
--- ```lua
--- # local lines = {}
--- # local output = { write = function(_, text) lines[#lines + 1] = text end, flush = function() end }
--- # log.configure({ level = "info", format = "text", color = false, time = false, modules = {}, output = output })
--- log.named("app").error("disk full", { free = 0 })
--- lines[1] --> "ERROR app: disk full free=0\n"
--- ```
---@field error fun(msg: string, fields?: table) writes an error record
local Logger = {}
Logger.__index = Logger

local function new_logger(name, fields)
  local logger = setmetatable({ name = name, fields = fields }, Logger)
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

--- A logger with more fields on every record. A field given again replaces
--- the logger's.
---
--- # Examples
---
--- ```lua
--- local request = log.named("http"):with({ id = 7 })
--- request.info("done", { status = 200 })
--- ```
---
--- # Raises
---
--- Raises if `fields` is not a table.
---
--- ```lua should-raise
--- log.named("http"):with("id")
--- ```
---@param fields table the fields of every record of this logger
---@return std.log.logger
function Logger:with(fields)
  local merged = copy_fields(self.fields, "with")
  for key, value in pairs(copy_fields(fields, "with")) do merged[key] = value end
  return new_logger(self.name, merged)
end

--- A logger with a name (shown before the message; its level can be set
--- in `modules`) and fields on every record.
---
--- # Examples
---
--- ```lua
--- local db = log.named("db", { pool = "main" })
--- db.debug("query", { sql = "select 1", ms = 12 })
--- ```
---
--- # Raises
---
--- Raises if `name` is not a string.
---
--- ```lua should-raise
--- log.named(1)
--- ```
---@param name string the name shown before the message
---@param fields? table the fields of every record
---@return std.log.logger
function log.named(name, fields)
  if type(name) ~= "string" then
    error(("bad argument #1 to 'named' (string expected, got %s)"):format(type(name)), 2)
  end
  return new_logger(name, copy_fields(fields, "named"))
end

local default = new_logger(nil, {})

--- Writes a trace record through the default logger.
---
--- # Examples
---
--- ```lua
--- # local lines = {}
--- # local output = { write = function(_, text) lines[#lines + 1] = text end, flush = function() end }
--- # log.configure({ level = "trace", format = "text", color = false, time = false, modules = {}, output = output })
--- log.trace("entering", { fn = "load" })
--- lines[1] --> "TRACE entering fn=load\n"
--- ```
---@param msg string the message; a constant text
---@param fields? table the fields of the record
function log.trace(msg, fields) default.trace(msg, fields) end

--- Writes a debug record through the default logger.
---
--- # Examples
---
--- ```lua
--- # local lines = {}
--- # local output = { write = function(_, text) lines[#lines + 1] = text end, flush = function() end }
--- # log.configure({ level = "debug", format = "text", color = false, time = false, modules = {}, output = output })
--- log.debug("cache miss", { key = "user:7" })
--- lines[1] --> "DEBUG cache miss key=user:7\n"
--- ```
---@param msg string the message; a constant text
---@param fields? table the fields of the record
function log.debug(msg, fields) default.debug(msg, fields) end

--- Writes an info record through the default logger.
---
--- # Examples
---
--- ```lua
--- # local lines = {}
--- # local output = { write = function(_, text) lines[#lines + 1] = text end, flush = function() end }
--- # log.configure({ level = "info", format = "text", color = false, time = false, modules = {}, output = output })
--- log.info("server started", { port = 8080 })
--- lines[1] --> "INFO  server started port=8080\n"
--- ```
---@param msg string the message; a constant text
---@param fields? table the fields of the record
function log.info(msg, fields) default.info(msg, fields) end

--- Writes a warning record through the default logger.
---
--- # Examples
---
--- ```lua
--- # local lines = {}
--- # local output = { write = function(_, text) lines[#lines + 1] = text end, flush = function() end }
--- # log.configure({ level = "info", format = "text", color = false, time = false, modules = {}, output = output })
--- log.warn("disk low", { free = 5 })
--- lines[1] --> "WARN  disk low free=5\n"
--- ```
---@param msg string the message; a constant text
---@param fields? table the fields of the record
function log.warn(msg, fields) default.warn(msg, fields) end

--- Writes an error record through the default logger.
---
--- # Examples
---
--- ```lua
--- # local lines = {}
--- # local output = { write = function(_, text) lines[#lines + 1] = text end, flush = function() end }
--- # log.configure({ level = "info", format = "text", color = false, time = false, modules = {}, output = output })
--- log.error("disk full", { free = 0 })
--- lines[1] --> "ERROR disk full free=0\n"
--- ```
---@param msg string the message; a constant text
---@param fields? table the fields of the record
function log.error(msg, fields) default.error(msg, fields) end

--- Makes a logger without a name, with `fields` on every record.
---
--- # Examples
---
--- ```lua
--- # local lines = {}
--- # local output = { write = function(_, text) lines[#lines + 1] = text end, flush = function() end }
--- # log.configure({ level = "info", format = "text", color = false, time = false, modules = {}, output = output })
--- log.with({ request = 7 }).info("done")
--- lines[1] --> "INFO  done request=7\n"
--- ```
---@param fields table the fields of every record of the logger
---@return std.log.logger
function log.with(fields)
  return default:with(fields)
end

return log
