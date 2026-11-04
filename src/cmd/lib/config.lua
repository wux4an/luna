-- Projects: the Luna.toml schema, its validation and the discovery of the
-- project root (internals/specs/project.md). Shared by build, run, test and init.
local fs = require("@std.fs")
local schema = require("@std.schema")
local toml = require("@std.toml")
local targets = require("luna.cmd.build.targets")
local t = require("luna.cmd.lib.i18n")
local internal = require("luna.internal")

local config = {}

config.FILE = "Luna.toml"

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

local PATH_RULE = t("must be a relative path inside the project, without . or .. components")

-- A package name: [a-z][a-z0-9_-]*, at most 64 characters.
function config.valid_name(name)
  return type(name) == "string" and #name <= 64 and name:match("^[a-z][a-z0-9_-]*$") ~= nil
end

local function path_field(default)
  return schema.custom(function(value)
    if type(value) ~= "string" then return false, t("must be a string") end
    if not clean_path(value) then return false, PATH_RULE end
    return true
  end, nil, { default = default })
end

-- A TOML array of strings, as a plain list.
local function string_list(value)
  if type(value) ~= "table" or getmetatable(value) ~= toml.array then return nil end
  local out = {}
  for i, item in ipairs(value) do
    if type(item) ~= "string" then return nil end
    out[i] = item
  end
  return out
end

local function whole(minimum, problem, default)
  return schema.custom(function(value)
    if type(value) == "number" and value == math.floor(value) and value >= minimum then return true end
    return false, problem
  end, nil, { default = default })
end

-- Luna.toml (internals/specs/project.md): strict tables, every key known.
local function section(fields, order, opts)
  opts = opts or {}
  opts.strict, opts.plain, opts.order = true, true, order
  opts.messages = { required = t("required table"), type = t("must be a table"), unknown = t("unknown key") }
  return schema.table(fields, opts)
end

