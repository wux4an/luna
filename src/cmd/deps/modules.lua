-- Which modules a package gives and what it requires, read from its files
-- (internals/specs/dependencies.md): a luna project's `[package] modules` (default
-- `src`), else its src, lua or lib, else its root. Nothing is run: Luna.toml is parsed.
local fs = require("@std.fs")
local toml = require("@std.toml")
local names = require("luna.cmd.deps.names")
local req = require("luna.cmd.deps.req")
local t = require("luna.cmd.lib.i18n")

local modules = {}

-- Directories that are not a library's modules when its root is searched.
local NOT_MODULES = {
  test = true,
  tests = true,
  spec = true,
  specs = true,
  bench = true,
  benchmark = true,
  benchmarks = true,
  example = true,
  examples = true,
  doc = true,
  docs = true,
  scripts = true,
  vendor = true,
  build = true,
  dist = true,
}

---Every `x/y.lua` under `dir` as `{x.y = "x/y.lua"}` (`x/init.lua` is `x`).
---@param dir string
---@param opts? {skip_noise?: boolean} skip the directories that are not modules (tests, docs…)
---@return table<string, string> files module name -> path relative to `dir`
function modules.walk(dir, opts)
  local found = {}
  if not fs.is_dir(dir) then return found end
  for entry in fs.walk(dir) do
    local relative = entry.path:sub(#dir + 2)
    local top = relative:match("^([^/]+)/")
    local skip = (opts and opts.skip_noise and top and NOT_MODULES[top]) or relative:find("^%.") or relative:find("/%.")
    if not skip and entry.type == "file" and relative:match("%.lua$") then
      local name = relative:gsub("%.lua$", ""):gsub("/init$", ""):gsub("/", ".")
      if name:match("^[%w_.%-]+$") and name ~= "init" then found[name] = found[name] or relative end
    end
  end
  return found
end

---The module names a project's own files give (its modules directory, its entry's directory and `lib/`): what no
---dependency may give.
---@param config table the loaded Luna.toml
---@return table<string, string> reserved name -> who
function modules.project_reserved(config)
  local reserved = {}
  local dirs = { config.root .. "/" .. config.package.modules }
  if config.build.entry then
    local entry_dir = (config.root .. "/" .. config.build.entry):match("^(.*)/[^/]*$")
    dirs[#dirs + 1] = entry_dir
    dirs[#dirs + 1] = entry_dir .. "/lib"
  end
  for _, dir in ipairs(dirs) do
    for module in pairs(modules.walk(dir)) do reserved[module] = reserved[module] or "the project" end
  end
  return reserved
end

local function sorted(map)
  local list = {}
  for key in pairs(map) do list[#list + 1] = key end
  table.sort(list)
  return list
end

---Reads a package's Luna.toml, if it has one: where its modules are and its
---dependencies.
---@param dir string
---@return table? info `{dir = relative modules directory, requires = {{name, requirement}}}`, nil without a Luna.toml
---@return string? message
---@return string? code
local function luna_project(dir)
  local text = fs.read(dir .. "/Luna.toml")
  if not text then return nil end
  local decoded, err = toml.decode(text)
  if not decoded then return nil, ("Luna.toml: %s"):format((err:gsub("^toml%.decode: ", ""))), "E0601" end
  local package = type(decoded.package) == "table" and decoded.package or {}
  local directory = package.modules == nil and "src" or package.modules
  if type(directory) ~= "string" or directory == "" or directory:sub(1, 1) == "/" or directory:find("..", 1, true) then
    return nil,
      "Luna.toml: package.modules: " .. t("must be a relative path inside the project, without . or .. components"),
      "E0606"
  end
  local requires = {}
  local raw = decoded.dependencies
  if type(raw) == "table" then
    local list = {}
    for name in pairs(raw) do list[#list + 1] = name end
    table.sort(list)
    for _, name in ipairs(list) do
      local parsed, message, code = names.parse(name)
      if not parsed then return nil, "Luna.toml: dependencies." .. name .. ": " .. message, code end
      local requirement, problem = req.parse(raw[name])
      if not requirement then return nil, "Luna.toml: dependencies." .. name .. ": " .. problem, "E0603" end
      requires[#requires + 1] = { name = parsed.name, requirement = requirement }
    end
  end
  return { dir = directory, requires = requires }
end

---The modules and requirements of a package's tree.
---@param dir string the tree
---@return {modules: table<string, string>, requires: {name: string, requirement: table}[], names: string[]}? info
---  `modules`: name -> file relative to the tree
---@return string? message
---@return string? code
function modules.of_tree(dir)
  local project, message, code = luna_project(dir)
  if message then return nil, message, code end
  local files, requires
  if project then
    local base = project.dir == "." and dir or (dir .. "/" .. project.dir)
    files = {}
    for name, relative in pairs(modules.walk(base)) do
      files[name] = project.dir == "." and relative or (project.dir .. "/" .. relative)
    end
    requires = project.requires
  else
    -- src, lua or lib when the repository has one, else its root.
    local base, prefix = dir, nil
    for _, parent in ipairs({ "src", "lua", "lib" }) do
      if fs.is_dir(dir .. "/" .. parent) then
        base, prefix = dir .. "/" .. parent, parent
        break
      end
    end
    files, requires = {}, {}
    for name, relative in pairs(modules.walk(base, { skip_noise = true })) do
      files[name] = prefix and (prefix .. "/" .. relative) or relative
    end
  end
  return { modules = files, requires = requires, names = sorted(files) }
end

return modules
