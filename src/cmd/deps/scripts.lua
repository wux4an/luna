-- The build.lua of dependencies (internals/specs/dependencies.md): run before the
-- dependent's own, in the same sandbox, with prompts that name the dependency;
-- the root project's `[build] allow` grants nothing to a dependency (only the
-- command's flags and the prompt do). What they generate (modules, native
-- modules, files) goes into the program with the project's own.
local fs = require("@std.fs")
local results = require("luna.cmd.build.results")
local fetch = require("luna.cmd.deps.fetch")
local lock = require("luna.cmd.deps.lock")
local modules = require("luna.cmd.deps.modules")
local names = require("luna.cmd.deps.names")
local scan = require("luna.cmd.deps.scan")
local config = require("luna.cmd.lib.config")
local t = require("luna.cmd.lib.i18n")
local ui = require("luna.cmd.lib.ui")

local scripts = {}

-- The locked packages in dependency order (what a package requires first).
local function ordered(value)
  local list, seen = {}, {}
  local function visit(name)
    if seen[name] or not value.packages[name] then return end
    seen[name] = true
    local requires = {}
    for _, dependency in ipairs(value.packages[name].requires) do requires[#requires + 1] = dependency.name end
    table.sort(requires)
    for _, dependency in ipairs(requires) do visit(dependency) end
    list[#list + 1] = value.packages[name]
  end
  local names = {}
  for name in pairs(value.packages) do names[#names + 1] = name end
  table.sort(names)
  for _, name in ipairs(names) do visit(name) end
  return list
end

---The locked packages that have a build script, as projects `script.run` takes.
---@param root string
---@return {name: string, project: table}[]
function scripts.list(root)
  if not fs.is_file(root .. "/" .. lock.FILE) then return {} end
  local value = lock.read(root)
  local found = {}
  for _, pkg in ipairs(ordered(value or { packages = {} })) do
    local dir = fetch.have(pkg.tree)
    if dir and (fs.is_file(dir .. "/build.lua") or fs.is_file(dir .. "/Luna.toml")) then
      local project = fs.is_file(dir .. "/Luna.toml") and config.load(dir)
      if not project and fs.is_file(dir .. "/build.lua") then
        project = {
          root = dir,
          package = { name = "dependency", version = "0.0.0", modules = "src" },
          build = { entry = false, output = "dist", optimize = "speed", targets = {}, allow = {} },
          dependencies = {},
          tasks = {},
        }
      end
      if project then
        -- (a dependency's [build] allow is its own author's word, not the user's)
        project.build = setmetatable({ allow = {} }, { __index = project.build })
        if require("luna.cmd.build.script").path(project) then
          found[#found + 1] = { name = ("%s %s"):format(pkg.name, pkg.version), project = project, package = pkg }
        end
      end
    end
  end
  return found
end

-- The roots of the names a package owns (D40): the first component of each module its lock
-- lists. Only a package that gives none (all it has is its script) owns its short name (`github.com/ana/gen` is
-- `gen`, written with `_` for what a name cannot hold): a package that
-- has modules of its own cannot claim another package's name by how its repository is called
-- (`evil/json` against `rxi/json`).
local function roots_of(pkg)
  local roots = {}
  local function add(name) roots[name:match("^[^.]+") or name] = true end
  for _, module in ipairs(pkg.modules) do add(module) end
  if next(roots) == nil then
    local short = pkg.name:match("([^/:]+)$") or pkg.name
    roots[(short:gsub("[^%w_]", "_"))] = true
    roots[short:match("^[^.]+") or short] = true
  end
  return roots
end

---The names that no dependency's build.lua may generate, with who has them: the project's files, what its own
---build.lua generated, and every module and native module that the locked packages give.
---@param project table
---@param own table? the project's own run
---@param list table[] from `scripts.list`
---@return table<string, string> claimed name -> who
function scripts.claims(project, own, list)
  local claimed = {}
  for module, who in pairs(modules.project_reserved(project)) do claimed[module] = who end
  for _, module in ipairs(own and own.modules or {}) do claimed[module.name] = t("the project's build.lua") end
  for _, native in ipairs(own and own.natives or {}) do claimed[native.name] = t("the project's build.lua") end
  local value = lock.read(project.root)
  for name, pkg in pairs(value and value.packages or {}) do
    for _, module in ipairs(pkg.modules) do claimed[module] = claimed[module] or name end
  end
  return claimed
end

---Checks what a dependency's build.lua generated: every module and native module must be below a name the
---package owns (D23), and must not be one that @std, luna, Lua, the project, another package or another
---script has. Ends the command with E1205 on the first that is not.
---@param item {name: string, package: table}
---@param run table the script's run
---@param claimed table<string, string> updated with what this script made
function scripts.check(item, run, claimed)
  local roots = roots_of(item.package)
  local list = {}
  for _, module in ipairs(run.modules or {}) do list[#list + 1] = module.name end
  for _, native in ipairs(run.natives or {}) do list[#list + 1] = native.name end
  local function refuse(module, why)
    ui.fail("build", t("{package}'s build.lua generates the module {module}, {why}",
      {
        package = require("luna.cmd.build.permissions").line(item.name),
        module = require("luna.cmd.build.permissions").line(module),
        why = why,
      }), "E1205")
  end
  for _, module in ipairs(list) do
    local root = module:match("^[^.]+") or module
    if module == "std" or module:find("^std%.") or module:find("^@std") or module == "luna" or module:find("^luna%.")
      or scan.STDLIB[root] then
      refuse(module, t("a name of @std, luna or Lua"))
    elseif claimed[module] then
      refuse(module, t("a name that {who} has", { who = claimed[module] }))
    elseif not roots[root] then
      local owned = {}
      for name in pairs(roots) do owned[#owned + 1] = name end
      table.sort(owned)
      refuse(module, t("which is not under a name the package owns ({names})", { names = table.concat(owned, ", ") }))
    end
    claimed[module] = item.name
  end
end

---The files the scripts generated share one directory: a path two of them made (a dependency's and another's,
---or the project's) is E1205 naming both (D33).
---@param directories {dir: string, who: string}[] in the order the scripts ran
function scripts.check_files(directories)
  local owner = {}
  for _, item in ipairs(directories) do
    for entry in fs.walk(item.dir) do
      if entry.type == "file" then
        local path = entry.path:sub(#item.dir + 2)
        if owner[path] then
          local permissions = require("luna.cmd.build.permissions")
          ui.fail("build", t("{first} and {second} both generate the file {path}", {
            first = permissions.line(owner[path]),
            second = permissions.line(item.who),
            path = permissions.line(path),
          }), "E1205")
        end
        owner[path] = item.who
      end
    end
  end
end

---Runs the scripts of the dependencies for a target and a mode and merges what they made with the
---project's own results (nil when neither made anything).
---@param project table the root project
---@param own table? the root project's own run
---@param options table `target`, `mode`, `flags`
---@param run_one fun(project: table, options: table): table?
---@return table? run `modules`, `natives`, `files`, `results`… as `script.run`'s
function scripts.merge(project, own, options, run_one)
  local list = scripts.list(project.root)
  if #list == 0 then return own end
  local generated, natives, directories = {}, {}, {}
  -- who has each module name: the project's files, its own build.lua, every package's modules (found by
  -- the lock) and, as each script is checked, what the scripts made
  local claimed = scripts.claims(project, own, list)
  for _, item in ipairs(list) do
    local dependency_options = {}
    for key, value in pairs(options) do dependency_options[key] = value end
    dependency_options.dependency = item.name
    local run = run_one(item.project, dependency_options)
    if run then
      scripts.check(item, run, claimed)
      for _, module in ipairs(run.modules or {}) do generated[#generated + 1] = module end
      for _, native in ipairs(run.natives or {}) do natives[#natives + 1] = native end
      if run.files and fs.is_dir(run.files) then
        directories[#directories + 1] = { dir = run.files, who = item.name }
      end
    end
  end
  local modules = generated
  if #modules == 0 and #natives == 0 and #directories == 0 then return own end
  if own then
    for _, module in ipairs(own.modules or {}) do modules[#modules + 1] = module end
    for _, native in ipairs(own.natives or {}) do natives[#natives + 1] = native end
    if own.files and fs.is_dir(own.files) then
      directories[#directories + 1] = { dir = own.files, who = t("the project's build.lua") }
    end
  end
  scripts.check_files(directories)
  local cache = require("luna.cmd.build.runtime").cache_dir()
  local base = ("%s/script/%s-deps-%s-%s"):format(cache, require("luna.internal").sha256(project.root):sub(1, 16),
    options.target.triple, options.mode)
  local files = base .. "/files"
  fs.remove(base, { recursive = true })
  assert(fs.mkdir(files, { parents = true }))
  for _, item in ipairs(directories) do
    local directory = item.dir
    for entry in fs.walk(directory) do
      if entry.type == "file" then
        assert(fs.write(files .. "/" .. entry.path:sub(#directory + 2), assert(fs.read(entry.path)), { parents = true }))
      end
    end
  end
  local merged = {}
  for key, value in pairs(own or {}) do merged[key] = value end
  merged.ok = true
  merged.modules, merged.natives, merged.files = modules, natives, files
  merged.out = merged.out or base
  merged.installs = merged.installs or {}
  merged.warnings = {}
  merged.results = nil
  assert(results.save(base .. "/results.lua", merged, "600"))
  merged.results = base .. "/results.lua"
  return merged
end

return scripts
