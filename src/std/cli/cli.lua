-- Builds command-line programs, with typed flags, commands, help, completions
-- and prompts.
--
-- A program is an app ([`app`]) with commands. A command has a usage line
-- (`"add <text>"`), its flags and a function that gets a context. Values come
-- from the command line, then the environment, the config files, the defaults
-- and, on a terminal, prompts. [`App:run`] returns the exit code and never
-- exits; [`App:test`] runs the program with its output captured.
--
-- # Examples
--
-- ```lua
-- local cli = require("@std.cli")
-- local app = cli.app("notes", "Keep notes in plain files.")
-- app:command("add <text>", "Add a note", {
--   tag = cli.strings("-t, --tag", "a tag"),
-- }, function(ctx)
--   ctx:print("added %q with %s", ctx.args.text, table.concat(ctx.flags.tag, ", "))
-- end):arg("text", "the note")
-- app:test({"add", "buy milk", "-t", "home", "-t", "shop"}).stdout --> 'added "buy milk" with home, shop\n'
-- app:test({"add"}).code --> 2
-- ```
--
-- # Topics
--
-- ## Programs
-- - [`app`]
-- - [`run`]
-- - [`command`]
-- - [`group`]
-- - [`std.cli.AppOptions`]
--
-- ## Flags
-- - [`flag`]
-- - [`count`]
-- - [`string`]
-- - [`int`]
-- - [`number`]
-- - [`path`]
-- - [`file`]
-- - [`dir`]
-- - [`duration`]
-- - [`choice`]
-- - [`strings`]
-- - [`ints`]
-- - [`paths`]
-- - [`value`]
-- - [`std.cli.FlagOptions`]
-- - [`std.cli.NumberOptions`]
--
-- ## Commands and the context
-- - [`std.cli.App`]
-- - [`std.cli.Group`]
-- - [`std.cli.Command`]
-- - [`std.cli.Node`]
-- - [`std.cli.Context`]
-- - [`std.cli.AnyContext`]
-- - [`std.cli.UsageReport`]
-- - [`std.cli.TestResult`]
--
-- ## Parsing without commands
-- - [`parse`]
-- - [`tokens`]
-- - [`std.cli.ParseError`]
-- - [`std.cli.Token`]
--
-- ## Prompts, spinners and output
-- - [`prompt`]
-- - [`prompt.input`]
-- - [`prompt.number`]
-- - [`prompt.list`]
-- - [`prompt.secret`]
-- - [`prompt.confirm`]
-- - [`prompt.toggle`]
-- - [`prompt.select`]
-- - [`prompt.multiselect`]
-- - [`spinner`]
-- - [`progress`]
-- - [`table`]
-- - [`std.cli.prompt`]
-- - [`std.cli.spinner`]
-- - [`std.cli.progress`]
-- - [`std.cli.TableOptions`]

-- Developer notes: pure Lua over @std.tty, @std.text, @std.fmt, @std.time,
-- @std.fs, @std.env, @std.toml and @std.json. The parser, the help and the
-- completions walk one tree of nodes (groups and commands) in this file. The
-- spec is internals/specs/std-cli.md; the translations are in internal/locales.lua.
local color = require("@std.color")
local env = require("@std.env")
local fmt = require("@std.fmt")
local fs = require("@std.fs")
local i18n = require("@std.i18n")
local json = require("@std.json")
local text = require("@std.text")
local time = require("@std.time")
local toml = require("@std.toml")
local tty = require("@std.tty")

-- Columns of a text (bytes when it is not UTF-8: never nil).
local function text_width(s)
  return tty.width(s) or #s
end

---@class std.cli
local cli = {}

-- Language -------------------------------------------------------------------

-- @std.cli's own text in the user's language (internals/specs/std-i18n.md):
-- English here, translations in internal/locales.lua. While an app runs,
-- its text follows the app's translator (cli.app's `i18n`) or else the
-- locale of the app's environment; outside a run, the process's. The
-- language of a run is kept per @std.async task (when the program loaded
-- it; a coroutine is no key: luna runs a pcall inside a coroutine in a
-- coroutine of its own): tasks running apps at once each keep their own,
-- and a task a command starts speaks the process's.
local CATALOGS = require("@std.cli.internal.locales")
local translators = {}
local MAIN = {}
local running_locales = setmetatable({}, { __mode = "k" }) -- task (or MAIN) -> tags

local function flow()
  local async = package.loaded["@std.async"]
  return async and async._current() or MAIN
end

local function t(message, values)
  local tags = running_locales[flow()] or i18n.locale()
  local key = table.concat(tags, ",")
  local translate = translators[key]
  if not translate then
    translate = i18n.new(CATALOGS, { locale = tags })
    translators[key] = translate
  end
  return translate(message, values)
end

-- Types ------------------------------------------------------------------------

local TRUE = { ["1"] = true, ["true"] = true, yes = true, on = true }
local FALSE = { ["0"] = true, ["false"] = true, no = true, off = true }

-- Each type turns a value from the command line, the environment or a
-- config file (a string, or a decoded value) into the flag's value:
-- -> value | nil, reason
local TYPES = {}

TYPES.string = {
  placeholder = "value",
  parse = function(raw)
    if type(raw) == "string" then return raw end
    if type(raw) == "number" or type(raw) == "boolean" then return tostring(raw) end
    return nil, t("a string expected")
  end,
}

TYPES.boolean = {
  parse = function(raw)
    if type(raw) == "boolean" then return raw end
    local lower = tostring(raw):lower()
    if TRUE[lower] then return true end
    if FALSE[lower] then return false end
    return nil, t("{value} is not a boolean (true or false)", { value = ("%q"):format(tostring(raw)) })
  end,
}

TYPES.count = {
  parse = function(raw)
    local n = tonumber(raw)
    if not n or n < 0 or n % 1 ~= 0 then
      return nil,
        t("{value} is not a count", { value = ("%q"):format(tostring(raw)) })
    end
    return n
  end,
}

local function bounded(n, spec, raw, kind)
  if spec.min and n < spec.min then
    return nil, t("{value} is less than {min}", { value = tostring(raw), min = tostring(spec.min) })
  end
  if spec.max and n > spec.max then
    return nil, t("{value} is more than {max}", { value = tostring(raw), max = tostring(spec.max) })
  end
  return n
end

TYPES.int = {
  placeholder = "int",
  parse = function(raw, spec)
    local n = tonumber(tostring(raw))
    if not n or n % 1 ~= 0 or tostring(raw):find("[^%d+-]") then
      return nil, t("{value} is not an integer", { value = ("%q"):format(tostring(raw)) })
    end
    return bounded(n, spec, raw)
  end,
}

TYPES.number = {
  placeholder = "number",
  parse = function(raw, spec)
    local n = tonumber(tostring(raw))
    if not n or n ~= n then return nil, t("{value} is not a number", { value = ("%q"):format(tostring(raw)) }) end
    return bounded(n, spec, raw)
  end,
}

local function expand_home(path)
  local home = env.home()
  if home and (path == "~" or path:sub(1, 2) == "~/") then
    return home .. path:sub(2)
  end
  return path
end

TYPES.path = {
  placeholder = "path",
  parse = function(raw)
    if type(raw) ~= "string" then return nil, t("a path expected") end
    return expand_home(raw)
  end,
}

TYPES.file = {
  placeholder = "file",
  parse = function(raw)
    if type(raw) ~= "string" then return nil, t("a path expected") end
    local path = expand_home(raw)
    if not fs.is_file(path) then return nil, t("no such file: {path}", { path = raw }) end
    return path
  end,
}

TYPES.dir = {
  placeholder = "dir",
  parse = function(raw)
    if type(raw) ~= "string" then return nil, t("a path expected") end
    local path = expand_home(raw)
    if not fs.is_dir(path) then return nil, t("no such directory: {path}", { path = raw }) end
    return path
  end,
}

TYPES.duration = {
  placeholder = "duration",
  parse = function(raw)
    if type(raw) == "number" then return raw end
    local seconds = time.parse_duration(tostring(raw))
    if not seconds then
      return nil,
        t("{value} is not a duration (1h30m, 2.5s…)", { value = ("%q"):format(tostring(raw)) })
    end
    return seconds
  end,
}