-- `[doc.theme]` (internals/specs/luna-doc.md): a colour per name of
-- luna.cmd.doc.theme, and the same in its `dark` table.
local function theme_schema()
  local names = require("luna.cmd.doc.theme").NAMES
  local function colours(extra)
    local fields, order = {}, {}
    for _, entry in ipairs(names) do
      fields[entry[1]] = schema.optional(schema.custom(function(value)
        if require("luna.cmd.doc.theme").is_colour(value) then return true end
        return false, t("must be a colour as #rrggbb")
      end))
      order[#order + 1] = entry[1]
    end
    if extra then
      fields.dark = schema.optional(extra)
      order[#order + 1] = "dark"
    end
    return section(fields, order)
  end
  return colours(colours())
end

local SCHEMA = schema.table({
    package = section({
      name = schema.custom(function(value)
        if type(value) ~= "string" then return false, t("must be a string") end
        if not config.valid_name(value) then
          return false, t("must match [a-z][a-z0-9_-]* (at most 64 characters)")
        end
        return true
      end),
      version = schema.custom(function(value)
        if type(value) ~= "string" then return false, t("must be a string") end
        local core, rest = value:match("^(%d+%.%d+%.%d+)(.*)$")
        if not core or not (rest == "" or rest:match("^[-+][0-9A-Za-z.+-]+$")) then
          return false, t("must be MAJOR.MINOR.PATCH (e.g. 0.1.0)")
        end
        return true
      end),
      description = schema.optional(schema.string()),
    }, { "name", "version", "description" }),
    build = section({
      entry = path_field("src/main.lua"),
      output = path_field("dist"),
      optimize = schema.one_of({ "speed", "size", "debug" },
        { default = "speed", messages = { type = t("must be speed, size or debug") } }),
      targets = schema.custom(function(value)
        local list = string_list(value)
        if not list then return false, t("must be an array of strings") end
        for _, spec in ipairs(list) do
          local ok, target_err = targets.resolve(spec, internal.host_triple())
          if not ok then return false, target_err end
        end
        return true, list
      end, nil, { default = toml.array({}) }),
    }, { "entry", "output", "optimize", "targets" }, { default = {} }),
    test = section({
      paths = schema.custom(function(value)
        local list = string_list(value)
        if not list then return false, t("must be an array of strings") end
        for _, path in ipairs(list) do
          if not clean_path(path) then return false, path .. ": " .. PATH_RULE end
        end
        return true, list
      end, nil, { default = toml.array({ "tests", "src" }) }),
      timeout = whole(0, t("must be a whole number of seconds, 0 or more"), 60),
      jobs = whole(0, t("must be a whole number, 0 or more"), 0),
    }, { "paths", "timeout", "jobs" }, { default = {} }),
    -- luna lint (internals/specs/luna-lint.md): levels by code, name or group.
    lint = section({
      enabled = schema.boolean({ default = true }),
      exclude = schema.custom(function(value)
        local list = string_list(value)
        if not list then return false, t("must be an array of strings") end
        return true, list
      end, nil, { default = toml.array({}) }),
      globals = schema.custom(function(value)
        local list = string_list(value)
        if not list then return false, t("must be an array of strings") end
        return true, list
      end, nil, { default = toml.array({}) }),
      levels = schema.custom(function(value)
        if type(value) ~= "table" or getmetatable(value) == toml.array then return false, t("must be a table") end
        local codes = require("luna.cmd.diagnostics.codes")
        for key, level in pairs(value) do
          if not codes.GROUPS[key] and not (codes.get(key) and codes.get(key).kind == "lint") then
            return false, t("{key}: no such lint or group", { key = tostring(key) })
          end
          if level ~= "allow" and level ~= "warn" and level ~= "deny" then
            return false, t("{key}: must be allow, warn or deny", { key = tostring(key) })
          end
        end
        return true, value
      end, nil, { default = {} }),
    }, { "enabled", "exclude", "globals", "levels" }, { default = {} }),
    -- luna fmt (internals/specs/luna-fmt.md): any option of its style, by name.
    fmt = schema.custom(function(value)
      if type(value) == "table" and getmetatable(value) == toml.array then return false, t("must be a table") end
      return require("luna.cmd.fmt.style").check(value)
    end, nil, { default = {} }),
    -- luna doc (internals/specs/luna-doc.md): the site and where it links.
    doc = section({
        output = path_field("dist/doc"),
        title = schema.optional(schema.string()),
        logo = schema.optional(path_field()),
        favicon = schema.optional(path_field()),
        accent = schema.optional(schema.custom(function(value)
          if type(value) == "string" and value:match("^#%x%x%x%x%x%x$") then return true end
          return false, t("must be a colour as #rrggbb")
        end)),
        css = schema.optional(path_field()),
        theme = schema.optional(theme_schema()),
        fonts = schema.one_of({ "luna", "system" },
          { default = "luna", messages = { type = t("must be luna or system") } }),
        guides = path_field("docs"),
        source = schema.optional(schema.string()),
        std_url = schema.optional(schema.string()),
        language = schema.one_of({ "en", "es", "pt", "fr", "it", "ro", "ca" },
          { default = "en", messages = { type = t("must be one of en, es, pt, fr, it, ro, ca") } }),
        exclude = schema.custom(function(value)
          local list = string_list(value)
          if not list then return false, t("must be an array of strings") end
          return true, list
        end, nil, { default = toml.array({}) }),
        private = schema.boolean({ default = false }),
        links = schema.custom(function(value)
          if type(value) ~= "table" or getmetatable(value) == toml.array then return false, t("must be a table") end
          for name, url in pairs(value) do
            if type(url) ~= "string" or not url:match("^%a[%w+.-]*://") then
              return false, t("{key}: must be a URL (https://…)", { key = tostring(name) })
            end
          end
          return true, value
        end, nil, { default = {} }),
        examples = schema.custom(function(value)
          local list = string_list(value)
          if not list then return false, t("must be an array of strings") end
          for _, path in ipairs(list) do
            if not clean_path(path) then return false, path .. ": " .. PATH_RULE end
          end
          return true, list
        end, nil, { default = toml.array({ "examples", "tests" }) }),
      },
      { "output", "title", "logo", "favicon", "accent", "css", "theme", "fonts", "guides", "source", "std_url",
        "language",
        "exclude", "private", "links", "examples" }, { default = {} }),
  },
  { strict = true, order = { "package", "build", "test", "lint", "fmt", "doc" }, messages = { unknown = t("unknown table") } })

-- The code of a schema problem (internals/specs/luna-lint.md), by the message
-- luna gave it; anything else is a value of the wrong kind.
local function code_of(err)
  for message, code in pairs({
    [t("unknown key")] = "E0602", [t("unknown table")] = "E0602",
    [t("must match [a-z][a-z0-9_-]* (at most 64 characters)")] = "E0604",
    [t("must be MAJOR.MINOR.PATCH (e.g. 0.1.0)")] = "E0605", [PATH_RULE] = "E0606",
  }) do
    if err:find(message, 1, true) then return code end
  end
  return "E0603"
end

-- decoded: the table from toml.decode -> config | nil, "Luna.toml: <problem>", code
function config.validate(decoded)
  local result, err = SCHEMA:validate(decoded)
  if not result then
    return nil, config.FILE .. ": " .. err, code_of(err)
  end
  return result
end

-- dir: where to start -> absolute path of the nearest directory (dir or an
-- ancestor) that holds a Luna.toml | nil
function config.find(dir)
  local absolute = fs.realpath(dir)
  return absolute and internal.find_root(absolute)
end

-- root: absolute path of the project -> config (with .root) | nil, error, code
function config.load(root)
  local text, read_err = fs.read(root .. "/" .. config.FILE)
  if not text then
    return nil, read_err, "E0001"
  end
  local decoded, err = toml.decode(text)
  if not decoded then
    local line, message = err:match("^toml%.decode: line (%d+): (.*)$")
    return nil, line and ("%s:%s: %s"):format(config.FILE, line, message)
      or (config.FILE .. ": " .. err:gsub("^toml%.decode: ", "")), "E0601"
  end
  local result, code
  result, err, code = config.validate(decoded)
  if not result then
    return nil, err, code
  end
  result.root = root
  return result
end

return config
