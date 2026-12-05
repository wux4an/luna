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

local function path_field(default, or_false, or_root)
  return schema.custom(function(value)
    if value == false and or_false then return true end
    if type(value) ~= "string" then return false, or_false and t("must be a string or false") or t("must be a string") end
    -- (the project's own directory, "." — for a project that installs where it stands)
    if value == "." and or_root then return true end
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
      -- where a library's modules are (internals/specs/dependencies.md)
      modules = path_field("src"),
    }, { "name", "version", "description", "modules" }),
    build = section({
      -- false: no Lua program, only build.lua (internals/specs/build-script.md)
      entry = path_field("src/main.lua", true),
      output = path_field("dist", false, true),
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
      -- build.lua (internals/specs/build-script.md): absent means build.lua
      -- when it exists; false, no script.
      script = schema.optional(schema.custom(function(value)
        if value == false then return true end
        if type(value) ~= "string" then return false, t("must be a string or false") end
        if not clean_path(value) then return false, PATH_RULE end
        return true
      end)),
      allow = schema.custom(function(value)
        local list = string_list(value)
        if not list then return false, t("must be an array of strings") end
        for _, text in ipairs(list) do
          local permission, problem = require("luna.cmd.build.permissions").parse(text)
          if not permission then return false, text .. ": " .. problem end
        end
        return true, list
      end, nil, { default = toml.array({}) }),
    }, { "entry", "output", "optimize", "targets", "script", "allow" }, { default = {} }),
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
    -- luna bridge (internals/specs/luna-bridge.md): the luna side of an engine's scripts.
    bridge = section({
      std = schema.custom(function(value)
        local list = string_list(value)
        if not list then return false, t("must be an array of strings") end
        return true, list
      end, nil, { default = toml.array({}) }),
      modules = path_field("bridge"),
    }, { "std", "modules" }, { default = {} }),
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
  { strict = true, order = { "package", "build", "test", "lint", "bridge", "fmt", "doc" }, messages = { unknown = t("unknown table") } })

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

-- Control characters (ASCII, C1: U+0080–U+009F) and the bidi overrides and isolates
-- (U+202A–U+202E, U+2066–U+2069) that a terminal would act on or a reader be misled by.
local function unsafe_text(text)
  return text:find("[%c\127]") ~= nil or text:find("\194[\128-\159]") ~= nil
    or text:find("\226\128[\170-\174]") ~= nil or text:find("\226\129[\166-\169]") ~= nil
end

-- `[tasks.<name>]` (internals/specs/luna-task.md): a name, then keys. Not in
-- SCHEMA: the names are the user's, and a task refers to the others.
local TASK_KEYS = { "desc", "script", "luna", "depends", "env" }

local function is_table(value)
  return type(value) == "table" and getmetatable(value) ~= toml.array
end