-- The closest candidate, as Cobra suggests: at most 2 edits away (on the
-- names, without dashes), or one the word starts.
local function suggest(word, candidates)
  local bare = word:gsub("^%-+", "")
  local best, best_distance = nil, math.huge
  for _, candidate in ipairs(candidates) do
    local name = candidate:gsub("^%-+", "")
    local distance = text.levenshtein(bare, name) or math.huge
    if bare ~= "" and name:sub(1, #bare) == bare then distance = math.min(distance, 1) end
    if distance <= 2 and distance < #name and distance < best_distance then
      best, best_distance = candidate, distance
    end
  end
  return best
end

TYPES.choice = {
  parse = function(raw, spec)
    raw = tostring(raw)
    for _, allowed in ipairs(spec.values) do
      if allowed == raw then return raw end
    end
    local hint = suggest(raw, spec.values)
    return nil, t("{value} is not one of {values}{hint}", {
      value = ("%q"):format(raw),
      values = table.concat(spec.values, ", "),
      hint = hint and t(" (did you mean {name}?)", { name = hint }) or "",
    })
  end,
}

TYPES.value = {
  placeholder = "value",
  parse = function(raw, spec)
    local ok, value, reason = pcall(spec.parse, tostring(raw))
    if not ok then return nil, tostring(value) end
    if value == nil then return nil, reason or t("{value} is not valid", { value = ("%q"):format(tostring(raw)) }) end
    return value
  end,
}

-- One value of a flag or argument; lists convert each item.
local function convert(spec, raw)
  local kind = TYPES[spec.type]
  return kind.parse(raw, spec)
end

-- Flags and arguments ------------------------------------------------------------

---The options that every flag constructor takes; all of them are optional.
---@class std.cli.FlagOptions
---@field default? any the value when the flag is not given anywhere
---@field env? string an environment variable read when the flag is not given
---@field required? boolean the command needs it, from any source
---@field prompt? boolean|string ask for it on a terminal when it has no value (the question, or the help)
---@field secret? boolean a secret: not echoed when asked, its default not shown
---@field hidden? boolean left out of the help and completions
---@field inherit? boolean `false`: a flag of this node only, not of the commands under it (default true)
---@field deprecated? string accepted, with this warning
---@field placeholder? string the value's name in the help (`--out <file>`)
---Candidates for the flag's value in shell completion.
---
---A function of the word typed so far, which returns them:
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:command("open", "Open a note", {
---  name = cli.string("-n, --name", "the note", {complete = function(prefix) return {"milk", "bread"} end}),
---}, function(ctx) ctx:print("%s", ctx.flags.name) end)
---app:test({"__complete", "open", "--name", ""}).stdout --> "bread\nmilk\n:none\n"
---```
---@field complete? fun(prefix: string): string[] candidates for shell completion

---The options of a number flag: the [`std.cli.FlagOptions`] and a range.
---@class std.cli.NumberOptions: std.cli.FlagOptions
---@field min? number the smallest value allowed
---@field max? number the largest value allowed

local FLAG_OPTIONS = {
  default = true,
  env = true,
  required = true,
  prompt = true,
  secret = true,
  hidden = true,
  deprecated = true,
  placeholder = true,
  complete = true,
  min = true,
  max = true,
  inherit = true,
}

local Flag = {}
Flag.__index = Flag

-- "-t, --tag" -> "t", "tag"
local function flag_names(names, func)
  if type(names) ~= "string" then
    error(("bad argument #1 to '%s' (names like \"-t, --tag\" expected)"):format(func), 3)
  end
  local short, long
  for part in names:gmatch("[^,%s]+") do
    if part:match("^%-%-[%w][%w_-]*$") and not long then
      long = part:sub(3)
    elseif part:match("^%-[%w]$") and not short then
      short = part:sub(2)
    else
      error(("cli.%s: invalid flag name %q in %q"):format(func, part, names), 3)
    end
  end
  if not short and not long then
    error(("cli.%s: no flag name in %q"):format(func, names), 3)
  end
  return short, long
end

local function new_flag(kind, func, names, help, opts, extra)
  if help ~= nil and type(help) ~= "string" then
    error(("bad argument #2 to '%s' (string expected, got %s)"):format(func, type(help)), 3)
  end
  opts = opts or {}
  if type(opts) ~= "table" then
    error(("bad argument #3 to '%s' (table expected, got %s)"):format(func, type(opts)), 3)
  end
  for key in pairs(opts) do
    if not FLAG_OPTIONS[key] then
      error(("cli.%s: unknown option '%s'"):format(func, tostring(key)), 3)
    end
  end
  local flag = setmetatable({ type = kind, help = help or "" }, Flag)
  flag.short, flag.long = flag_names(names, func)
  for key, value in pairs(opts) do flag[key] = value end
  for key, value in pairs(extra or {}) do flag[key] = value end
  return flag
end

-- The constructors are annotated with the type of the value the flag
-- gives, not with what they return (a flag spec): that is how LuaLS knows
-- `ctx.flags.<name>`'s type from the table of flags.
---@diagnostic disable: return-type-mismatch

---A boolean flag: `--force` is true, `--no-force` is false (default false).
---
---# Examples
---
---```lua
---local flags = {force = cli.flag("-f, --force", "overwrite files")}
---cli.parse({"-f"}, flags).flags.force --> true
---cli.parse({}, flags).flags.force --> false
---```
---
---With a default of true, `--no-force` turns the flag off:
---
---```lua
---local flags = {color = cli.flag("--color", "color the output", {default = true})}
---cli.parse({"--no-color"}, flags).flags.color --> false
---cli.parse({}, flags).flags.color --> true
---```
---@param names string the short name, the long one, or both: `"-f, --force"`
---@param help string what the flag does, for the help
---@param opts? std.cli.FlagOptions
---@return boolean
function cli.flag(names, help, opts) return new_flag("boolean", "flag", names, help, opts) end

---A counted flag: `-vvv` is 3 (default 0).
---
---# Examples
---
---```lua
---local flags = {verbose = cli.count("-v, --verbose", "more output")}
---cli.parse({"-vvv"}, flags).flags.verbose --> 3
---```
---@param names string the short name, the long one, or both
---@param help string what the flag does, for the help
---@param opts? std.cli.FlagOptions
---@return integer
function cli.count(names, help, opts) return new_flag("count", "count", names, help, opts) end

---A text flag (default none).
---
---# Examples
---
---```lua
---local flags = {name = cli.string("-n, --name", "who to greet", {default = "world"})}
---cli.parse({"--name", "ada"}, flags).flags.name --> "ada"
---cli.parse({}, flags).flags.name --> "world"
---```
---@param names string the short name, the long one, or both
---@param help string what the flag does, for the help
---@param opts? std.cli.FlagOptions
---@return string
function cli.string(names, help, opts) return new_flag("string", "string", names, help, opts) end

---An integer flag, with the bounds `min` and `max` (see [`std.cli.NumberOptions`]).
---
---# Examples
---
---```lua
---local flags = {port = cli.int("-p, --port", "port to listen on", {default = 8080, min = 1, max = 65535})}
---cli.parse({"-p", "9000"}, flags).flags.port --> 9000
---local r, err = cli.parse({"--port", "0"}, flags)
---r --> nil
---err.kind --> "invalid"
---```
---@param names string the short name, the long one, or both
---@param help string what the flag does, for the help
---@param opts? std.cli.NumberOptions
---@return integer
function cli.int(names, help, opts) return new_flag("int", "int", names, help, opts) end

---A number flag, with the bounds `min` and `max` (see [`std.cli.NumberOptions`]).
---
---# Examples
---
---```lua
---local flags = {ratio = cli.number("--ratio", "the ratio", {default = 0.5})}
---cli.parse({"--ratio", "0.25"}, flags).flags.ratio --> 0.25
---cli.parse({}, flags).flags.ratio --> 0.5
---```
---@param names string the short name, the long one, or both
---@param help string what the flag does, for the help
---@param opts? std.cli.NumberOptions
---@return number
function cli.number(names, help, opts) return new_flag("number", "number", names, help, opts) end

---A path, with a leading `~` expanded to the home directory.
---
---# Examples
---
---```lua
---local flags = {out = cli.path("-o, --out", "where to write", {default = "out.txt"})}
---cli.parse({"-o", "notes/a.txt"}, flags).flags.out --> "notes/a.txt"
---cli.parse({}, flags).flags.out --> "out.txt"
---```
---@param names string the short name, the long one, or both
---@param help string what the flag does, for the help
---@param opts? std.cli.FlagOptions
---@return string
function cli.path(names, help, opts) return new_flag("path", "path", names, help, opts) end

---A path to a file that must exist.
---
---# Examples
---
---```lua
---local fs = require("@std.fs")
---assert(fs.write("notes.txt", "buy milk\n"))
---local flags = {input = cli.file("--input", "the notes")}
---cli.parse({"--input", "notes.txt"}, flags).flags.input --> "notes.txt"
---local r, err = cli.parse({"--input", "missing.txt"}, flags)
---err.kind --> "invalid"
---```
---@param names string the short name, the long one, or both
---@param help string what the flag does, for the help
---@param opts? std.cli.FlagOptions
---@return string
function cli.file(names, help, opts) return new_flag("file", "file", names, help, opts) end

---A path to a directory that must exist.
---
---# Examples
---
---```lua
---local fs = require("@std.fs")
---assert(fs.mkdir("notes"))
---local flags = {dir = cli.dir("--dir", "where notes live")}
---cli.parse({"--dir", "notes"}, flags).flags.dir --> "notes"
---```
---@param names string the short name, the long one, or both
---@param help string what the flag does, for the help
---@param opts? std.cli.FlagOptions
---@return string
function cli.dir(names, help, opts) return new_flag("dir", "dir", names, help, opts) end

---A duration in seconds, written `90`, `1m30s` or `2.5h`.
---
---# Examples
---
---```lua
---local flags = {timeout = cli.duration("--timeout", "give up after", {default = 30})}
---cli.parse({"--timeout", "1m30s"}, flags).flags.timeout --> 90
---cli.parse({}, flags).flags.timeout --> 30
---```
---@param names string the short name, the long one, or both
---@param help string what the flag does, for the help
---@param opts? std.cli.FlagOptions
---@return number seconds
function cli.duration(names, help, opts) return new_flag("duration", "duration", names, help, opts) end

---One of `values`: the help lists them, and any other value is a usage error.
---
---# Examples
---
---```lua
---local flags = {format = cli.choice("--format", "output format", {"text", "json"}, {default = "text"})}
---cli.parse({"--format", "json"}, flags).flags.format --> "json"
---local r, err = cli.parse({"--format", "yaml"}, flags)
---err.kind --> "invalid"
---```
---@param names string the short name, the long one, or both
---@param help string what the flag does, for the help
---@param values string[] the values allowed, in the order the help lists them
---@param opts? std.cli.FlagOptions
---@return string
function cli.choice(names, help, values, opts)
  if type(values) ~= "table" or #values == 0 then
    error("bad argument #3 to 'choice' (a list of values expected)", 2)
  end
  return new_flag("choice", "choice", names, help, opts, { values = values })
end

---A flag that can be given several times: a list of strings (default empty). From the environment, the
---values are comma-separated.
---
---# Examples
---
---```lua
---local flags = {tag = cli.strings("-t, --tag", "a tag")}
---cli.parse({"-t", "a", "-t", "b"}, flags).flags.tag --> {"a", "b"}
---cli.parse({}, flags).flags.tag --> {}
---```
---@param names string the short name, the long one, or both
---@param help string what the flag does, for the help
---@param opts? std.cli.FlagOptions
---@return string[]
function cli.strings(names, help, opts) return new_flag("string", "strings", names, help, opts, { list = true }) end

---A flag that can be given several times, for integers.
---
---# Examples
---
---```lua
---local flags = {n = cli.ints("-n", "a number")}
---cli.parse({"-n", "1", "-n", "2"}, flags).flags.n --> {1, 2}
---```
---@param names string the short name, the long one, or both
---@param help string what the flag does, for the help
---@param opts? std.cli.NumberOptions
---@return integer[]
function cli.ints(names, help, opts) return new_flag("int", "ints", names, help, opts, { list = true }) end

---A flag that can be given several times, for paths (`~` expanded).
---
---# Examples
---
---```lua
---local flags = {src = cli.paths("--src", "a source")}
---cli.parse({"--src", "a.txt", "--src", "b.txt"}, flags).flags.src --> {"a.txt", "b.txt"}
---```
---@param names string the short name, the long one, or both
---@param help string what the flag does, for the help
---@param opts? std.cli.FlagOptions
---@return string[]
function cli.paths(names, help, opts) return new_flag("path", "paths", names, help, opts, { list = true }) end

---A flag of your own type: `parse` turns the text into the value.
---
---`parse` returns `nil, reason` for a wrong text, and the flag has the type that `parse` returns.
---
---# Examples
---
---```lua
---local flags = {level = cli.value("--level", "a level", function(text)
---  if text == "low" or text == "high" then return text end
---  return nil, "low or high expected"
---end)}
---cli.parse({"--level", "high"}, flags).flags.level --> "high"
---local r, err = cli.parse({"--level", "mid"}, flags)
---err.kind --> "invalid"
---```
---@generic T
---@param names string the short name, the long one, or both
---@param help string what the flag does, for the help
---@param parse fun(text: string): T?, string?
---@param opts? std.cli.FlagOptions
---@return T
function cli.value(names, help, parse, opts)
  if type(parse) ~= "function" then
    error("bad argument #3 to 'value' (function expected)", 2)
  end
  return new_flag("value", "value", names, help, opts, { parse = parse })
end

---@diagnostic enable: return-type-mismatch

-- Usage strings: "add <text> [more]..." -> name, argument specs.
local ARG_TYPES = { string = true, int = true, number = true, path = true, file = true, dir = true, duration = true }

local function parse_usage(usage, func)
  if type(usage) ~= "string" then
    error(("bad argument #1 to '%s' (string expected, got %s)"):format(func, type(usage)), 4)
  end
  local words = {}
  for word in usage:gmatch("%S+") do words[#words + 1] = word end
  local name = words[1]
  if not name or not name:match("^[%w][%w_.+-]*$") then
    error(("cli.%s: %q must start with the command's name"):format(func, usage), 4)
  end
  local args, optional_seen = {}, false
  for i = 2, #words do
    local word = words[i]
    local open, inner, close, many = word:match("^([<%[])([^>%]]+)([>%]])(%.?%.?%.?)$")
    if not open or (open == "<") ~= (close == ">") or (many ~= "" and many ~= "...") then
      error(("cli.%s: %q: invalid argument %q (<name>, [name], <name:type>, <name>...)"):format(
        func, usage, word), 4)
    end
    local arg_name, kind = inner:match("^([%w_-]+):?(.*)$")
    if not arg_name then
      error(("cli.%s: %q: invalid argument name in %q"):format(func, usage, word), 4)
    end
    local spec = { name = arg_name, optional = open == "[", many = many == "...", type = "string", help = "" }
    if kind:find("|", 1, true) then
      spec.type, spec.values = "choice", {}
      for value in kind:gmatch("[^|]+") do spec.values[#spec.values + 1] = value end
    elseif kind ~= "" then
      if not ARG_TYPES[kind] then
        error(("cli.%s: %q: unknown type %q (%s, or a|b|c)"):format(func, usage, kind,
          "string, int, number, path, file, dir, duration"), 4)
      end
      spec.type = kind
    end
    if spec.optional then
      optional_seen = true
    elseif optional_seen then
      error(("cli.%s: %q: <%s> comes after an optional argument"):format(func, usage, arg_name), 4)
    end
    if args[#args] and args[#args].many then
      error(("cli.%s: %q: only the last argument can take many values"):format(func, usage), 4)
    end
    args[#args + 1] = spec
  end
  return name, args
end

-- The default theme: the look of luna's Go prototype (bold colored
-- headings, commands in bright blue, descriptions in italic gray).
local DEFAULT_THEME = {
  usage = { fg = "cyan", bold = true },
  heading = { fg = "green", bold = true },
  options = { fg = "magenta", bold = true },
  examples = { fg = "yellow", bold = true },
  command = { fg = "bright_blue" },
  flag = { fg = "bright_blue" },
  description = { fg = 245, italic = true },
  env = { fg = "magenta", bold = true },
  error = { fg = "red", bold = true },
}

-- Commands and groups -------------------------------------------------------------

---What a command's function receives: its flags, its arguments and its methods.
---@class std.cli.Context
---@field args table<string, any> the arguments by name (`<file>...` is a list)
---@field rest string[] the arguments of a passthrough command, as given
---@field command string[] the command's path (`{"remote", "add"}`)
---@field app std.cli.App the program that runs the command
---@field package sources table<string, string>
---@field package node std.cli.Node
---@field package io table
local Context = {}
Context.__index = Context

---A context whose flags LuaLS does not know (hooks).
---@alias std.cli.AnyContext std.cli.Context|{flags: table<string, any>}

-- A command or a group. Fields are internal: use the methods.
---A command or a group in the tree, with its hooks and checks.
---@class std.cli.Node
---@field package name string
---@field package description string
---@field package aliases string[]
---@field package examples table[]
---@field package rules table[]
---@field package checks function[]
---@field package before_hooks function[]
---@field package after_hooks function[]
---@field package flag_specs table<string, table>
---@field package parent std.cli.Group?
---@field package is_hidden boolean?
---@field package deprecation string?
---@field package section_title string?
---@field package epilog_text string?
---@field package env_vars table[]
---@field package children table<string, std.cli.Node>?
---@field package order std.cli.Node[]?
---@field package args table[]?
---@field package run_fn function?
---@field package usage string?
---@field package is_passthrough boolean?
local Node = {}
Node.__index = Node

---A command: a usage line, its flags and its function. See [`command`].
---@class std.cli.Command: std.cli.Node
---@field package is_passthrough boolean?
local Command = setmetatable({}, { __index = Node })
Command.__index = Command

---A group of commands, such as `notes remote`. See [`group`].
---@class std.cli.Group: std.cli.Node
local Group = setmetatable({}, { __index = Node })
Group.__index = Group

---The program that [`app`] makes: a group of commands and flags.
---@class std.cli.App: std.cli.Group
---@field package version string?
---@field package completion_enabled boolean
---@field package config_files string[]?
---@field package validated boolean?
---@field package theme table|false|nil
---@field package styles table?
---@field package i18n std.i18n.translator?
---@field package report fun(err: std.cli.UsageReport, io: table): boolean?
local App = setmetatable({}, { __index = Group })
App.__index = App

local function check_flags(flags, func)
  if flags == nil then return {} end
  if type(flags) ~= "table" then
    error(("bad argument to '%s' (a table of flags expected, got %s)"):format(func, type(flags)), 4)
  end
  for key, flag in pairs(flags) do
    if type(key) ~= "string" or getmetatable(flag) ~= Flag then
      error(("%s: flags[%s] is not a flag (cli.flag, cli.int…)"):format(func, tostring(key)), 4)
    end
  end
  return flags
end

local function new_node(class, name, description)
  return setmetatable({
    name = name,
    description = description or "",
    flag_specs = {},
    aliases = {},
    examples = {},
    env_vars = {},
    rules = {},
    checks = {},
    before_hooks = {},
    after_hooks = {},
  }, class)
end

local function new_command(func, usage, description, flags, run)
  if type(flags) == "function" and run == nil then
    flags, run = nil, flags
  end
  if type(run) ~= "function" then
    error(("bad argument to '%s' (the command's function expected)"):format(func), 3)
  end
  local name, args = parse_usage(usage, func)
  local command = new_node(Command, name, description)
  command.args, command.run_fn, command.usage = args, run, usage
  command.flag_specs = check_flags(flags, func)
  return command
end

---Returns a command: a usage line, a description, its flags and its function.
---
---A usage line names the arguments: `"add <text> [more]..."`, `<name:int>` for a type, and `<kind:a|b>` for choices. LuaLS knows the type of each `ctx.flags` field from the flags.
---
---# Examples
---
---```lua
---local add = cli.command("add <text>", "Add a note", {
---  tag = cli.strings("-t, --tag", "a tag"),
---}, function(ctx)
---  ctx:print("%q tagged %s", ctx.args.text, table.concat(ctx.flags.tag, ", "))
---end)
---local app = cli.app("notes", "Keep notes.")
---app:add(add)
---app:test({"add", "milk", "-t", "home"}).stdout --> '"milk" tagged home\n'
---```
---@generic F
---@param usage string
---@param description string
---@param flags F
---@param run fun(ctx: std.cli.Context|{flags: F}): integer|boolean|nil
---@return std.cli.Command
---@overload fun(usage: string, description: string, run: fun(ctx: std.cli.AnyContext): integer|boolean|nil): std.cli.Command
function cli.command(usage, description, flags, run)
  return new_command("command", usage, description, flags, run)
end

---Returns a group of commands, to add to an app or to another group.
---
---# Examples
---
---```lua
---local remote = cli.group("remote", "Manage remotes")
---remote:command("add <name>", "Add a remote", function(ctx) ctx:print("added %s", ctx.args.name) end)
---local app = cli.app("notes", "Keep notes.")
---app:add(remote)
---app:test({"remote", "add", "origin"}).stdout --> "added origin\n"
---```
---
---# Raises
---
---Raises if `name` is not a command name.
---@param name string the name, as the command line writes it
---@param description string what the group is for
---@return std.cli.Group group
function cli.group(name, description)
  if type(name) ~= "string" or not name:match("^[%w][%w_.+-]*$") then
    error("bad argument #1 to 'group' (a command name expected)", 2)
  end
  local group = new_node(Group, name, description)
  group.children, group.order = {}, {}
  return group
end

---Adds commands and groups that were made elsewhere.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:add(cli.command("list", "List notes", function(ctx) ctx:print("list") end))
---app:test({"list"}).stdout --> "list\n"
---```
---
---# Raises
---
---Raises if an argument is not a command or a group, if it already has a parent, or if the group already
---has a command with its name.
---@param ... std.cli.Command|std.cli.Group
---@return std.cli.Group self
function Group:add(...)
  for i = 1, select("#", ...) do
    local child = select(i, ...)
    local class = getmetatable(child)
    if class ~= Command and class ~= Group then
      error(("bad argument #%d to 'add' (a command or a group expected)"):format(i), 2)
    end
    if child.parent then
      error(("Group:add: %s is already in %s"):format(child.name, child.parent.name), 2)
    end
    if self.children[child.name] then
      error(("Group:add: %s already has a command %s"):format(self.name, child.name), 2)
    end
    child.parent = self
    self.children[child.name] = child
    self.order[#self.order + 1] = child
  end
  return self
end

---Adds a command to this group (see [`command`]) and returns it.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:command("list", "List notes", function(ctx) ctx:print("list") end):alias("ls")
---app:test({"ls"}).stdout --> "list\n"
---```
---@generic F
---@param usage string
---@param description string
---@param flags F
---@param run fun(ctx: std.cli.Context|{flags: F}): integer|boolean|nil
---@return std.cli.Command
---@overload fun(self: std.cli.Group, usage: string, description: string, run: fun(ctx: std.cli.AnyContext): integer|boolean|nil): std.cli.Command
function Group:command(usage, description, flags, run)
  local command = new_command("command", usage, description, flags, run)
  self:add(command)
  return command
end

---Adds a group of commands to this group, and returns that group.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---local remote = app:group("remote", "Manage remotes")
---remote:command("list", "List remotes", function(ctx) ctx:print("origin") end)
---app:test({"remote", "list"}).stdout --> "origin\n"
---```
---@param name string
---@param description string
---@return std.cli.Group group
function Group:group(name, description)
  local group = cli.group(name, description)
  self:add(group)
  return group
end

---Flags that this group and every command under it accept.
---
---`notes -v add` and `notes add -v` both work.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:flags {verbose = cli.count("-v, --verbose", "more output")}
---app:command("list", "List notes", function(ctx) ctx:print("%d", ctx.flags.verbose) end)
---app:test({"list", "-vv"}).stdout --> "2\n"
---```
---
---# Raises
---
---Raises if a flag key is declared twice in the group.
---@param flags table<string, any>
---@return std.cli.Group self
function Group:flags(flags)
  for key, flag in pairs(check_flags(flags, "flags")) do
    if self.flag_specs[key] then error(("Group:flags: %s is declared twice"):format(key), 2) end
    self.flag_specs[key] = flag
  end
  return self
end

---Other names for this command or group: each one runs it too.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:command("list", "List notes", function(ctx) ctx:print("list") end):alias("ls")
---app:test({"ls"}).stdout --> "list\n"
---```
---@param ... string
---@generic T: std.cli.Node
---@param self T
---@return T
function Node:alias(...)
  local node = self --[[@as std.cli.Node]]
  for i = 1, select("#", ...) do node.aliases[#node.aliases + 1] = select(i, ...) end
  return self
end

---Leaves it out of the help and of the completions; it still runs.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:command("debug", "Debug", function(ctx) ctx:print("debugging") end):hidden()
---app:test({"debug"}).stdout --> "debugging\n"
---```
---@generic T: std.cli.Node
---@param self T
---@return T
function Node:hidden()
  local node = self --[[@as std.cli.Node]]
  node.is_hidden = true
  return self
end

---Marks it as deprecated: it runs, and its warning goes to stderr.
---
---It is also left out of the help.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:command("ls", "List notes", function(ctx) ctx:print("list") end):deprecated("use list")
---app:test({"ls"}).stderr:find("use list", 1, true) ~= nil --> true
---```
---@param message string the warning, shown after the command's name
---@generic T: std.cli.Node
---@param self T
---@return T
function Node:deprecated(message)
  local node = self --[[@as std.cli.Node]]
  node.deprecation = message
  return self
end

---An example for the help: a command line and what it does.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:command("add <text>", "Add a note", function(ctx) end):example("notes add 'buy milk'", "a note")
---app:help({"add"}):find("buy milk", 1, true) ~= nil --> true
---```
---@param line string the command line, as the user types it
---@param description? string what it does
---@generic T: std.cli.Node
---@param self T
---@return T
function Node:example(line, description)
  local node = self --[[@as std.cli.Node]]
  node.examples[#node.examples + 1] = { line, description }
  return self
end

---Lists the command under a help section with this heading.
---
---The heading is written as it is; the default is "Commands".
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:command("sync", "Sync notes", function(ctx) end):section("Remote commands")
---app:help():find("Remote commands", 1, true) ~= nil --> true
---```
---@param title string the heading, exactly as the help shows it
---@generic T: std.cli.Node
---@param self T
---@return T
function Node:section(title)
  local node = self --[[@as std.cli.Node]]
  node.section_title = title
  return self
end

---A paragraph at the end of the help, for notes or links.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:epilog("Report bugs at example.org.")
---app:help():find("example.org", 1, true) ~= nil --> true
---```
---@generic T: std.cli.Node
---@param self T
---@param text string the paragraph
---@return T
function Node:epilog(text)
  local node = self --[[@as std.cli.Node]]
  node.epilog_text = text
  return self
end

---An environment variable that the command, or the program, reads.
---
---The help lists it in its environment section. A flag's own `env` is shown with the flag.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:env("NOTES_EDITOR", "the editor for `notes edit`")
---app:help():find("NOTES_EDITOR", 1, true) ~= nil --> true
---```
---@generic T: std.cli.Node
---@param self T
---@param name string the variable's name
---@param help string what the variable does
---@return T
function Node:env(name, help)
  local node = self --[[@as std.cli.Node]]
  if type(name) ~= "string" or type(help) ~= "string" then
    error("bad arguments to 'env' (a name and a help text expected)", 2)
  end
  node.env_vars[#node.env_vars + 1] = { name, help }
  return self
end

---Runs `fn(ctx)` before the command. On a group, it runs before every command under it, outer groups first.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:command("list", "List notes", function(ctx) ctx:print("list") end)
---  :before(function(ctx) ctx:print("before") end)
---app:test({"list"}).stdout --> "before\nlist\n"
---```
---@param fn fun(ctx: std.cli.AnyContext)
---@generic T: std.cli.Node
---@param self T
---@return T
function Node:before(fn)
  local node = self --[[@as std.cli.Node]]
  node.before_hooks[#node.before_hooks + 1] = fn
  return self
end

---Runs `fn(ctx, code)` after the command, also when the command failed. Inner commands run their hooks first.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:command("list", "List notes", function(ctx) ctx:print("list") end)
---  :after(function(ctx, code) ctx:print("after %d", code) end)
---app:test({"list"}).stdout --> "list\nafter 0\n"
---```
---@param fn fun(ctx: std.cli.AnyContext, code: integer)
---@generic T: std.cli.Node
---@param self T
---@return T
function Node:after(fn)
  local node = self --[[@as std.cli.Node]]
  node.after_hooks[#node.after_hooks + 1] = fn
  return self
end

---At most one of these flags can be given: the keys of the flags table.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:command("export", "Export notes", {
---  json = cli.flag("--json", "as JSON"),
---  text = cli.flag("--text", "as text"),
---}, function(ctx) ctx:print("exported") end):exclusive("json", "text")
---app:test({"export", "--json", "--text"}).code --> 2
---```
---@param ... string the keys of the flags
---@generic T: std.cli.Node
---@param self T
---@return T
function Node:exclusive(...)
  local node = self --[[@as std.cli.Node]]
  node.rules[#node.rules + 1] = { kind = "exclusive", ... }
  return self
end

---All of these flags are given, or none of them.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:command("sync", "Sync notes", {
---  user = cli.string("--user", "the user"),
---  token = cli.string("--token", "the token"),
---}, function(ctx) ctx:print("synced") end):together("user", "token")
---app:test({"sync", "--user", "ada"}).code --> 2
---```
---@param ... string the keys of the flags
---@generic T: std.cli.Node
---@param self T
---@return T
function Node:together(...)
  local node = self --[[@as std.cli.Node]]
  node.rules[#node.rules + 1] = { kind = "together", ... }
  return self
end

---At least one of these flags is given; with `exclusive`, exactly one.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:command("export", "Export notes", {
---  json = cli.flag("--json", "as JSON"),
---  text = cli.flag("--text", "as text"),
---}, function(ctx) ctx:print("exported") end):one_required("json", "text")
---app:test({"export"}).code --> 2
---```
---@param ... string the keys of the flags
---@generic T: std.cli.Node
---@param self T
---@return T
function Node:one_required(...)
  local node = self --[[@as std.cli.Node]]
  node.rules[#node.rules + 1] = { kind = "one_required", ... }
  return self
end

---A check of the values together, run after the flags are read.
---
---`fn(ctx)` returns `true`, or `nil` and a message for a usage error.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:command("range", "Show a range", {
---  from = cli.int("--from", "the first", {default = 0}),
---  to = cli.int("--to", "the last", {default = 9}),
---}, function(ctx) ctx:print("ok") end):check(function(ctx)
---  if ctx.flags.from <= ctx.flags.to then return true end
---  return nil, "--from is after --to"
---end)
---app:test({"range", "--from", "1", "--to", "5"}).stdout --> "ok\n"
---app:test({"range", "--from", "5", "--to", "1"}).code --> 2
---```
---@param fn fun(ctx: std.cli.AnyContext): boolean?, string?
---@generic T: std.cli.Node
---@param self T
---@return T
function Node:check(fn)
  local node = self --[[@as std.cli.Node]]
  node.checks[#node.checks + 1] = fn
  return self
end

---The help of an argument of the usage line.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:command("add <text>", "Add a note", function(ctx) ctx:print("%s", ctx.args.text) end):arg("text", "the note")
---app:help({"add"}):find("the note", 1, true) ~= nil --> true
---```
---
---# Raises
---
---Raises if the command has no argument with that name.
---@param name string the argument's name, as the usage line writes it
---@param help string what the argument is
---@return std.cli.Command self
function Command:arg(name, help)
  for _, spec in ipairs(self.args) do
    if spec.name == name then
      spec.help = help
      return self
    end
  end
  error(("Command:arg: %s has no argument %s"):format(self.name, tostring(name)), 2)
end

---The candidates for an argument's shell completion.
---
---A list, or a function of the word typed so far.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:command("open <name>", "Open a note", function(ctx) end):complete("name", {"milk", "bread"})
---app:test({"__complete", "open", ""}).stdout --> "bread\nmilk\n:none\n"
---```
---
---# Raises
---
---Raises if the command has no argument with that name.
---@param name string the argument's name, as the usage line writes it
---@param complete string[]|fun(prefix: string): string[] the candidates, or the function that gives them
---@return std.cli.Command self
function Command:complete(name, complete)
  for _, spec in ipairs(self.args) do
    if spec.name == name then
      spec.complete = type(complete) == "table" and function() return complete end or complete
      return self
    end
  end
  error(("Command:complete: %s has no argument %s"):format(self.name, tostring(name)), 2)
end

---Everything after the command's name goes to `ctx.rest` as it was given, not parsed. Use it for a command
---that hands its arguments to another program.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:command("exec", "Run a tool", function(ctx) ctx:print("%s", table.concat(ctx.rest, " ")) end):passthrough()
---app:test({"exec", "-a", "b", "--c"}).stdout --> "-a b --c\n"
---```
---@return std.cli.Command self
function Command:passthrough()
  self.is_passthrough = true
  return self
end

---A usage error, as an app's `report` gets it.
---@class std.cli.UsageReport
---@field kind string "unknown_flag", "unknown_command", "missing_argument", "missing_value", "invalid", "conflict", "missing_flag", "unexpected_argument", "config", "missing_command", "check"
---@field message string the message, in the run's language
---@field command string the command's full name ("notes add")
---@field suggestion? string what was probably meant (a flag or a command)
---@field usage string "Run '<command> --help' for usage.", in the run's language
---@field help? string the group's help (a missing command)

---The options of [`app`]; all of them are optional.
---@class std.cli.AppOptions
---@field version? string `--version` prints `<name> <version>`
---@field config? string|string[] config files read in order (TOML or JSON by extension); adds `--config <file>`
---@field completion? boolean the `completion` command (default true)
---@field theme? table<string, std.color.Spec>|false styles over the default theme's, by role (`usage`, `heading`, `options`, `examples`, `command`, `flag`, `description`, `env`, `error`); false: no colors
---@field report? fun(err: std.cli.UsageReport, io: table): boolean prints a usage error itself (true) instead of @std.cli's "<command>: <message>"
---@field i18n? std.i18n.translator the app's translator (@std.i18n): @std.cli's own text follows its language; without one, the environment's locale

---Returns a program: a group of commands and the program's flags.
---
---`version` answers `--version`, `config` reads the files of values (a command's values are a table named
---after the command: `[serve]`), `completion = false` drops the `completion` command, and `theme = false`
---turns the colors off.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes in plain files.", {version = "1.2.0"})
---app:test({"--version"}).stdout --> "notes 1.2.0\n"
---```
---
---A `report` function writes a usage error itself:
---
---```lua
---local app = cli.app("notes", "Keep notes.", {report = function(err, io)
---  io.stdout:write("bad: ", err.kind, "\n")
---  return true
---end})
---app:command("list", "List notes", function(ctx) end)
---app:test({"--nope"}).stdout --> "bad: unknown_flag\n"
---```
---
---Values from a config file, read by the command named `serve`:
---
---```lua
---local fs = require("@std.fs")
---assert(fs.write("notes.toml", "[serve]\nport = 9000\n"))
---local app = cli.app("notes", "Keep notes.", {config = "notes.toml"})
---app:command("serve", "Serve", {
---  port = cli.int("--port", "the port", {default = 8080}),
---}, function(ctx) ctx:print("%d", ctx.flags.port) end)
---app:test({"serve"}).stdout --> "9000\n"
---```
---@param name string
---@param description string
---@param opts? std.cli.AppOptions
---@return std.cli.App app
function cli.app(name, description, opts)
  opts = opts or {}
  if type(opts) ~= "table" then error("bad argument #3 to 'app' (table expected)", 2) end
  for key in pairs(opts) do
    if key ~= "version" and key ~= "config" and key ~= "completion" and key ~= "theme" and key ~= "i18n"
      and key ~= "report" then
      error(("cli.app: unknown option '%s'"):format(tostring(key)), 2)
    end
  end
  local app = setmetatable(cli.group(name, description), App) --[[@as std.cli.App]]
  app.version = opts.version
  app.completion_enabled = opts.completion ~= false
  if opts.theme ~= nil and opts.theme ~= false then
    if type(opts.theme) ~= "table" then error("cli.app: theme must be a table or false", 2) end
    for role, spec in pairs(opts.theme) do
      if not DEFAULT_THEME[role] then error(("cli.app: unknown theme role '%s'"):format(tostring(role)), 2) end
      color.style(spec) -- a mistake shows here
    end
  end
  app.theme = opts.theme
  if opts.report ~= nil then
    if type(opts.report) ~= "function" then error("cli.app: report must be a function", 2) end
    app.report = opts.report
  end
  if opts.i18n ~= nil then
    if type(opts.i18n) ~= "table" or type(opts.i18n.locale) ~= "string" then
      error("cli.app: i18n must be a translator (i18n.new)", 2)
    end
    app.i18n = opts.i18n
  end
  if opts.config then
    app.config_files = type(opts.config) == "string" and { opts.config } or opts.config --[[@as string[] ]]
    local config = new_flag("file", "app", "--config", "")
    config.placeholder, config.is_config = "file", true
    app.flag_specs.config = config
  end
  return app
end

-- The tree ------------------------------------------------------------------------

local function path_of(node)
  local names = {}
  while node do
    table.insert(names, 1, node.name)
    node = node.parent
  end
  return names
end

local function full_name(node)
  return table.concat(path_of(node), " ")
end

local function root_of(node)
  while node.parent do node = node.parent end
  return node
end

local function sorted_keys(t)
  local keys = {}
  for key in pairs(t) do keys[#keys + 1] = key end
  table.sort(keys)
  return keys
end

-- Every flag a node accepts: {key, spec, owner} from the root down (a
-- group's flags apply to everything under it, but those declared with
-- `inherit = false`), by key, long and short.
local function visible_flags(node)
  local chain = {}
  local current = node
  while current do
    table.insert(chain, 1, current)
    current = current.parent
  end
  local list, by_key, by_long, by_short = {}, {}, {}, {}
  for _, owner in ipairs(chain) do
    for _, key in ipairs(sorted_keys(owner.flag_specs)) do
      local spec = owner.flag_specs[key]
      if owner == node or spec.inherit ~= false then
        local entry = { key = key, spec = spec, owner = owner, inherited = owner ~= node }
        list[#list + 1] = entry
        by_key[key] = entry
        if spec.long then by_long[spec.long] = entry end
        if spec.short then by_short[spec.short] = entry end
      end
    end
  end
  return list, by_key, by_long, by_short
end

local function find_child(group, word)
  if group.children[word] then
    return group.children[word]
  end
  for _, child in ipairs(group.order) do
    for _, alias in ipairs(child.aliases) do
      if alias == word then return child end
    end
  end
  return nil
end

-- Programming mistakes in the tree (two flags with one name) raise when
-- the app first runs, with every path that clashes.
local function validate(node)
  local _, by_key = visible_flags(node)
  for _, rule in ipairs(node.rules) do
    for _, key in ipairs(rule) do
      if not by_key[key] then
        error(("cli: %s: %s names an unknown flag %s"):format(full_name(node), rule.kind, tostring(key)), 0)
      end
    end
  end
  local longs, shorts = {}, {}
  local current = node
  while current do
    for key, spec in pairs(current.flag_specs) do
      local where = full_name(current) .. " " .. key
      if spec.long then
        if longs[spec.long] then
          error(("cli: --%s is declared by %s and %s"):format(spec.long, longs[spec.long], where), 0)
        end
        longs[spec.long] = where
      end
      if spec.short then
        if shorts[spec.short] then
          error(("cli: -%s is declared by %s and %s"):format(spec.short, shorts[spec.short], where), 0)
        end
        shorts[spec.short] = where
      end
    end
    current = current.parent
  end
  for _, child in ipairs(node.order or {}) do validate(child) end
end

-- Errors ---------------------------------------------------------------------------

local UsageError = {}
UsageError.__index = UsageError

local function usage_error(node, kind, message, suggestion)
  error(setmetatable({ node = node, kind = kind, message = message, suggestion = suggestion }, UsageError), 0)
end

local Exit = {} -- ctx:exit(code)
local Failure = {} -- ctx:error(...)

local function child_names(group)
  local names = {}
  for _, child in ipairs(group.order) do
    if not child.is_hidden then
      names[#names + 1] = child.name
      for _, alias in ipairs(child.aliases) do names[#names + 1] = alias end
    end
  end
  return names
end

-- Parsing ----------------------------------------------------------------------------

-- argv -> {node, given = {key = {values}}, positional, rest, action}
-- (or raises a usage error). Values stay text here; they are converted
-- once every source is known.
local function scan(root, argv)
  local node, given, positional, rest = root, {}, {}, nil
  local action, only_args = nil, false
  local i = 1
  local function set(entry, raw, display)
    local list = given[entry.key]
    if not list then
      list = { display = display }
      given[entry.key] = list
    end
    list[#list + 1] = raw
  end
  local function unknown(display)
    local _, _, by_long = visible_flags(node)
    local names = { "--help" }
    for long in pairs(by_long) do names[#names + 1] = "--" .. long end
    if root.version then names[#names + 1] = "--version" end
    table.sort(names)
    local hint = suggest(display, names)
    usage_error(node, "unknown_flag", t("unknown flag {flag}{hint}", {
      flag = display,
      hint = hint and t(" (did you mean {name}?)", { name = hint }) or "",
    }), hint)
  end
  while i <= #argv do
    local token = argv[i]
    if getmetatable(node) == Command and node.is_passthrough then
      rest = {}
      for j = i, #argv do rest[#rest + 1] = argv[j] end
      break
    end
    if only_args or token == "-" or token:sub(1, 1) ~= "-" then
      if not only_args and node.children and #positional == 0 then
        if token == "help" and not node.children.help then
          local target = node
          for j = i + 1, #argv do
            local child = target.children and find_child(target, argv[j])
            if not child then
              local hint = target.children and suggest(argv[j], child_names(target))
              usage_error(target, "unknown_command", t("unknown command '{name}'{hint}", {
                name = argv[j],
                hint = hint and t(" (did you mean '{name}'?)", { name = hint }) or "",
              }), hint)
            end
            target = child
          end
          return { node = target, action = "help" }
        end
        local child = find_child(node, token)
        if not child then
          local hint = suggest(token, child_names(node))
          usage_error(node, "unknown_command", t("unknown command '{name}'{hint}", {
            name = token,
            hint = hint and t(" (did you mean '{name}'?)", { name = hint }) or "",
          }), hint)
        end
        node = child
      else
        positional[#positional + 1] = token
      end
      i = i + 1
    elseif token == "--" then
      only_args = true
      i = i + 1
    elseif token:sub(1, 2) == "--" then
      local name, value = token:match("^%-%-([^=]+)=(.*)$")
      name = name or token:sub(3)
      local _, _, by_long = visible_flags(node)
      local entry = by_long[name]
      local negated = not entry and name:sub(1, 3) == "no-" and by_long[name:sub(4)]
      if negated and negated.spec.type == "boolean" then
        if value then usage_error(node, "invalid", t("{flag} takes no value", { flag = "--" .. name })) end
        set(negated, false, "--" .. name)
      elseif name == "help" and not entry then
        action = action or "help"
      elseif name == "version" and not entry and root.version then
        action = action or "version"
      elseif not entry then
        unknown("--" .. name)
      elseif entry.spec.type == "boolean" or entry.spec.type == "count" then
        if value and entry.spec.type == "count" then
          usage_error(node, "invalid", t("{flag} takes no value", { flag = "--" .. name }))
        end
        set(entry, value == nil and true or value, "--" .. name)
      else
        if value == nil then
          value = argv[i + 1]
          if value == nil then
            usage_error(node, "missing_value", t("{flag} needs a value", { flag = "--" .. name }))
          end
          i = i + 1
        end
        set(entry, value, "--" .. name)
      end
      i = i + 1
    else
      -- -abc: short flags; one that takes a value takes the rest of
      -- the token (-ofile) or the next one (-o file).
      local _, _, _, by_short = visible_flags(node)
      local j = 2
      while j <= #token do
        local letter = token:sub(j, j)
        local entry = by_short[letter]
        if letter == "h" and not entry then
          action = action or "help"
          j = j + 1
        elseif letter == "V" and not entry and root.version then
          action = action or "version"
          j = j + 1
        elseif not entry then
          unknown("-" .. letter)
        elseif entry.spec.type == "boolean" or entry.spec.type == "count" then
          set(entry, true, "-" .. letter)
          j = j + 1
        else
          local value = token:sub(j + 1)
          if value == "" then
            value = argv[i + 1]
            if value == nil then
              usage_error(node, "missing_value", t("{flag} needs a value", { flag = "-" .. letter }))
            end
            i = i + 1
          end
          set(entry, value, "-" .. letter)
          j = #token + 1
        end
      end
      i = i + 1
    end
  end
  return { node = node, given = given, positional = positional, rest = rest, action = action }
end

-- Config files ------------------------------------------------------------------------

-- The values of the config files for `node`'s flags: top-level keys are
-- the app's flags, a table named after a command or group holds its flags
-- (`[remote.add]`). -> {key = value}, {key = file} | raises a usage error
local function config_values(root, node, files, getenv)
  local values, from = {}, {}
  local function read(file)
    local source = fs.read(file)
    if not source then return nil end
    local data, err
    if file:match("%.json$") then
      data, err = json.decode(source)
    else
      data, err = toml.decode(source)
    end
    if not data then
      usage_error(node, "config", ("%s: %s"):format(file, tostring(err)))
    end
    return data
  end
  -- The tables that apply, from the root down to the node.
  local chain = {}
  local current = node
  while current do
    table.insert(chain, 1, current)
    current = current.parent
  end
  for _, file in ipairs(files) do
    local data = read(file)
    if data then
      local level = data
      for depth, owner in ipairs(chain) do
        if depth > 1 then
          level = type(level) == "table" and level[owner.name] or nil
          if level ~= nil and type(level) ~= "table" then
            usage_error(node, "config", t("{file}: {name} must be a table", { file = file, name = full_name(owner) }))
          end
        end
        if not level then break end
        for key, value in pairs(level) do
          local is_child = owner.children and owner.children[key] and type(value) == "table"
          if not is_child then
            if not owner.flag_specs[key] or owner.flag_specs[key].is_config then
              usage_error(node, "config", t("{file}: unknown key '{key}'", {
                file = file,
                key = depth > 1 and (table.concat(path_of(owner), ".", 2) .. "." .. key) or key,
              }))
            end
            values[key], from[key] = value, file
          end
        end
      end
    end
  end
  return values, from
end

-- Resolution: every source, in order -----------------------------------------------------

local function convert_entry(node, entry, raw, display)
  local value, reason = convert(entry.spec, raw)
  if value == nil then
    usage_error(node, "invalid", ("%s: %s"):format(display, reason))
  end
  return value
end

local function split_list(raw)
  if type(raw) == "table" then return raw end
  local items = {}
  for item in tostring(raw):gmatch("[^,]+") do items[#items + 1] = item:match("^%s*(.-)%s*$") end
  return items
end

-- -> flags, sources, args (or raises a usage error)
local function resolve(scanned, io)
  local node = scanned.node
  local root = root_of(node)
  local list = visible_flags(node)
  local flags, sources = {}, {}
  -- Config files: --config replaces the list.
  local config, config_from = {}, {}
  if root.config_files then
    local files = root.config_files
    local chosen = scanned.given.config
    if chosen then
      local path = chosen[#chosen]
      if not fs.is_file(expand_home(path)) then
        usage_error(node, "invalid", "--config: " .. t("no such file: {path}", { path = path }))
      end
      files = { path }
    end
    local expanded = {}
    for i, file in ipairs(files) do expanded[i] = expand_home(file) end
    config, config_from = config_values(root, node, expanded, io.getenv)
  end
  for _, entry in ipairs(list) do
    local spec, key = entry.spec, entry.key
    local given = scanned.given[key]
    if given then
      if spec.deprecated then
        io.stderr:write(("%s: %s\n"):format(full_name(node), t("{flag} is deprecated: {message}",
          { flag = given.display, message = spec.deprecated })))
      end
      if spec.type == "count" then
        local n = 0
        for _, raw in ipairs(given) do n = (raw == true) and n + 1 or convert_entry(node, entry, raw, given.display) end
        flags[key] = n
      elseif spec.list then
        local values = {}
        for _, raw in ipairs(given) do values[#values + 1] = convert_entry(node, entry, raw, given.display) end
        flags[key] = values
      else
        flags[key] = convert_entry(node, entry, given[#given], given.display)
      end
      sources[key] = "flag"
    else
      local raw = spec.env and io.getenv(spec.env)
      if raw == "" then raw = nil end
      local source, display = "env", "$" .. tostring(spec.env)
      if raw == nil and config[key] ~= nil then
        raw, source, display = config[key], "config", ("%s: %s"):format(config_from[key], key)
      end
      if raw ~= nil then
        if spec.list then
          local values = {}
          for _, item in ipairs(split_list(raw)) do values[#values + 1] = convert_entry(node, entry, item, display) end
          flags[key] = values
        else
          flags[key] = convert_entry(node, entry, raw, display)
        end
        sources[key] = source
      elseif spec.default ~= nil then
        local default = spec.default
        if (spec.type == "path" or spec.type == "file" or spec.type == "dir") and type(default) == "string" then
          default = expand_home(default)
        end
        flags[key], sources[key] = default, "default"
      elseif spec.prompt and io.interactive() then
        local question = type(spec.prompt) == "string" and spec.prompt or (spec.help ~= "" and spec.help or key)
        local answer, _, code
        if spec.secret then
          answer, _, code = cli.prompt.secret(question)
        else
          answer, _, code = cli.prompt.input(question, {
            check = function(s)
              local value, reason = convert(spec, s)
              return value ~= nil, reason
            end,
          })
        end
        if code == "cancelled" then error(setmetatable({ code = 130 }, Exit), 0) end
        if answer then
          flags[key] = spec.list and { convert(spec, answer) } or convert(spec, answer)
          sources[key] = "prompt"
        end
      end
      if flags[key] == nil then
        if spec.required then
          usage_error(node, "missing_flag",
            t("missing flag {flag}", { flag = spec.long and "--" .. spec.long or "-" .. spec.short }))
        end
        if spec.type == "boolean" then
          flags[key] = false
        elseif spec.type == "count" then
          flags[key] = 0
        elseif spec.list then
          flags[key] = {}
        end
      end
    end
  end
  -- Arguments.
  local args, n = {}, 1
  local positional = scanned.positional
  for _, spec in ipairs(node.args or {}) do
    if spec.many then
      local values = {}
      while n <= #positional do
        local value, reason = convert(spec, positional[n])
        if value == nil then usage_error(node, "invalid", ("%s: %s"):format(spec.name, reason)) end
        values[#values + 1] = value
        n = n + 1
      end
      if #values == 0 and not spec.optional then
        usage_error(node, "missing_argument", t("missing argument <{name}>", { name = spec.name }))
      end
      args[spec.name] = values
    elseif positional[n] ~= nil then
      local value, reason = convert(spec, positional[n])
      if value == nil then usage_error(node, "invalid", ("%s: %s"):format(spec.name, reason)) end
      args[spec.name] = value
      n = n + 1
    elseif not spec.optional then
      usage_error(node, "missing_argument", t("missing argument <{name}>", { name = spec.name }))
    end
  end
  if positional[n] ~= nil then
    usage_error(node, "unexpected_argument", t("unexpected argument '{value}'", { value = positional[n] }))
  end
  -- Rules of the node and of the groups above it.
  local _, by_key = visible_flags(node)
  local function names(keys)
    local out = {}
    for i, key in ipairs(keys) do
      local spec = by_key[key].spec
      out[i] = spec.long and ("--" .. spec.long) or ("-" .. spec.short)
    end
    return out
  end
  local current = node
  while current do
    for _, rule in ipairs(current.rules) do
      local present = {}
      for _, key in ipairs(rule) do
        if sources[key] and sources[key] ~= "default" then present[#present + 1] = key end
      end
      if rule.kind == "exclusive" and #present > 1 then
        usage_error(node, "conflict",
          t("{flags} cannot be used together", { flags = table.concat(names(present), t(" and ")) }))
      elseif rule.kind == "together" and #present > 0 and #present < #rule then
        usage_error(node, "conflict", t("{flags} go together", { flags = table.concat(names(rule), ", ") }))
      elseif rule.kind == "one_required" and #present == 0 then
        usage_error(node, "missing_flag", t("one of {flags} is needed", { flags = table.concat(names(rule), ", ") }))
      end
    end
    current = current.parent
  end
  return flags, sources, args
end

-- Help -------------------------------------------------------------------------------------

local function placeholder(spec)
  if spec.type == "boolean" or spec.type == "count" then return nil end
  if spec.placeholder then return "<" .. spec.placeholder .. ">" end
  if spec.type == "choice" then return "<" .. table.concat(spec.values, "|") .. ">" end
  return "<" .. (TYPES[spec.type].placeholder or "value") .. ">"
end

local function show_value(value)
  if type(value) == "table" then
    local parts = {}
    for i, v in ipairs(value) do parts[i] = tostring(v) end
    return table.concat(parts, ", ")
  end
  return tostring(value)
end

local function flag_label(spec)
  local label = (spec.short and "-" .. spec.short or "")
  if spec.long then label = label .. (spec.short and ", " or "") .. "--" .. spec.long end
  local value = placeholder(spec)
  if value then label = label .. " " .. value end
  if spec.list or spec.type == "count" then label = label .. "..." end
  return label
end

local function flag_help(spec)
  local notes = {}
  if spec.default ~= nil and spec.type ~= "boolean" and not spec.secret then
    notes[#notes + 1] = t("default: {value}", { value = show_value(spec.default) })
  end
  if spec.env then notes[#notes + 1] = t("env: {name}", { name = spec.env }) end
  if spec.required then notes[#notes + 1] = t("required") end
  local help = spec.is_config and t("read the configuration from this file") or spec.help or ""
  if #notes > 0 then help = (help ~= "" and help .. " " or "") .. "(" .. table.concat(notes, "; ") .. ")" end
  return help
end

-- Two columns: "  left  right", the right wrapped to the width and its
-- continuation lines aligned.
-- Themes ---------------------------------------------------------------------------------

-- -> paint(role, text): the text in the role's style at a depth, or as it
-- is (depth 0, or the app's theme is false).
local function painter(root, depth)
  if depth == 0 or root.theme == false then
    return function(_, s) return s end
  end
  local styles = root.styles
  if not styles then
    local specs = {}
    for role, spec in pairs(DEFAULT_THEME) do specs[role] = spec end
    for role, spec in pairs(root.theme or {}) do specs[role] = spec end
    styles = color.theme(specs)
    root.styles = styles
  end
  return function(role, s)
    if s == "" then return s end
    return styles[role]:render(s, depth)
  end
end

-- Help -------------------------------------------------------------------------------------

-- Two columns: "  left  right", the right wrapped to the width and its
-- continuation lines aligned; each side painted in its role after the
-- layout, so colors never change it.
local function columns(rows, width, min_left, paint, left_role, right_role)
  local left_width = min_left or 0
  for _, row in ipairs(rows) do left_width = math.max(left_width, text_width(row[1])) end
  local out = {}
  local hanging = (" "):rep(2 + left_width + 2)
  for _, row in ipairs(rows) do
    local left = paint(left_role, row[1])
    if row[2] == "" then
      out[#out + 1] = "  " .. left
    else
      local wrapped = text.wrap(row[2], math.max(width - #hanging, 10)) or row[2]
      local first = true
      for line in (wrapped .. "\n"):gmatch("([^\n]*)\n") do
        if first then
          out[#out + 1] = "  " .. left .. (" "):rep(left_width - text_width(row[1]) + 2) .. paint(right_role, line)
          first = false
        else
          out[#out + 1] = hanging .. paint(right_role, line)
        end
      end
    end
  end
  return table.concat(out, "\n")
end

local function usage_line(node)
  local parts = { full_name(node) }
  if node.children then parts[#parts + 1] = t("<command>") end
  parts[#parts + 1] = t("[options]")
  for _, spec in ipairs(node.args or {}) do
    local label = spec.name .. (spec.many and "..." or "")
    parts[#parts + 1] = spec.optional and "[" .. label .. "]" or "<" .. label .. ">"
  end
  if node.is_passthrough and #(node.args or {}) == 0 then parts[#parts + 1] = t("[arguments...]") end
  return table.concat(parts, " ")
end

local function help_text(node, width, depth)
  local root = root_of(node)
  local paint = painter(root, depth or 0)
  local sections = {}
  if node.description ~= "" then
    local wrapped = text.wrap(node.description, width) or node.description
    sections[#sections + 1] = (wrapped:gsub("[^\n]+", function(line) return paint("description", line) end))
  end
  sections[#sections + 1] = paint("usage", t("Usage:")) .. " " .. usage_line(node)
  if #node.aliases > 0 then
    sections[#sections + 1] = paint("heading", t("Aliases:")) .. " " .. table.concat(node.aliases, ", ")
  end
  if node.children then
    local by_section, titles = {}, {}
    local function add(title, row)
      if not by_section[title] then
        by_section[title] = {}
        titles[#titles + 1] = title
      end
      table.insert(by_section[title], row)
    end
    for _, child in ipairs(node.order) do
      if not child.is_hidden and not child.deprecation then
        add(child.section_title or t("Commands:"), { child.name, child.description })
      end
    end
    if node == root and root.completion_enabled then
      add(t("Commands:"), { "completion", t("Print a shell completion script (bash, zsh, fish)") })
    end
    add(t("Commands:"), { "help", t("Show the help of a command") })
    local width_left = 0
    for _, title in ipairs(titles) do
      for _, row in ipairs(by_section[title]) do width_left = math.max(width_left, text_width(row[1])) end
    end
    for _, title in ipairs(titles) do
      sections[#sections + 1] = paint("heading", title:find(":$") and title or title .. ":") .. "\n"
        .. columns(by_section[title], width, math.max(width_left, 11), paint, "command", "description")
    end
  end
  local args = {}
  for _, spec in ipairs(node.args or {}) do
    if spec.help ~= "" then args[#args + 1] = { spec.name, spec.help } end
  end
  if #args > 0 then
    sections[#sections + 1] = paint("heading", t("Arguments:")) .. "\n"
      .. columns(args, width, nil, paint, "flag", "description")
  end
  local own, inherited = {}, {}
  for _, entry in ipairs((visible_flags(node))) do
    local spec = entry.spec
    if not spec.hidden and not spec.deprecated then
      table.insert(entry.inherited and inherited or own, { flag_label(spec), flag_help(spec) })
    end
  end
  own[#own + 1] = { "-h, --help", t("show this help") }
  if root.version and node == root then own[#own + 1] = { "-V, --version", t("show the version") } end
  local left = 0
  for _, row in ipairs(own) do left = math.max(left, text_width(row[1])) end
  for _, row in ipairs(inherited) do left = math.max(left, text_width(row[1])) end
  sections[#sections + 1] = paint("options", t("Options:")) .. "\n"
    .. columns(own, width, left, paint, "flag", "description")
  if #inherited > 0 then
    sections[#sections + 1] = paint("options", t("Global options:")) .. "\n"
      .. columns(inherited, width, left, paint, "flag", "description")
  end
  if #node.env_vars > 0 then
    sections[#sections + 1] = paint("heading", t("Environment variables:")) .. "\n"
      .. columns(node.env_vars, width, nil, paint, "env", "description")
  end
  if #node.examples > 0 then
    local lines = {}
    for _, example in ipairs(node.examples) do
      if example[2] then lines[#lines + 1] = "  " .. paint("description", "# " .. example[2]) end
      lines[#lines + 1] = "  " .. example[1]
    end
    sections[#sections + 1] = paint("examples", t("Examples:")) .. "\n" .. table.concat(lines, "\n")
  end
  if node.epilog_text then
    sections[#sections + 1] = text.wrap(node.epilog_text, width) or node.epilog_text
  end
  return table.concat(sections, "\n\n") .. "\n"
end

-- Running ----------------------------------------------------------------------------------

-- What a run reads and writes: the real process, or a test's buffers.
local function real_io()
  return {
    stdout = io.stdout,
    stderr = io.stderr,
    getenv = os.getenv,
    interactive = function() return tty.is_terminal(io.stdin) and tty.is_terminal(io.stderr) end,
    depth = function(stream) return tty.colors(stream == "stderr" and io.stderr or io.stdout) end,
    width = function()
      local cols = tty.size(io.stdout) or tonumber(os.getenv("COLUMNS") or "")
      return math.max(40, math.min(cols or 80, 100))
    end,
  }
end

---Writes a line to stdout: `fmt` formatted with the arguments, as `string.format` does.
---
---Without arguments, `fmt` is written as it is.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:command("add <text>", "Add a note", function(ctx)
---  ctx:print("added %q (%d chars)", ctx.args.text, #ctx.args.text)
---end)
---app:test({"add", "milk"}).stdout --> 'added "milk" (4 chars)\n'
---```
---@param fmt string
---@param ... any the values of the conversions in `fmt`
function Context:print(fmt, ...)
  local line = select("#", ...) > 0 and fmt:format(...) or tostring(fmt)
  self.io.stdout:write(line, "\n")
end

---Writes to stdout as it is, without a newline.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:command("count", "Count notes", function(ctx) ctx:write("3") end)
---app:test({"count"}).stdout --> "3"
---```
---@param ... string|number the text to write
function Context:write(...)
  self.io.stdout:write(...)
end

---Ends the command as failed, with exit code 1.
---
---The message goes to stderr after the command's name.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:command("boom", "Fail", function(ctx) ctx:error("no such note: %s", "3") end)
---local r = app:test({"boom"})
---r.code --> 1
---r.stderr --> "notes boom: no such note: 3\n"
---```
---@param fmt string the message, formatted like `Context:print`'s
---@param ... any the values of the conversions in `fmt`
function Context:error(fmt, ...)
  local message = select("#", ...) > 0 and fmt:format(...) or tostring(fmt)
  error(setmetatable({ message = message }, Failure), 0)
end

local USAGE_KINDS = {
  unknown_flag = true,
  unknown_command = true,
  missing_argument = true,
  missing_value = true,
  invalid = true,
  conflict = true,
  missing_flag = true,
  unexpected_argument = true,
}

-- A usage error of `node`, its message formatted.
local function raise_usage(node, kind, fmt, ...)
  local message = select("#", ...) > 0 and fmt:format(...) or tostring(fmt)
  usage_error(node, kind, message)
end

---Ends the command with a usage error (exit code 2), written as the parser writes its own. For commands
---that read some arguments themselves (see `Command:passthrough`).
---
---A first argument `{kind = "unknown_flag"}` names the kind for the app's `report`; without one, the kind
---is "invalid".
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:command("run", "Run", function(ctx) ctx:usage_error("%s is not a flag", "--x") end)
---app:test({"run"}).code --> 2
---```
---@param fmt string|{kind: string} the message, or the kind of the error and then the message
---@param ... any the values of the conversions in the message
function Context:usage_error(fmt, ...)
  if type(fmt) == "table" then
    if not USAGE_KINDS[fmt.kind] then
      error(("Context:usage_error: unknown kind %s"):format(tostring(fmt.kind)), 2)
    end
    return raise_usage(self.node, fmt.kind, ...)
  end
  return raise_usage(self.node, "invalid", fmt, ...)
end

---Ends the command with this exit code.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:command("stop", "Stop", function(ctx) ctx:write("bye") ctx:exit(3) end)
---local r = app:test({"stop"})
---r.code --> 3
---r.stdout --> "bye"
---```
---@param code integer the exit code
function Context:exit(code)
  error(setmetatable({ code = code }, Exit), 0)
end

---Returns where a flag's value came from.
---
---The source is `"flag"`, `"env"`, `"config"`, `"default"` or `"prompt"`, or nil when there is no value.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:command("serve", "Serve", {
---  port = cli.int("--port", "the port", {default = 8080}),
---}, function(ctx) ctx:print("%s", ctx:source("port")) end)
---app:test({"serve"}).stdout --> "default\n"
---app:test({"serve", "--port", "9000"}).stdout --> "flag\n"
---```
---@param key string the flag's key in its flags table
---@return "flag"|"env"|"config"|"default"|"prompt"|nil source
function Context:source(key)
  return self.sources[key]
end

---Returns the help of this command.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:command("show", "Show a note", function(ctx)
---  ctx:print("%s", ctx:help():find("Show a note", 1, true) and "has the description" or "no")
---end)
---app:test({"show"}).stdout --> "has the description\n"
---```
---@return string help
function Context:help()
  return help_text(self.node, self.io.width(), self.io.depth("stdout"))
end

local function hooks_of(node)
  local before, after = {}, {}
  local chain = {}
  local current = node
  while current do
    table.insert(chain, 1, current)
    current = current.parent
  end
  for _, owner in ipairs(chain) do
    for _, hook in ipairs(owner.before_hooks) do before[#before + 1] = hook end
  end
  for i = #chain, 1, -1 do
    local list = chain[i].after_hooks
    for j = #list, 1, -1 do after[#after + 1] = list[j] end
  end
  return before, after
end

-- A usage error on stderr: through the app's `report` when it takes it,
-- else "<command>: <message>" and where to read the usage. `kind` is the
-- error's (unknown_flag, missing_argument…, missing_command, check); a
-- missing command also shows the group's help.
local function usage_message(app, io, node, kind, message, suggestion)
  local name = full_name(node)
  local help = kind == "missing_command" and help_text(node, io.width(), io.depth("stderr")) or nil
  if app.report and app.report({ kind = kind, message = message, command = name, suggestion = suggestion,
      usage = t("Run '{command} --help' for usage.", { command = name }), help = help }, io) then
    return
  end
  local paint = painter(app, io.depth("stderr"))
  if help then
    io.stderr:write(paint("error", name .. ":") .. " " .. message .. "\n\n", help)
    return
  end
  io.stderr:write(paint("error", name .. ":") .. " " .. message .. "\n"
    .. paint("description", t("Run '{command} --help' for usage.", { command = name })) .. "\n")
end

-- An error of a command or hook -> exit code, writing its message.
local function failure_code(err, node, io)
  local class = getmetatable(err)
  if class == Exit then return err.code end
  if class == UsageError then
    usage_message(root_of(node), io, err.node, err.kind, err.message, err.suggestion)
    return 2
  end
  local message = class == Failure and err.message or tostring(err)
  local paint = painter(root_of(node), io.depth("stderr"))
  io.stderr:write(paint("error", full_name(node) .. ":") .. " " .. message .. "\n")
  return 1
end

local function run_app(app, argv, io)
  if not app.validated then
    validate(app)
    app.validated = true
  end
  local list = {}
  for i = 1, #(argv or {}) do list[i] = tostring(argv[i]) end
  -- Shell completion asks through a hidden command.
  if list[1] == "__complete" and app.completion_enabled then
    table.remove(list, 1)
    io.stdout:write(cli._complete(app, list))
    return 0
  end
  if list[1] == "completion" and app.completion_enabled and not app.children.completion then
    local shell = list[2]
    if shell == "-h" or shell == "--help" or shell == nil then
      local out = shell and io.stdout or io.stderr
      out:write(t("Usage:"), (" %s completion <bash|zsh|fish>\n\n"):format(app.name),
        t("Prints a script that completes the commands and flags\nof {app} in that shell:", { app = app.name }),
        ("\n\n  %s completion bash > ~/.local/share/bash-completion/completions/%s\n"):format(app.name, app.name))
      return shell and 0 or 2
    end
    local script = cli._completion_script(app, shell)
    if not script then
      io.stderr:write(("%s completion: %s\n"):format(app.name,
        t("unknown shell '{shell}' (bash, zsh, fish)", { shell = shell })))
      return 2
    end
    io.stdout:write(script)
    return 0
  end
  local ok, scanned = pcall(scan, app, list)
  local flags, sources, args
  if ok and not scanned.action then
    ok, flags, sources, args = pcall(resolve, scanned, io)
    if not ok then scanned = flags end
  end
  if not ok then
    local err = scanned
    if getmetatable(err) == Exit then return err.code end
    if getmetatable(err) ~= UsageError then error(err, 0) end
    -- -h or --help wins over a mistake next to it.
    for _, token in ipairs(list) do
      if token == "--" then break end
      if token == "--help" or token == "-h" then
        io.stdout:write(help_text(err.node, io.width(), io.depth("stdout")))
        return 0
      end
    end
    usage_message(app, io, err.node, err.kind, err.message, err.suggestion)
    return 2
  end
  local node = scanned.node
  if scanned.action == "help" then
    io.stdout:write(help_text(node, io.width(), io.depth("stdout")))
    return 0
  elseif scanned.action == "version" then
    io.stdout:write(("%s %s\n"):format(app.name, app.version))
    return 0
  end
  if node.children then
    usage_message(app, io, node, "missing_command", t("missing command"))
    return 2
  end
  if node.deprecation then
    io.stderr:write(("%s: %s\n"):format(full_name(node), t("deprecated: {message}", { message = node.deprecation })))
  end
  local path = path_of(node)
  table.remove(path, 1)
  local ctx = setmetatable({
    flags = flags,
    args = args,
    rest = scanned.rest or {},
    command = path,
    app = app,
    sources = sources,
    node = node,
    io = io,
  }, Context)
  for _, check in ipairs(node.checks) do
    local passed, message = check(ctx)
    if not passed then
      usage_message(app, io, node, "check", tostring(message or t("invalid")))
      return 2
    end
  end
  local before, after = hooks_of(node)
  local code
  for _, hook in ipairs(before) do
    local ran, err = pcall(hook, ctx)
    if not ran then
      code = failure_code(err, node, io)
      break
    end
  end
  if not code then
    local ran, result = pcall(node.run_fn, ctx)
    if not ran then
      code = failure_code(result, node, io)
    elseif result == nil or result == true then
      code = 0
    elseif result == false then
      code = 1
    elseif type(result) == "number" then
      code = result
    else
      code = 0
    end
  end
  for _, hook in ipairs(after) do
    local ran, err = pcall(hook, ctx, code)
    if not ran and code == 0 then code = failure_code(err, node, io) end
  end
  return code
end

-- Runs fn(...) (one result) in the app's language: its translator's (cli.app's
-- `i18n`), else the locale `getenv` reads. An app run inside another's
-- command (a program run by a CLI) has its own.
-- Docs and help printed by the program (not by a run) are the same on
-- every machine: the translator's language, else English.
local function no_env() return nil end
local function in_language(app, getenv, fn, ...)
  local co = flow()
  local saved = running_locales[co]
  running_locales[co] = app.i18n and { app.i18n.locale } or i18n.locale(getenv)
  local results = { pcall(fn, ...) }
  running_locales[co] = saved
  if not results[1] then error(results[2], 0) end
  return results[2]
end

local function execute(app, argv, io)
  return in_language(app, io.getenv, run_app, app, argv, io)
end

---Runs the program on its arguments, and returns the exit code without exiting.
---
---The code is 0 for success, what the command returned (a number; `false` is 1), 1 for an error, 2 for a
---usage error, and 130 when a prompt is cancelled with Ctrl-C. The default arguments are the script's `arg`.
---
---# Examples
---
---```lua no-run
---local app = cli.app("notes", "Keep notes.")
---os.exit(app:run())
---```
---@param argv? string[] the arguments after the program's name; the script's `arg` when nil
---@return integer code
function App:run(argv)
  return execute(self, argv or arg or {}, real_io())
end

---What [`App:test`] returns: the exit code and the output.
---@class std.cli.TestResult
---@field code integer the exit code, as [`App:run`] gives it
---@field stdout string what the program wrote to stdout
---@field stderr string what the program wrote to stderr

---The options of [`test`].
---@class std.cli.test_options
---@field env? table<string, string|false> variables read before the real environment; `false` unsets one
---@field width? integer the width of the help; default `80`
---@field colors? integer the color depth to paint for; default `0`, no colors

---Runs the program in a test: what it writes is captured, and nothing is interactive.
---
---`opts.env` is read before the real environment (`false` unsets a variable).
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:command("add <text>", "Add a note", function(ctx) ctx:print("added %q", ctx.args.text) end)
---local r = app:test({"add", "milk"})
---r.code --> 0
---r.stdout --> 'added "milk"\n'
---```
---
---The environment of the test:
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:command("where", "Show the directory", {
---  dir = cli.path("--dir", "the notes directory", {env = "NOTES_DIR"}),
---}, function(ctx) ctx:print("%s", ctx.flags.dir) end)
---app:test({"where"}, {env = {NOTES_DIR = "notes"}}).stdout --> "notes\n"
---```
---@param argv string[] the arguments after the program's name
---@param opts? std.cli.test_options
---@return std.cli.TestResult result
function App:test(argv, opts)
  opts = opts or {}
  local out, err = {}, {}
  local function sink(list)
    return {
      write = function(_, ...)
        for i = 1, select("#", ...) do list[#list + 1] = tostring((select(i, ...))) end
      end,
      flush = function() end,
    }
  end
  local overlay = opts.env or {}
  local test_io = {
    stdout = sink(out),
    stderr = sink(err),
    getenv = function(name)
      local value = overlay[name]
      if value == false then return nil end
      if value ~= nil then return value end
      return os.getenv(name)
    end,
    interactive = function() return false end,
    width = function() return opts.width or 80 end,
    depth = function() return opts.colors or 0 end,
  }
  local code = execute(self, argv, test_io)
  return { code = code, stdout = table.concat(out), stderr = table.concat(err) }
end

---Returns the help of the program, or of the command at `path`.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:command("add <text>", "Add a note", function(ctx) end)
---app:help({"add"}):find("Add a note", 1, true) ~= nil --> true
---```
---
---# Raises
---
---Raises if a name in `path` is not a command.
---@param path? string[] the commands to go down, such as `{"remote", "add"}`
---@param width? integer the width to wrap at; 80 when nil
---@return string help
function App:help(path, width)
  local node = self
  for _, name in ipairs(path or {}) do
    node = node.children and find_child(node, name) or error(("App:help: unknown command %s"):format(tostring(name)), 2)
  end
  return in_language(self, no_env, help_text, node, width or 80)
end

---Runs a program of one command on `arg`, and returns its exit code.
---
---The program is the command: its usage line, its description, its flags and its function. It runs
---without a name of its own, and it does not exit.
---
---# Examples
---
---```lua no-run
---os.exit(cli.run("greet <name>", "Say hello", {
---  loud = cli.flag("--loud", "shout"),
---}, function(ctx)
---  ctx:print(ctx.flags.loud and "HELLO %s!" or "Hello %s", ctx.args.name)
---end))
---```
---
---# Raises
---
---Raises if the usage line or the function is not valid.
---@generic F
---@param usage string
---@param description string
---@param flags F
---@param run fun(ctx: std.cli.Context|{flags: F}): integer|boolean|nil
---@return integer code
---@overload fun(usage: string, description: string, run: fun(ctx: std.cli.AnyContext): integer|boolean|nil): integer
function cli.run(usage, description, flags, run)
  local command = new_command("run", usage, description, flags, run)
  local app = cli.app(command.name, description, { completion = false })
  -- The app is the command: its flags and arguments at the root.
  app.children, app.order = nil, nil
  app.flag_specs, app.args, app.run_fn = command.flag_specs, command.args, command.run_fn
  return app:run()
end

-- Completion -----------------------------------------------------------------------------

-- What the shell scripts call: `<app> __complete <words before> <current>`.
-- Prints candidates, one per line, then a directive: ":none", ":files" or
-- ":dirs" (the shell completes paths itself).
function cli._complete(app, words)
  local current = words[#words] or ""
  local node, expecting, positional, only_args = app, nil, 0, false
  for i = 1, #words - 1 do
    local word = words[i]
    if expecting then
      expecting = nil
    elseif word == "--" then
      only_args = true
    elseif not only_args and word:sub(1, 2) == "--" then
      local name, value = word:match("^%-%-([^=]+)=(.*)$")
      name = name or word:sub(3)
      local _, _, by_long = visible_flags(node)
      local entry = by_long[name]
      if entry and not value and entry.spec.type ~= "boolean" and entry.spec.type ~= "count" then
        expecting = entry.spec
      end
    elseif not only_args and word:sub(1, 1) == "-" and #word > 1 then
      local _, _, _, by_short = visible_flags(node)
      local entry = by_short[word:sub(-1)]
      if entry and entry.spec.type ~= "boolean" and entry.spec.type ~= "count" then
        expecting = entry.spec
      end
    elseif node.children and positional == 0 then
      node = find_child(node, word) or node
    else
      positional = positional + 1
    end
  end
  local candidates, directive = {}, "none"
  local function offer(spec, prefix)
    if spec.complete then
      for _, value in ipairs(spec.complete(prefix) or {}) do candidates[#candidates + 1] = value end
    elseif spec.type == "choice" then
      for _, value in ipairs(spec.values) do candidates[#candidates + 1] = value end
    elseif spec.type == "path" or spec.type == "file" then
      directive = "files"
    elseif spec.type == "dir" then
      directive = "dirs"
    end
  end
  local prefix = current
  if expecting then
    offer(expecting, current)
  elseif not only_args and current:match("^%-%-[^=]+=") then
    local name, value = current:match("^%-%-([^=]+)=(.*)$")
    local _, _, by_long = visible_flags(node)
    if by_long[name] then
      offer(by_long[name].spec, value)
      for i, candidate in ipairs(candidates) do candidates[i] = "--" .. name .. "=" .. candidate end
    end
  elseif not only_args and current:sub(1, 1) == "-" then
    for _, entry in ipairs((visible_flags(node))) do
      local spec = entry.spec
      if not spec.hidden and not spec.deprecated then
        if spec.long then candidates[#candidates + 1] = "--" .. spec.long end
        if spec.long and spec.type == "boolean" then candidates[#candidates + 1] = "--no-" .. spec.long end
        if spec.short and not spec.long then candidates[#candidates + 1] = "-" .. spec.short end
      end
    end
    candidates[#candidates + 1] = "--help"
    if app.version and node == app then candidates[#candidates + 1] = "--version" end
  elseif node.children and positional == 0 then
    for _, child in ipairs(node.order) do
      if not child.is_hidden and not child.deprecation then candidates[#candidates + 1] = child.name end
    end
    if node == app and app.completion_enabled then candidates[#candidates + 1] = "completion" end
    candidates[#candidates + 1] = "help"
  else
    local args = node.args or {}
    local spec = args[positional + 1] or (args[#args] and args[#args].many and args[#args])
    if spec then offer(spec, current) end
  end
  local out = {}
  for _, candidate in ipairs(candidates) do
    if candidate:sub(1, #prefix) == prefix then out[#out + 1] = candidate end
  end
  table.sort(out)
  out[#out + 1] = ":" .. directive
  return table.concat(out, "\n") .. "\n"
end

local SCRIPTS = {
  bash = [[
# bash completion for %NAME% (generated by @std.cli)
%FN%() {
    local cur=${COMP_WORDS[COMP_CWORD]}
    local IFS=$'\n'
    local lines=($("${COMP_WORDS[0]}" __complete "${COMP_WORDS[@]:1:COMP_CWORD-1}" "$cur" 2>/dev/null))
    local last=$(( ${#lines[@]} - 1 ))
    local directive=${lines[$last]}
    unset "lines[$last]"
    case $directive in
        :files) COMPREPLY=($(compgen -f -- "$cur")) ;;
        :dirs) COMPREPLY=($(compgen -d -- "$cur")) ;;
        *) COMPREPLY=("${lines[@]}") ;;
    esac
}
complete -F %FN% %NAME%
]],
  zsh = [[
#compdef %NAME%
# zsh completion for %NAME% (generated by @std.cli)
%FN%() {
    local -a lines
    lines=("${(@f)$(${words[1]} __complete "${(@)words[2,CURRENT-1]}" "${words[CURRENT]}" 2>/dev/null)}")
    local directive=${lines[-1]}
    lines=("${(@)lines[1,-2]}")
    case $directive in
        :files) _files ;;
        :dirs) _files -/ ;;
        *) compadd -- "${lines[@]}" ;;
    esac
}
compdef %FN% %NAME%
]],
  fish = [[
# fish completion for %NAME% (generated by @std.cli)
function %FN%
    set -l words (commandline -opc)
    set -l current (commandline -ct)
    set -l lines ($words[1] __complete $words[2..-1] $current 2>/dev/null)
    set -l directive $lines[-1]
    set -e lines[-1]
    switch $directive
        case :files
            __fish_complete_path $current
        case :dirs
            __fish_complete_directories $current
        case '*'
            printf '%s\n' $lines
    end
end
complete -c %NAME% -f -a '(%FN%)'
]],
}

function cli._completion_script(app, shell)
  local script = SCRIPTS[shell]
  if not script then return nil end
  local fn = "_" .. app.name:gsub("[^%w]", "_") .. "_complete"
  return (script:gsub("%%NAME%%", app.name):gsub("%%FN%%", fn))
end

---Returns the completion script of a shell, which calls the program for the candidates.
---
---The script runs `<program> __complete` with the words typed so far, so it follows the program's commands
---and flags.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:completion("bash"):find("__complete", 1, true) ~= nil --> true
---```
---
---# Raises
---
---Raises if `shell` is not `bash`, `zsh` or `fish`.
---@param shell "bash"|"zsh"|"fish"
---@return string script
function App:completion(shell)
  return cli._completion_script(self, shell) or error(("App:completion: unknown shell %s"):format(tostring(shell)), 2)
end

-- Documentation ---------------------------------------------------------------------------

local function each_node(node, fn)
  if node.is_hidden or node.deprecation then return end
  fn(node)
  for _, child in ipairs(node.order or {}) do each_node(child, fn) end
end

local function roff(s)
  s = s:gsub("\\", "\\e"):gsub("%-", "\\-")
  return (s:gsub("\n([.'])", "\n\\&%1"):gsub("^([.'])", "\\&%1"))
end

-- The docs of an app in a format (App:docs).
local function docs_text(self, format)
  local out = {}
  if format == "markdown" then
    each_node(self, function(node)
      local level = ("#"):rep(math.min(#path_of(node), 5))
      out[#out + 1] = ("%s %s\n\n"):format(level, full_name(node))
      out[#out + 1] = "```\n" .. help_text(node, 80) .. "```\n\n"
    end)
    return (table.concat(out):gsub("\n\n$", "\n"))
  elseif format == "man" then
    local name = self.name
    out[#out + 1] = ('.TH "%s" 1 "" "%s" "User Commands"\n'):format(name:upper(),
      roff(name .. (self.version and (" " .. self.version) or "")))
    out[#out + 1] = (".SH NAME\n%s \\- %s\n"):format(roff(name), roff(self.description))
    out[#out + 1] = (".SH SYNOPSIS\n.B %s\n%s\n"):format(roff(name), roff((usage_line(self):gsub("^%S+ ?", ""))))
    if self.description ~= "" then out[#out + 1] = ".SH DESCRIPTION\n" .. roff(self.description) .. "\n" end
    local function options(node)
      for _, entry in ipairs((visible_flags(node))) do
        if not entry.inherited and not entry.spec.hidden then
          out[#out + 1] = (".TP\n.B %s\n%s\n"):format(roff(flag_label(entry.spec)), roff(flag_help(entry.spec)))
        end
      end
    end
    out[#out + 1] = ".SH OPTIONS\n"
    options(self)
    out[#out + 1] = ".TP\n.B \\-h, \\-\\-help\n" .. roff(t("show this help")) .. "\n"
    if #self.env_vars > 0 then
      out[#out + 1] = ".SH ENVIRONMENT\n"
      for _, var in ipairs(self.env_vars) do
        out[#out + 1] = (".TP\n.B %s\n%s\n"):format(roff(var[1]), roff(var[2]))
      end
    end
    if self.children then
      out[#out + 1] = ".SH COMMANDS\n"
      each_node(self, function(node)
        if node ~= self then
          out[#out + 1] = (".TP\n.B %s\n%s\n"):format(roff(usage_line(node)),
            roff(node.description))
          options(node)
        end
      end)
    end
    return table.concat(out)
  end
  return nil
end

---Returns the documentation of the program, in Markdown or as a man page.
---
---# Examples
---
---```lua
---local app = cli.app("notes", "Keep notes.")
---app:command("add <text>", "Add a note", function(ctx) end)
---app:docs("markdown"):find("add", 1, true) ~= nil --> true
---```
---
---# Raises
---
---Raises if `format` is not `markdown` or `man`.
---@param format "markdown"|"man"
---@return string docs
function App:docs(format)
  if format ~= "markdown" and format ~= "man" then
    error(("App:docs: unknown format %s (markdown, man)"):format(tostring(format)), 2)
  end
  return in_language(self, no_env, docs_text, self, format)
end

-- Low level --------------------------------------------------------------------------------

---A token of the command line, as [`tokens`] splits it.
---@class std.cli.Token
---@field kind "long"|"short"|"positional"|"separator" what the token is: `--name` or `--name=value`, `-abc`, a positional word, or `--`
---@field name? string a long flag's name (`--name` or `--name=value`)
---@field value? string a long flag's value after `=`
---@field letters? string the letters of `-abc`
---@field text string the argument as given
---@field index integer its position in argv

---Returns an iterator over the tokens of `argv`, without knowing any flag.
---
---A token is `--name` or `--name=value`, `-abc`, a positional word, or `--`, after which every word is
---positional.
---
---# Examples
---
---```lua
---local kinds = {}
---for tok in cli.tokens({"-abc", "--x=1", "file", "--"}) do kinds[#kinds + 1] = tok.kind end
---table.concat(kinds, " ") --> "short long positional separator"
---```
---@param argv string[]
---@return fun(): std.cli.Token? next the next token, or nil at the end
function cli.tokens(argv)
  local i, only_args = 0, false
  return function()
    i = i + 1
    local word = argv[i]
    if word == nil then return nil end
    word = tostring(word)
    if only_args or word == "-" or word:sub(1, 1) ~= "-" then
      return { kind = "positional", text = word, index = i }
    elseif word == "--" then
      only_args = true
      return { kind = "separator", text = word, index = i }
    elseif word:sub(1, 2) == "--" then
      local name, value = word:match("^%-%-([^=]+)=(.*)$")
      return { kind = "long", name = name or word:sub(3), value = value, text = word, index = i }
    end
    return { kind = "short", letters = word:sub(2), text = word, index = i }
  end
end

---The error of [`parse`]: what went wrong, and the flag or command that was probably meant.
---@class std.cli.ParseError
---@field kind "unknown_flag"|"missing_value"|"invalid"|"missing_argument"|"unexpected_argument"|"missing_flag"|"conflict" what went wrong
---@field message string the message, in the language of the process
---@field suggestion? string the flag that was probably meant, when one is close

---Parses arguments without commands or help, and returns the flags and the arguments.
---
---`usage` is a command's usage line without its name, such as `"<input> [more]..."`. The flags come only
---from the command line and their defaults: the environment and the config files are not read. Errors
---never exit.
---
---# Examples
---
---```lua
---local r = cli.parse({"-j", "4", "notes.txt"}, {jobs = cli.int("-j, --jobs", "workers", {default = 1})}, "<input>")
---r.flags.jobs --> 4
---r.args.input --> "notes.txt"
---```
---
---A wrong flag gives an error with a suggestion:
---
---```lua
---local r, err = cli.parse({"--jobz", "4"}, {jobs = cli.int("-j, --jobs", "workers")})
---r --> nil
---err.suggestion --> "--jobs"
---```
---@generic F
---@param argv string[]
---@param flags F
---@param usage? string
---@return {flags: F, args: table<string, any>}|nil result
---@return std.cli.ParseError? err
function cli.parse(argv, flags, usage)
  local command = new_command("parse", "parse " .. (usage or ""), "", flags, function() end)
  validate(command)
  local list = {}
  for i = 1, #argv do list[i] = tostring(argv[i]) end
  local quiet = {
    stdout = { write = function() end },
    stderr = { write = function() end },
    getenv = function() return nil end,
    interactive = function() return false end,
    width = function() return 80 end,
  }
  -- Messages in the process's language, whatever app may be running.
  local co = flow()
  local saved = running_locales[co]
  running_locales[co] = i18n.locale()
  local ok, scanned = pcall(scan, command, list)
  local values, _, args
  if ok then
    if scanned.action then
      ok, scanned = false, setmetatable({
        kind = "unknown_flag",
        message = t("unknown flag {flag}{hint}", { flag = "--" .. scanned.action, hint = "" }),
      }, UsageError)
    else
      ok, values, _, args = pcall(resolve, scanned, quiet)
      if not ok then scanned = values end
    end
  end
  running_locales[co] = saved
  if not ok then
    if getmetatable(scanned) ~= UsageError then error(scanned, 0) end
    return nil, { kind = scanned.kind, message = scanned.message, suggestion = scanned.suggestion }
  end
  return { flags = values, args = args }
end

-- Prompts ----------------------------------------------------------------------------------

---Asks the person at the terminal questions, on stderr. On a terminal they are interactive: arrows, and
---secrets that are not echoed. Without one they read lines from stdin, so they work in pipes and tests.
---
---Ctrl-C (or Escape) on a terminal gives `nil, message, "cancelled"`, and the end of the input gives
---`nil, message, "closed"`.
---@class std.cli.prompt
cli.prompt = {}

local function interactive()
  return tty.is_terminal(io.stdin) and tty.is_terminal(io.stderr)
end

local function prompt_write(...)
  io.stderr:write(...)
  io.stderr:flush()
end

local function read_line(func)
  local line = io.stdin:read("*l")
  if line == nil then
    return nil, func .. ": end of input", "closed"
  end
  return (line:gsub("\r$", ""))
end

-- check: a function (true | nil, message) or a @std.schema.
local function passes(check, value)
  if check == nil then return true end
  if type(check) == "function" then return check(value) end
  local result, problem = check:validate(value)
  return result ~= nil, problem
end

-- Asks until the answer passes `check` (on a terminal) and turns it into a
-- value; without a terminal the first failure is returned.
local function ask(func, question, hint, opts, convert_answer)
  while true do
    prompt_write(question, hint or "", ": ")
    local line, message, code = read_line(func)
    if not line then return nil, message, code end
    if line == "" and opts.default ~= nil then return opts.default end
    local value, problem = convert_answer(line)
    local ok = value ~= nil
    if ok then ok, problem = passes(opts.check, value) end
    if ok then return value end
    problem = tostring(problem or t("invalid answer"))
    if not interactive() then return nil, func .. ": " .. problem, "invalid" end
    prompt_write(problem, "\n")
  end
end

---The options of [`prompt.input`].
---@class std.cli.InputOptions
---@field default? string the answer when the person gives an empty one
---@field check? function|table a function that returns `true` or `nil, message`, or a schema of @std.schema

---Asks for a line of text.
---
---An empty answer is `opts.default`. An answer that fails `opts.check` is asked again on a terminal.
---
---# Examples
---
---```lua no-run
---local name = assert(cli.prompt.input("Name", {default = "luna"}))
---```
---
---# Errors
---
---Returns `nil, message, code`:
---
---- `closed`: the end of the input.
---- `invalid`: the answer fails `check`, and there is no terminal to ask again.
---@param question string
---@param opts? std.cli.InputOptions
---@return string|nil answer
---@return string? message
---@return string? code `"closed"` or `"invalid"`
function cli.prompt.input(question, opts)
  opts = opts or {}
  return ask("cli.prompt.input", question, opts.default and (" [" .. opts.default .. "]"), opts,
    function(line) return line end)
end

---The options of [`prompt.number`].
---@class std.cli.NumberPromptOptions
---@field default? number the answer when the person gives an empty one
---@field integer? boolean whether the answer must be a whole number
---@field min? number the smallest answer allowed
---@field max? number the largest answer allowed
---@field check? function|table a function that returns `true` or `nil, message`, or a schema of @std.schema

---Asks for a number.
---
---The answer is kept within `opts.min` and `opts.max`, and it is a whole number when `opts.integer` is set.
---
---# Examples
---
---```lua no-run
---local port = assert(cli.prompt.number("Port", {integer = true, min = 1, default = 8080}))
---```
---
---# Errors
---
---Returns `nil, message, code`:
---
---- `closed`: the end of the input.
---- `invalid`: the answer is not a valid number, and there is no terminal to ask again.
---@param question string
---@param opts? std.cli.NumberPromptOptions
---@return number|nil answer
---@return string? message
---@return string? code `"closed"` or `"invalid"`
function cli.prompt.number(question, opts)
  opts = opts or {}
  return ask("cli.prompt.number", question, opts.default and (" [" .. opts.default .. "]"), opts, function(line)
    local n = tonumber(line)
    if not n then return nil, t("{value} is not a number", { value = ("%q"):format(line) }) end
    if opts.integer and n % 1 ~= 0 then return nil, t("{value} is not an integer", { value = ("%q"):format(line) }) end
    if opts.min and n < opts.min then return nil, t("at least {min}", { min = tostring(opts.min) }) end
    if opts.max and n > opts.max then return nil, t("at most {max}", { max = tostring(opts.max) }) end
    return n
  end)
end

---The options of [`prompt.list`].
---@class std.cli.ListOptions
---@field default? string[] the answer when the person gives an empty one
---@field check? function|table a function that returns `true` or `nil, message`, or a schema of @std.schema

---Asks for a list, written separated by commas (`a, b, c`).
---
---# Examples
---
---```lua no-run
---local tags = assert(cli.prompt.list("Tags"))
---```
---
---# Errors
---
---Returns `nil, message, code`:
---
---- `closed`: the end of the input.
---- `invalid`: the answer fails `check`, and there is no terminal to ask again.
---@param question string
---@param opts? std.cli.ListOptions
---@return string[]|nil answer
---@return string? message
---@return string? code `"closed"` or `"invalid"`
function cli.prompt.list(question, opts)
  opts = opts or {}
  local hint = opts.default and (" [" .. table.concat(opts.default, ", ") .. "]") or t(" (separated by commas)")
  return ask("cli.prompt.list", question, hint, opts, function(line)
    local items = {}
    for item in line:gmatch("[^,]+") do
      item = item:match("^%s*(.-)%s*$")
      if item ~= "" then items[#items + 1] = item end
    end
    return items
  end)
end

-- A secret typed on a terminal without echo: raw mode, restored even on
-- Ctrl-C (which cancels).
local function read_secret(func)
  local results = { tty.raw(function()
    local chars = {}
    while true do
      local key, message, code = tty.read_key()
      if not key then return nil, message, code end
      if key == "enter" then return table.concat(chars) end
      if key == "ctrl+c" or key == "escape" then return nil, func .. ": cancelled", "cancelled" end
      if key == "ctrl+d" and #chars == 0 then return nil, func .. ": end of input", "closed" end
      if key == "backspace" then
        chars[#chars] = nil
      elseif key == " " or not key:find("^%a+%+") and not key:find("^%a%a+$") then
        chars[#chars + 1] = key
      end
    end
  end) }
  prompt_write("\n")
  return results[1], results[2], results[3]
end

---The options of [`prompt.secret`].
---@class std.cli.SecretOptions
---@field confirm? boolean ask twice, and fail when the two answers differ (default `false`)

---Asks for a secret: on a terminal it is not shown while it is typed.
---
---# Examples
---
---```lua no-run
---local token = assert(cli.prompt.secret("Token", {confirm = true}))
---```
---
---# Errors
---
---Returns `nil, message, code`:
---
---- `closed`: the end of the input.
---- `cancelled`: Ctrl-C or Escape on a terminal.
---- `invalid`: the two answers differ, with `confirm`, and there is no terminal to ask again.
---@param question string
---@param opts? std.cli.SecretOptions
---@return string|nil secret
---@return string? message
---@return string? code `"closed"`, `"cancelled"` or `"invalid"`
function cli.prompt.secret(question, opts)
  opts = opts or {}
  local function once(q)
    prompt_write(q, ": ")
    if not interactive() then return read_line("cli.prompt.secret") end
    return read_secret("cli.prompt.secret")
  end
  while true do
    local first, message, code = once(question)
    if not first then return nil, message, code end
    if not opts.confirm then return first end
    local second
    second, message, code = once(t("Repeat {question}", { question = question:sub(1, 1):lower() .. question:sub(2) }))
    if not second then return nil, message, code end
    if first == second then return first end
    if not interactive() then return nil, "cli.prompt.secret: the two did not match", "invalid" end
    prompt_write(t("They do not match; again."), "\n")
  end
end

-- An answer as compared: lower case, without accents ("SÍ", "si" and "sí"
-- are one answer; "NÃO" and "nao" too).
local function answer_key(text)
  local utf8 = require("@std.utf8")
  local lowered = utf8.lower(text) or text:lower()
  local decomposed = utf8.nfd(lowered) or lowered
  return (decomposed:gsub("\204[\128-\191]", ""):gsub("\205[\128-\175]", ""))
end

---Asks a yes or no question. An empty answer is `default`, when one is given.
---
---# Examples
---
---```lua no-run
---if assert(cli.prompt.confirm("Delete it?", false)) then print("deleted") end
---```
---
---# Errors
---
---Returns `nil, message, code`:
---
---- `closed`: the end of the input.
---- `invalid`: the answer is neither yes nor no, and there is no terminal to ask again.
---@param question string
---@param default? boolean the answer for an empty one
---@return boolean|nil answer
---@return string? message
---@return string? code `"closed"` or `"invalid"`
function cli.prompt.confirm(question, default)
  local hint = default == true and t("[Y/n]") or default == false and t("[y/N]") or t("[y/n]")
  local yes, no = { y = true, yes = true }, { n = true, no = true }
  yes[answer_key(t("y"))], yes[answer_key(t("yes"))], no[answer_key(t("n"))], no[answer_key(t("no"))] = true, true, true,
    true
  while true do
    prompt_write(question, " ", hint, " ")
    local line, message, code = read_line("cli.prompt.confirm")
    if not line then return nil, message, code end
    local answer = answer_key(line:match("^%s*(.-)%s*$"))
    if answer == "" and default ~= nil then return default end
    if yes[answer] then return true end
    if no[answer] then return false end
    if not interactive() then return nil, "cli.prompt.confirm: answer yes or no", "invalid" end
  end
end

---Asks a yes or no question with a switch.
---
---# Examples
---
---```lua no-run
---local cache = assert(cli.prompt.toggle("Enable the cache", true))
---```
---
---# Errors
---
---Returns `nil, message, code`: `closed`, `cancelled` or `invalid`, as [`prompt.confirm`] and [`prompt.secret`] give them.
---@param question string
---@param default? boolean the answer when the switch is left alone
---@return boolean|nil answer
---@return string? message
---@return string? code `"closed"`, `"cancelled"` or `"invalid"`
function cli.prompt.toggle(question, default)
  if not interactive() then return cli.prompt.confirm(question, default) end
  local value = default == true
  local function draw()
    local yes = value and tty.style("[" .. t("Yes") .. "]", { bold = true, depth = 16 }) or " " .. t("Yes") .. " "
    local no = value and " " .. t("No") .. " " or tty.style("[" .. t("No") .. "]", { bold = true, depth = 16 })
    prompt_write("\27[2K\r", question, ": ", no, " / ", yes)
  end
  local results = { tty.raw(function()
    draw()
    while true do
      local key, message, code = tty.read_key()
      if not key then return nil, message, code end
      if key == "enter" then return value end
      if key == "ctrl+c" or key == "escape" then return nil, "cli.prompt.toggle: cancelled", "cancelled" end
      if key == "left" or key == "right" or key == " " or key == "tab" or key == "h" or key == "l" then
        value = not value
      elseif key == "y" or key == t("y"):lower() then
        value = true
      elseif key == "n" or key == t("n"):lower() then
        value = false
      end
      draw()
    end
  end) }
  prompt_write("\n")
  return results[1], results[2], results[3]
end

local function check_choices(choices, func)
  if type(choices) ~= "table" or #choices == 0 then
    error(("bad argument #2 to '%s' (a non-empty list expected)"):format(func), 3)
  end
end

-- The interactive list of select and multiselect: arrows move, space
-- toggles (multi), enter accepts.
local function choose(question, choices, multi, func)
  local selected, cursor = {}, 1
  prompt_write(question, "\n")
  local function draw(first)
    if not first then prompt_write(("\27[%dA"):format(#choices)) end
    for i, choice in ipairs(choices) do
      local mark = multi and (selected[i] and "[x] " or "[ ] ") or ""
      local line = (i == cursor and "> " or "  ") .. mark .. tostring(choice)
      prompt_write("\27[2K\r", i == cursor and tty.style(line, { bold = true, depth = 16 }) or line, "\n")
    end
  end
  return tty.raw(function()
    tty.cursor.hide()
    draw(true)
    local function finish(...)
      tty.cursor.show()
      return ...
    end
    while true do
      local key, message, code = tty.read_key()
      if not key then return finish(nil, message, code) end
      if key == "up" or key == "k" then
        cursor = cursor == 1 and #choices or cursor - 1
      elseif key == "down" or key == "j" or key == "tab" then
        cursor = cursor == #choices and 1 or cursor + 1
      elseif key == " " and multi then
        selected[cursor] = not selected[cursor] or nil
      elseif key == "enter" then
        if multi then
          local indexes, values = {}, {}
          for i = 1, #choices do
            if selected[i] then indexes[#indexes + 1], values[#values + 1] = i, choices[i] end
          end
          return finish(indexes, values)
        end
        return finish(cursor, choices[cursor])
      elseif key == "ctrl+c" or key == "escape" then
        return finish(nil, func .. ": cancelled", "cancelled")
      end
      draw(false)
    end
  end)
end

local function numbered(question, choices)
  prompt_write(question, "\n")
  for i, choice in ipairs(choices) do prompt_write(("  %d) %s\n"):format(i, tostring(choice))) end
end

---Asks to choose one of `choices`. On a terminal, arrows and enter; otherwise a number. Returns the index
---and the value.
---
---# Examples
---
---```lua no-run
---local index, color = cli.prompt.select("Color", {"red", "green", "blue"})
---```
---
---# Errors
---
---Returns `nil, message, code`:
---
---- `closed`: the end of the input.
---- `cancelled`: Ctrl-C or Escape on a terminal.
---- `invalid`: the answer is not one of the choices, and there is no terminal to ask again.
---@generic T
---@param question string
---@param choices T[] at least one choice
---@return integer|nil index
---@return T|string value the chosen value, or the message of an error
---@return string? code `"closed"`, `"cancelled"` or `"invalid"`
function cli.prompt.select(question, choices)
  check_choices(choices, "select")
  if interactive() then return choose(question, choices, false, "cli.prompt.select") end
  numbered(question, choices)
  prompt_write("> ")
  local line, message, code = read_line("cli.prompt.select")
  if not line then return nil, message, code end
  local n = tonumber(line)
  if not n or not choices[n] or n % 1 ~= 0 then
    return nil, ("cli.prompt.select: %q is not a choice"):format(line), "invalid"
  end
  return n, choices[n]
end

---Asks to choose any number of `choices`. On a terminal, arrows, space and enter; otherwise numbers,
---separated by spaces or commas. Returns the indexes and the values.
---
---# Examples
---
---```lua no-run
---local indexes, toppings = cli.prompt.multiselect("Toppings", {"cheese", "olives"})
---```
---
---# Errors
---
---Returns `nil, message, code`:
---
---- `closed`: the end of the input.
---- `cancelled`: Ctrl-C or Escape on a terminal.
---- `invalid`: a number is not one of the choices, and there is no terminal to ask again.
---@generic T
---@param question string
---@param choices T[] at least one choice
---@return integer[]|nil indexes
---@return T[]|string|nil values the chosen values, or the message of an error
---@return string? code `"closed"`, `"cancelled"` or `"invalid"`
function cli.prompt.multiselect(question, choices)
  check_choices(choices, "multiselect")
  if interactive() then return choose(question, choices, true, "cli.prompt.multiselect") end
  numbered(question, choices)
  prompt_write("> ")
  local line, message, code = read_line("cli.prompt.multiselect")
  if not line then return nil, message, code end
  local indexes, values, seen = {}, {}, {}
  for piece in line:gmatch("[^,%s]+") do
    local n = tonumber(piece)
    if not n or not choices[n] or n % 1 ~= 0 then
      return nil, ("cli.prompt.multiselect: %q is not a choice"):format(piece), "invalid"
    end
    if not seen[n] then
      seen[n] = true
      indexes[#indexes + 1] = n
    end
  end
  table.sort(indexes)
  for i, n in ipairs(indexes) do values[i] = choices[n] end
  return indexes, values
end

-- Spinners and progress -----------------------------------------------------------

local FRAMES = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }

---A spinner on stderr, from [`spinner`].
---@class std.cli.spinner
---@field package text string
---@field package frame integer
---@field package last number
---@field package live boolean
local Spinner = {}
Spinner.__index = Spinner

---Starts a spinner on stderr, with `label` next to it.
---
---It moves when the program calls `update` or `tick`: there is no timer. `done` and `fail` end it
---with a mark. Without a terminal, it prints one line when it ends.
---
---# Examples
---
---```lua no-run
---local spinner = cli.spinner("downloading")
---spinner:tick()
---spinner:done("downloaded")
---```
---@param label string
---@return std.cli.spinner spinner
function cli.spinner(label)
  local spinner = setmetatable({ text = label, frame = 0, last = 0, live = tty.is_terminal(io.stderr) }, Spinner)
  spinner:tick()
  return spinner
end

---Draws the spinner's current frame, on a terminal only.
---
---# Examples
---
---```lua no-run
---local spinner = cli.spinner("working")
---spinner:draw()
---```
function Spinner:draw()
  if self.live then
    prompt_write("\27[2K\r", tty.style(FRAMES[self.frame % #FRAMES + 1], { fg = "cyan" }), " ", self.text)
  end
end

---Advances the spinner to its next frame (at most every 80 ms).
---
---# Examples
---
---```lua no-run
---local spinner = cli.spinner("working")
---for _ = 1, 3 do spinner:tick() end
---spinner:done()
---```
function Spinner:tick()
  local now = time.monotonic()
  if now - self.last >= 0.08 then
    self.frame, self.last = self.frame + 1, now
    self:draw()
  end
end

---Changes the label, and redraws the spinner on a terminal.
---
---# Examples
---
---```lua no-run
---local spinner = cli.spinner("downloading")
---spinner:update("downloading 2 files")
---spinner:done()
---```
---@param label string the label to show
function Spinner:update(label)
  self.text = label
  self.last = 0
  self:tick()
end

local function finish(self, mark, label)
  self.text = label or self.text
  if self.live then
    prompt_write("\27[2K\r", mark, " ", self.text, "\n")
  else
    prompt_write(tty.strip(mark), " ", self.text, "\n")
  end
end

---Ends the spinner with a check mark and a label.
---
---# Examples
---
---```lua no-run
---local spinner = cli.spinner("downloading")
---spinner:done("downloaded")
---```
---@param label? string the label to end with; the current label when nil
function Spinner:done(label) finish(self, tty.style("✓", { fg = "green" }), label) end

---Ends the spinner with a cross and a label.
---
---# Examples
---
---```lua no-run
---local spinner = cli.spinner("downloading")
---spinner:fail("download failed")
---```
---@param label? string the label to end with; the current label when nil
function Spinner:fail(label) finish(self, tty.style("✗", { fg = "red" }), label) end

---A progress bar on stderr, from [`progress`].
---@class std.cli.progress
---@field package total number
---@field package count number
---@field package label string?
---@field package width integer
---@field package start number
---@field package last number
---@field package live boolean
local Progress = {}
Progress.__index = Progress

---The options of [`progress`].
---@class std.cli.ProgressOptions
---@field label? string the text before the bar
---@field width? integer the bar's width in columns (default 30)

---Starts a progress bar on stderr for `total` units. `update` sets the count, `add` adds to it, and
---`done` ends the bar. It shows the percentage, the count, the rate and the time left. Without a
---terminal, it prints one line when it is done.
---
---# Examples
---
---```lua
---local bar = cli.progress(10, {label = "copy", width = 10})
---bar:update(5)
---bar:line():find("50%", 1, true) ~= nil --> true
---```
---
---Each file of a list, copied under the bar:
---
---```lua no-run
---# local files = {"a", "b"}
---# local function copy(file) end
---local bar = cli.progress(#files, {label = "copying"})
---for _, file in ipairs(files) do copy(file) bar:add(1) end
---bar:done()
---```
---@param total number the units of work
---@param opts? std.cli.ProgressOptions
---@return std.cli.progress progress
function cli.progress(total, opts)
  if type(total) ~= "number" or total < 0 then
    error("bad argument #1 to 'progress' (a non-negative number expected)", 2)
  end
  opts = opts or {}
  local bar = setmetatable({
    total = total,
    count = 0,
    label = opts.label,
    width = opts.width or 30,
    start = time.monotonic(),
    last = 0,
    live = tty.is_terminal(io.stderr),
  }, Progress)
  bar:draw(true)
  return bar
end

-- "label [=======>      ]  45% 12/26 3.1/s 5s left"
---Returns the bar as one line of text.
---
---It shows its label, the bar, the percentage, the count, the rate and the time left, or the time it took when final.
---
---# Examples
---
---```lua
---local bar = cli.progress(4, {label = "copy", width = 8})
---bar:update(1)
---bar:line():find("25%", 1, true) ~= nil --> true
---```
---@param final? boolean whether the bar is done: it then shows the time it took
---@return string line
function Progress:line(final)
  local fraction = self.total > 0 and math.min(self.count / self.total, 1) or 1
  local filled = math.floor(fraction * self.width + 0.5)
  local bar = ("="):rep(math.max(filled - 1, 0)) .. (filled > 0 and (fraction < 1 and ">" or "=") or "")
  bar = bar .. (" "):rep(self.width - text_width(bar))
  local elapsed = time.monotonic() - self.start
  local rate = elapsed > 0 and self.count / elapsed or 0
  local parts = {}
  if self.label then parts[#parts + 1] = self.label end
  parts[#parts + 1] = "[" .. bar .. "]"
  parts[#parts + 1] = ("%3d%%"):format(math.floor(fraction * 100))
  parts[#parts + 1] = ("%s/%s"):format(fmt.number and fmt.number(self.count) or self.count, self.total)
  if rate > 0 then parts[#parts + 1] = ("%.1f/s"):format(rate) end
  if final then
    parts[#parts + 1] = time.format_duration(elapsed)
  elseif rate > 0 and self.count < self.total then
    parts[#parts + 1] = t("{time} left", { time = time.format_duration((self.total - self.count) / rate) })
  end
  return table.concat(parts, " ")
end

---Draws the bar on a terminal, at most every 50 ms unless `force` is set.
---
---# Examples
---
---```lua no-run
---local bar = cli.progress(10)
---bar:draw(true)
---```
---@param force? boolean draw now, whatever the time since the last draw
function Progress:draw(force)
  if not self.live then return end
  local now = time.monotonic()
  if force or now - self.last >= 0.05 then
    self.last = now
    prompt_write("\27[2K\r", self:line(false))
  end
end

---Sets the count, and redraws the bar on a terminal.
---
---# Examples
---
---```lua
---local bar = cli.progress(10, {width = 10})
---bar:update(3)
---bar:line():find("30%", 1, true) ~= nil --> true
---```
---@param count number the count to show
function Progress:update(count)
  self.count = count
  self:draw(false)
end

---Adds to the count, and redraws the bar on a terminal.
---
---# Examples
---
---```lua
---local bar = cli.progress(10, {width = 10})
---bar:update(3)
---bar:add(2)
---bar:line():find("50%", 1, true) ~= nil --> true
---```
---@param n? number the amount to add; 1 when nil
function Progress:add(n)
  self:update(self.count + (n or 1))
end

---Ends the bar: a terminal gets its final line, and any other stream gets one line.
---
---# Examples
---
---```lua no-run
---local bar = cli.progress(2)
---bar:add(2)
---bar:done()
---```
function Progress:done()
  if self.live then
    prompt_write("\27[2K\r", self:line(true), "\n")
  else
    prompt_write(self:line(true), "\n")
  end
end

---The options of [`table`]: the same as `fmt.table` takes.
---@class std.cli.TableOptions: std.fmt.table_options
---@field header? boolean the first row is a header, underlined (default `false`)
---@field align? ("left"|"right"|"center")[] the alignment of each column: `"left"`, `"right"` or `"center"`
---@field border? "none"|"ascii"|"rounded" the border style of the table, as `fmt.table` names it

---Returns `rows` as an aligned table: `fmt.table` with the same options.
---
---# Examples
---
---```lua
---cli.table({{"name", "size"}, {"a.txt", "1 KiB"}}, {header = true}) --> "name   size\n-----  -----\na.txt  1 KiB\n"
---```
---@param rows any[][] the rows, each a list of cells
---@param opts? std.cli.TableOptions
---@return string text the table, one line per row, with a newline at the end
function cli.table(rows, opts)
  return fmt.table(rows, opts)
end

return cli
