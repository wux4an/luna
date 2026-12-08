-- The process that runs build.lua (internals/specs/build-script.md): luna
-- started as `luna build --script <request>` by luna.cmd.build.script, with
-- an empty environment. It runs the script, collects what the script asks
-- of @std.build and leaves the results for the driver; whatever the script
-- does, the driver's own process is not the one that does it.
local fs = require("@std.fs")
local inputs = require("luna.cmd.build.inputs")
local permissions = require("luna.cmd.build.permissions")
local results = require("luna.cmd.build.results")
local t = require("luna.cmd.lib.i18n")

local child = {}

---A module name a script may generate: dotted identifiers, not luna's or @std's.
---@param name any
---@return boolean ok
---@return string? problem
function child.valid_module(name)
  if type(name) ~= "string" or name == "" then return false, t("a module name is dotted identifiers, as tools.names") end
  for part in (name .. "."):gmatch("([^.]*)%.") do
    if not part:match("^[%a_][%w_]*$") then return false, t("a module name is dotted identifiers, as tools.names") end
  end
  local first = name:match("^[^.]+")
  if first == "luna" or first == "std" then return false, t("the names luna and std are luna's") end
  return true
end

---A file path a script may generate: relative, inside build.out's files. On Windows `\` separates
---components too, and `:` starts a drive or a stream: neither may appear.
---@param path any
---@return boolean ok
---@return string? problem
function child.valid_path(path)
  if type(path) ~= "string" or path == "" or path:find("%c") or permissions.is_absolute(path)
    or (permissions.is_windows() and path:find("[\\:]")) then
    return false, t("a file path is relative, as data/table.txt")
  end
  for part in (path .. "/"):gmatch("([^/]*)/") do
    if part == "" or part == "." or part == ".." then return false, t("a file path has no empty, . or .. part") end
  end
  return true
end