---A cycle among the tasks' `depends`, as the names along it (the first
---repeated at the end), or nil. Tasks are tried in name order.
---@param tasks table<string, {depends: string[]}>
---@return string[]?
function config.find_cycle(tasks)
  local names = {}
  for name in pairs(tasks) do names[#names + 1] = name end
  table.sort(names)
  local state, stack = {}, {}
  local function visit(name)
    if state[name] == "done" then return nil end
    if state[name] == "visiting" then
      local path = {}
      for i = #stack, 1, -1 do
        table.insert(path, 1, stack[i])
        if stack[i] == name then break end
      end
      path[#path + 1] = name
      return path
    end
    state[name] = "visiting"
    stack[#stack + 1] = name
    for _, dep in ipairs(tasks[name].depends) do
      if tasks[dep] then
        local path = visit(dep)
        if path then return path end
      end
    end
    stack[#stack] = nil
    state[name] = "done"
  end
  for _, name in ipairs(names) do
    local path = visit(name)
    if path then return path end
  end
end

-- `[dependencies]` (internals/specs/dependencies.md): a name -> a requirement. Not in
-- SCHEMA: the names are the user's.
-- -> {[name] = {name, requirement}} | nil, "dependencies.<name>: problem", code
local function check_dependencies(raw)
  if raw == nil then return {} end
  if not is_table(raw) then return nil, "dependencies: " .. t("must be a table"), "E0603" end
  local list = {}
  for name in pairs(raw) do list[#list + 1] = tostring(name) end
  table.sort(list)
  local names = require("luna.cmd.deps.names")
  local requirements = require("luna.cmd.deps.req")
  local out = {}
  for _, name in ipairs(list) do
    local where = "dependencies." .. name
    local parsed, problem, code = names.parse(name)
    if not parsed then return nil, where .. ": " .. problem, code end
    local value = raw[name]
    if is_table(value) then
      for key in pairs(value) do
        if key ~= "version" and key ~= "commit" then
          return nil,
            where .. "." .. tostring(key) .. ": " .. t("unknown key"), "E0602"
        end
      end
    end
    local requirement
    requirement, problem = requirements.parse(value)
    if not requirement then return nil, where .. ": " .. problem, "E0603" end
    out[parsed.name] = { name = parsed.name, requirement = requirement }
  end
  return out
end

-- One task's table -> task | nil, key (or nil), problem, code
local function check_task(raw)
  if not is_table(raw) then return nil, nil, t("must be a table"), "E0603" end
  local known = {}
  for _, key in ipairs(TASK_KEYS) do known[key] = true end
  local keys = {}
  for key in pairs(raw) do keys[#keys + 1] = tostring(key) end
  table.sort(keys)
  for _, key in ipairs(keys) do
    if not known[key] then return nil, key, t("unknown key"), "E0602" end
  end
  local task = { depends = {}, env = {} }
  for _, key in ipairs({ "desc", "script" }) do
    if raw[key] ~= nil then
      if type(raw[key]) ~= "string" then return nil, key, t("must be a string"), "E0603" end
      if key == "script" and not clean_path(raw[key]) then return nil, key, PATH_RULE, "E0606" end
      -- One line of plain text: a listing prints it as it is, to a terminal.
      -- (also the C1 controls, U+0080–U+009F, and the bidi overrides and isolates, in UTF-8)
      if key == "desc" and unsafe_text(raw[key]) then
        return nil, key, t("must be one line without control characters"), "E0603"
      end
      task[key] = raw[key]
    end
  end
  if raw.luna ~= nil then
    local list = string_list(raw.luna)
    if not list or #list == 0 then return nil, "luna", t("must be a non-empty array of strings"), "E0603" end
    task.luna = list
  end
  if raw.depends ~= nil then
    local list = string_list(raw.depends)
    if not list then return nil, "depends", t("must be an array of strings"), "E0603" end
    task.depends = list
  end
  if raw.env ~= nil then
    if not is_table(raw.env) then return nil, "env", t("must be a table of strings"), "E0603" end
    for key, value in pairs(raw.env) do
      if type(key) ~= "string" or key == "" or key:find("=", 1, true) or type(value) ~= "string" then
        return nil, "env", t("must be a table of strings"), "E0603"
      end
      if key:find("\0", 1, true) or value:find("\0", 1, true) then
        return nil, "env", t("names and values cannot contain a NUL character"), "E0603"
      end
      task.env[key] = value
    end
  end
  if task.script and task.luna then
    return nil, nil, t("script and luna cannot both be set"), "E1005"
  end
  if not task.script and not task.luna and #task.depends == 0 then
    return nil, nil, t("has nothing to run: set script, luna or depends"), "E1006"
  end
  return task
end

-- The [tasks] table -> {name = task} | nil, "tasks.<name>[.<key>]: problem", code
local function check_tasks(raw)
  if raw == nil then return {} end
  if not is_table(raw) then return nil, "tasks: " .. t("must be a table"), "E0603" end
  local names = {}
  for name in pairs(raw) do names[#names + 1] = tostring(name) end
  table.sort(names)
  local tasks = {}
  for _, name in ipairs(names) do
    local where = "tasks." .. name
    if #name > 64 or not name:match("^[a-z0-9][a-z0-9_:-]*$") then
      return nil, where .. ": " .. t("must match [a-z0-9][a-z0-9_:-]* (at most 64 characters)"), "E1008"
    end
    local task, key, problem, code = check_task(raw[name])
    if not task then
      return nil, where .. (key and "." .. key or "") .. ": " .. problem, code
    end
    tasks[name] = task
  end
  for _, name in ipairs(names) do
    for _, dep in ipairs(tasks[name].depends) do
      if not tasks[dep] then
        return nil, ("tasks.%s.depends: %s"):format(name, t("{name} is not a task", { name = dep })), "E1003"
      end
    end
  end
  local cycle = config.find_cycle(tasks)
  if cycle then
    return nil, ("tasks.%s.depends: %s"):format(cycle[1],
      t("dependency cycle: {path}", { path = table.concat(cycle, " → ") })), "E1002"
  end
  return tasks
end

-- decoded: the table from toml.decode -> config | nil, "Luna.toml: <problem>", code
function config.validate(decoded)
  local rest, raw_tasks, raw_dependencies = decoded, nil, nil
  if type(decoded) == "table" and (decoded.tasks ~= nil or decoded.dependencies ~= nil) then
    rest = {}
    for key, value in pairs(decoded) do
      if key ~= "tasks" and key ~= "dependencies" then rest[key] = value end
    end
    raw_tasks, raw_dependencies = decoded.tasks, decoded.dependencies
  end
  local result, err = SCHEMA:validate(rest)
  if not result then
    return nil, config.FILE .. ": " .. err, code_of(err)
  end
  local code
  result.tasks, err, code = check_tasks(raw_tasks)
  if not result.tasks then
    return nil, config.FILE .. ": " .. err, code
  end
  result.dependencies, err, code = check_dependencies(raw_dependencies)
  if not result.dependencies then
    return nil, config.FILE .. ": " .. err, code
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
