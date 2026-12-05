-- `luna bridge serve` and `luna bridge add` (internals/specs/luna-bridge.md).
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local config = require("luna.cmd.lib.config")
local t = require("luna.cmd.lib.i18n")
local ui = require("luna.cmd.lib.ui")

local serve = {}

---The project of the current directory, or a user error.
---@param command string
---@return table project
function serve.project(command)
  local root = config.find(".")
  if not root then
    ui.fail(command, t("no Luna.toml in this directory or above: run `luna bridge init` first"), "E1401")
  end
  local project, err, code = config.load(root)
  if not project then ui.fail(command, err, code) end
  return project
end

---Where the luna-side modules are (absolute).
---@param project table
---@return string
function serve.modules(project)
  return project.root .. "/" .. project.bridge.modules
end

-- `luna bridge serve [--dev] [--detach]`.
function serve.run(flags)
  local project = serve.project("bridge")
  local host = require("@std.bridge.internal.host")
  local dir = host.dir(project.root)
  local child = env.get("LUNA_BRIDGE_CHILD") == "1"
  if flags.detach and not child then
    local argv = { env.executable(), "bridge", "serve" }
    if flags.dev then argv[#argv + 1] = "--dev" end
    local ok, message = host.detach(project.root, argv)
    if not ok then
      ui.fail("bridge", t("the host did not start: {message} (its log: {log})",
        { message = tostring(message), log = dir .. "/log" }), "E1402")
    end
    return 0
  end
  -- the clients' boxes find the luna-side modules, and the project's dependencies, as `luna run` does
  require("luna.internal").use_root(project.root, serve.modules(project))
  fs.mkdir(serve.modules(project), { parents = true })
  local result = host.serve({
    root = project.root,
    dev = flags.dev,
    paths_dir = serve.modules(project),
    grace = (flags.detach or child) and 10 or nil,
    stderr = not child,
  })
  if result == "running" then io.stdout:write(t("a host serves this project already"), "\n") end
  return 0
end

-- `luna bridge add <names>…`: luna add, here.
function serve.add(names, offline)
  local project = serve.project("bridge")
  local argv = { env.executable(), "add" }
  if offline then argv[#argv + 1] = "--offline" end
  for _, name in ipairs(names) do argv[#argv + 1] = name end
  local result = process.run(argv, { cwd = project.root, stdin = "inherit", stdout = "inherit", stderr = "inherit" })
  return result and result.code or 1
end

return serve
