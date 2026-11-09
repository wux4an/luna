-- Shared by the build.lua tests (internals/specs/build-script.md): projects
-- made in temporary directories and run with luna's real binary, with an
-- empty environment but for a language and the cache.
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")

local helpers = {}

helpers.LUNA = os.getenv("LUNA") or assert(env.executable())
helpers.CACHE = os.getenv("LUNA_CACHE_DIR")

helpers.MINIMAL = '[package]\nname = "x"\nversion = "0.1.0"\n'

-- The projects made so far.
helpers.created = {}

---Removes the projects made so far and what their runs left in luna's cache
---(`<cache>/script/<hash of the root>-…`): a test file calls it when it ends.
function helpers.clean()
  local sha256 = require("luna.internal").sha256
  for _, dir in ipairs(helpers.created) do
    local key = sha256(dir):sub(1, 16)
    for _, name in ipairs(fs.list(helpers.CACHE .. "/script") or {}) do
      if name:sub(1, 17) == key .. "-" then fs.remove(helpers.CACHE .. "/script/" .. name, { recursive = true }) end
    end
    fs.remove(dir, { recursive = true })
  end
  helpers.created = {}
end

---A project in a temporary directory: files = { path = text }; a
---Luna.toml is added unless one is given.
---@param files table<string, string>
---@return string dir
function helpers.project(files)
  local dir = assert(fs.temp_dir({ prefix = "luna-script-" }))
  dir = assert(fs.realpath(dir))
  helpers.created[#helpers.created + 1] = dir
  if not files["Luna.toml"] then files["Luna.toml"] = helpers.MINIMAL end
  for path, text in pairs(files) do
    assert(fs.mkdir(dir .. "/" .. (path:match("^(.*)/[^/]*$") or "."), { parents = true }))
    assert(fs.write(dir .. "/" .. path, text))
  end
  return dir
end

---Runs `luna args…` in `dir`: the result of process.run (code, stdout, stderr).
---@param args string[]
---@param dir string
---@param vars? table<string, string> more variables
---@param opts? table more options of process.run
---@return table
function helpers.luna(args, dir, vars, opts)
  local cmd = { helpers.LUNA }
  for _, arg in ipairs(args) do cmd[#cmd + 1] = arg end
  local options = { cwd = dir, clear_env = true, env = { LUNA_LANG = "en", LUNA_CACHE_DIR = helpers.CACHE } }
  for name, value in pairs(vars or {}) do options.env[name] = value end
  for name, value in pairs(opts or {}) do options[name] = value end
  return assert(process.run(cmd, options))
end

return helpers