-- Writes `content` to `path` (directories made) and returns nil, or the error.
local function put(path, content, base, call, where)
  -- Never through a link (a program the script ran may have left one here).
  local link = require("luna.cmd.lib.paths").link_below(base, path:sub(#base + 2))
  if link then
    error(("%s: %s"):format(where(), t("{call}: {path} is a link, and build.lua does not write through links (E1103)",
      { call = call, path = link })), 0)
  end
  local dir = path:match("^(.*)/[^/]*$")
  local ok, err = fs.mkdir(dir, { parents = true })
  if ok then ok, err = fs.write(path, content) end
  if not ok then error(err, 0) end
end

---The collector the script's calls reach through @std.build.
---@param request table
---@return table host
---@return table run what goes into the results
local function new_host(request)
  local run = {
    version = request.version,
    out = request.out,
    luna = request.luna,
    target = request.target.triple,
    mode = request.mode,
    config = request.config,
    modules = {},
    files = request.out .. "/files",
    file_paths = {},
    warnings = {},
    inputs = {},
    natives = {},
    installs = {},
  }
  -- Names of modules and of native modules: one each.
  local modules = {}
  local host = {}

  -- Where the script called, as "build.lua:12": the first frame that is
  -- not luna's own (this file, @std.build).
  local function where()
    local level = 2
    while true do
      local info = debug.getinfo(level, "Sl")
      if not info then return request.script end
      if info.source:sub(1, 1) == "@" and not info.source:find("^@std/") and not info.source:find("^@src/cmd/") then
        return ("%s:%d"):format(info.short_src, info.currentline)
      end
      level = level + 1
    end
  end

  -- What the script read, with its digest now (luna.cmd.build.inputs).
  local recorded = {}
  host.where = where

  function host.record(kind, key, digest)
    local id = kind .. "\0" .. key
    if recorded[id] then return end
    recorded[id] = true
    run.inputs[#run.inputs + 1] = { kind, key, digest or inputs.digest(kind, key, request.root, request.env) }
  end

  host.names, host.natives, host.installs = modules, run.natives, run.installs
  -- The hashes of what the script fetched (tools.fetch): the fetch cache's
  -- entries it may read.
  host.fetched = {}
  host.grants = request.grants
  host.permissions = require("luna.cmd.build.permissions").new(request, where, host.record)

  function host.env(name)
    if type(name) ~= "string" then error(("%s: %s"):format(where(), t("an environment variable's name is a string")), 0) end
    if name:find("%c") then error(("%s: %s"):format(where(), t("a name has no control characters")), 0) end
    local allowed, message = host.permissions.check("env", name, "build.env()")
    if not allowed then return nil, message, "permission" end
    host.record("env", name)
    return request.env[name]
  end

  function host.input(path)
    if type(path) ~= "string" or path == "" then
      error(("%s: %s"):format(where(), t("an input is the path of a file")), 0)
    end
    -- Hashing a file is reading it: the rules of any other read.
    local real = host.canonical(path)
    local allowed, message = host.read_check(real, "build.input()", path)
    if not allowed then
      error({ code = "E1102", message = message, text = where() .. ": " .. message }, 0)
    end
    if fs.is_dir(real) then error(("%s: %s"):format(where(), t("an input is the path of a file")), 0) end
    host.record("file", real)
  end

  function host.module(name, source)
    local ok, problem = child.valid_module(name)
    if not ok then error(("%s: %s"):format(where(), problem), 0) end
    if type(source) ~= "string" then error(("%s: %s"):format(where(), t("the source of a module is a string")), 0) end
    if modules[name] then error(("%s: %s"):format(where(), t("the module {name} is generated twice", { name = name })), 0) end
    modules[name] = true
    local file = ("%s/modules/%s.lua"):format(request.out, name)
    put(file, source, request.out, "build.module", where)
    run.modules[#run.modules + 1] = { name = name, file = file }
  end

  function host.file(path, content)
    local ok, problem = child.valid_path(path)
    if not ok then error(("%s: %s"):format(where(), problem), 0) end
    if type(content) ~= "string" then error(("%s: %s"):format(where(), t("the content of a file is a string")), 0) end
    put(run.files .. "/" .. path, content, request.out, "build.file", where)
    run.file_paths[#run.file_paths + 1] = path
  end

  local compiled = require("luna.cmd.build.compile").new(request, host)
  for name, fn in pairs(compiled) do host[name] = fn end
  for name, fn in pairs(require("luna.cmd.build.tools").new(request, host, compiled)) do host[name] = fn end

  -- A message is text: a value of the script is never turned into one by
  -- running its code (__tostring).
  local function text_of(message)
    if type(message) == "string" or type(message) == "number" then return message end
    return "(" .. type(message) .. ")"
  end

  function host.warn(message)
    run.warnings[#run.warnings + 1] = ("%s: %s"):format(where(), text_of(message))
  end

  -- What the script says it made (luna.cmd.build.summary): data, kept in the results for the driver to write.
  function host.summary(spec)
    if run.summary then error(("%s: %s"):format(where(), t("build.summary is called once")), 0) end
    local kept, problem = require("luna.cmd.build.summary").check(spec)
    if not kept then error(("%s: %s"):format(where(), problem), 0) end
    run.summary = kept
  end

  function host.fail(message)
    error(("%s: %s"):format(where(), text_of(message)), 0)
  end

  return host, run
end

-- The fields of @std.build (what the script knows).
-- A copy of a table of plain values: what the script changes is its own.
local function duplicate(value)
  if type(value) ~= "table" then return value end
  local copy = {}
  for key, item in pairs(value) do copy[key] = duplicate(item) end
  return copy
end

local function install_fields(build, request)
  build.target, build.host, build.mode = duplicate(request.target), duplicate(request.host), request.mode
  build.root, build.out, build.package = request.root, request.out .. "/work", duplicate(request.package)
  build.jobs = request.jobs
end

---Runs the build script of a request and writes its results.
---@param request_path string
---@return integer status 0 when the script finished
function child.run(request_path)
  local request = assert(results.load(request_path), "the request cannot be read")
  -- Nothing of an earlier run stays (what it installed is found again by
  -- the driver's check of the results).
  fs.remove(request.out .. "/modules", { recursive = true })
  fs.remove(request.out .. "/files", { recursive = true })
  fs.remove(request.out .. "/work", { recursive = true })
  assert(fs.mkdir(request.out .. "/work", { parents = true }))
  local environment = require("@std.env")
  -- The command's variables that the driver gave this process: kept here,
  -- out of its environment, and read only through build.env (granted).
  local given = {}
  for name, value in pairs(environment.all()) do
    local plain = name:match("^" .. inputs.ENV_PREFIX .. "(.+)$")
    if plain then
      given[plain] = value
      environment.unset(name)
    end
  end
  setmetatable(request.env, { __index = given })
  -- The same text on every machine: local time is UTC.
  environment.set("TZ", "UTC")
  local host, run = new_host(request)
  package.loaded["luna.build.host"] = host
  local build = require("@std.build")
  install_fields(build, request)

  local world = require("luna.cmd.build.sandbox").new(request, host, build)
  -- The script is read like any other file of the project: a build.lua that
  -- is a link leading out of it is a read outside (and its text could reach
  -- an error message).
  local script_path = request.root .. "/" .. request.script
  local source, read_err
  local allowed, refusal_text = host.read_check(host.canonical(script_path), "build.lua", script_path)
  if allowed then
    source, read_err = fs.read(script_path)
    host.record("file", script_path)
  else
    read_err = { code = "E1102", text = refusal_text }
  end
  local chunk, err
  if source then chunk, err = loadstring(source, "@" .. request.script) else err = read_err end
  local ok = chunk ~= nil
  if chunk then
    setfenv(chunk, world.environment(true))
    ok, err = pcall(chunk)
  end
  run.ok = ok
  if not ok then
    -- A refusal of the sandbox is an object with its own code.
    local refusal = type(err) == "table" and type(rawget(err, "code")) == "string"
      and type(rawget(err, "text")) == "string"
    local message = refusal and rawget(err, "text")
    if not message then
      -- (an error object is not turned into text: that would run its __tostring)
      message = (type(err) == "string" or type(err) == "number") and err or
        "(error object is a " .. type(err) .. " value)"
    end
    run.error = { message = message, code = refusal and rawget(err, "code") or "E1101" }
  end
  host.cleanup()
  local saved, save_err = results.save(request.results, run)
  if not saved then
    io.stderr:write(save_err, "\n")
    return 2
  end
  return ok and 0 or 1
end

return child
