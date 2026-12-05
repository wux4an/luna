-- The REPL in a project (internals/specs/luna-repl.md): the modules are found as `luna run` finds them, and
-- the project's entry is not run. Called before the session's box is made, since a box takes the program's
-- `package.path` and root as they are then.
local fs = require("@std.fs")
local config = require("luna.cmd.lib.config")
local ui = require("luna.cmd.lib.ui")
local internal = require("luna.internal")

local project = {}

---Makes the modules findable: the entry's directory and its `lib/`, `.luna/deps` with its mirror made to match
---`Luna.lock`, and the modules `build.lua` generates (it runs first, for the host in debug mode, as in `luna
---run`). Outside a project, the current directory. A failure ends the command with its error, as in `luna
---run`.
---@return {root: string?, dir: string, modules: {name: string, file: string}[], natives: string[]} info
function project.open()
  local cwd = fs.realpath(".") or "."
  local root = config.find(".")
  if not root then
    internal.use_root(cwd, cwd)
    return { dir = cwd, modules = {}, natives = {} }
  end
  local loaded, message, code = config.load(root)
  if not loaded then ui.fail("repl", message, code) end
  local ok, deps_message, deps_code = require("luna.cmd.deps.project").ensure(root, { offline = false })
  if not ok then ui.fail("repl", deps_message, deps_code) end
  local generated = require("luna.cmd.build.script").run(loaded, {
    target = { triple = internal.host_triple() },
    mode = "debug",
    flags = {},
  })
  local entry = loaded.build.entry
  local dir = entry and entry:match("^(.*)/[^/]*$")
  dir = dir and (root .. "/" .. dir) or root
  internal.use_root(root, dir)
  local natives = {}
  for _, native in ipairs(generated and generated.natives or {}) do natives[#natives + 1] = native.name end
  return { root = root, dir = dir, project = loaded, modules = generated and generated.modules or {}, natives = natives }
end

return project
