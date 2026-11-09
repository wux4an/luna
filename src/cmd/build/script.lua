-- build.lua, from the command's side (internals/specs/build-script.md): finds
-- the script, runs it in a child luna (luna.cmd.build.child) and hands
-- back what it generated. luna build, luna run and luna test call `run`
-- before they build.
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local results = require("luna.cmd.build.results")
local runtime = require("luna.cmd.build.runtime")
local t = require("luna.cmd.lib.i18n")
local ui = require("luna.cmd.lib.ui")
local internal = require("luna.internal")

local script = {}

script.DEFAULT = "build.lua"

---The project's build script: `[build] script`, or build.lua when it
---exists; nil when the project has none (`script = false`, or no file).
---@param project table the loaded Luna.toml
---@return string? path absolute
---@return string? message
---@return string? code
function script.path(project)
  local setting = project.build.script
  if setting == false then return nil end
  if setting == nil then
    local default = project.root .. "/" .. script.DEFAULT
    return fs.is_file(default) and default or nil
  end
  local path = project.root .. "/" .. setting
  if not fs.is_file(path) then
    return nil, t("the build script {path} does not exist", { path = setting }), "E1105"
  end
  return path
end

-- The platform table of a triple.
local function platform(triple)
  return { os = "linux", arch = triple:match("^[^-]+"), triple = triple }
end

-- The variables that keep the child's messages in the user's language and
-- colours; everything else stays out.
local PASSED = { "LUNA_LANG", "LANG", "LC_ALL", "LC_MESSAGES", "NO_COLOR", "TERM", "COLORTERM" }

-- "build.lua:12: text" with the script's path as the user sees it.
local function shown(message, project, path)
  local relative = path:sub(#project.root + 2)
  local prefix = relative .. ":"
  if message:sub(1, #prefix) == prefix then
    return require("luna.cmd.lib.paths").from_cwd(path) .. ":" .. message:sub(#prefix + 1)
  end
  return message
end

---Runs the project's build script for a target and a mode, when it has one,
---and ends the command with its error when it fails.
---@param project table the loaded Luna.toml
---@param options {target: {triple: string}, mode: string}
---@return {results: string, out: string, modules: {name: string, file: string}[], files: string}? run nil without a script
function script.run(project, options)
  local path, path_err, path_code = script.path(project)
  if path_err then ui.fail("build", path_err, path_code) end
  if not path then return nil end

  local cache, cache_err, cache_code = runtime.cache_dir()
  if not cache then ui.fail("build", cache_err, cache_code) end
  local key = internal.sha256(project.root):sub(1, 16)
  local dir = ("%s/script/%s-%s-%s"):format(cache, key, options.target.triple, options.mode)
  local ok, mkdir_err = fs.mkdir(dir .. "/out", { parents = true })
  if not ok then ui.fail("build", mkdir_err, "E0001") end

  local request = {
    root = project.root,
    script = path:sub(#project.root + 2),
    out = dir .. "/out",
    results = dir .. "/results.lua",
    target = platform(options.target.triple),
    host = platform(internal.host_triple()),
    mode = options.mode,
    package = project.package,
    jobs = env.cpus(),
    env = env.all(),
    allow = project.build.allow,
  }
  local saved, save_err = results.save(dir .. "/request.lua", request)
  if not saved then ui.fail("build", save_err, "E0001") end
  fs.remove(request.results)

  local vars = {}
  for _, name in ipairs(PASSED) do vars[name] = os.getenv(name) end
  io.stdout:flush()
  io.stderr:flush()
  local child, spawn_err = process.spawn({ internal.self_exe(), "build", "--script", dir .. "/request.lua" }, {
    cwd = project.root,
    clear_env = true,
    env = vars,
    stdin = "inherit",
    stdout = "inherit",
    stderr = "inherit",
  })
  if not child then ui.fail("build", spawn_err, "E0002") end
  local result, wait_err = child:wait()
  if not result then ui.fail("build", wait_err, "E0002") end

  local run = results.load(request.results)
  if not run then
    local how = result.code and t("exit code {code}", { code = result.code })
      or t("signal {signal}", { signal = result.signal })
    ui.fail("build", t("{script} ended before it finished ({how})", { script = request.script, how = how }), "E1101")
  end
  for _, warning in ipairs(run.warnings or {}) do
    ui.warn(shown(warning, project, path), "W1101")
  end
  if not run.ok then
    ui.fail("build", shown(run.error.message, project, path), run.error.code)
  end
  run.out = dir .. "/out"
  run.results = request.results
  return run
end

return script
