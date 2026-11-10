-- Which version of each package a program gets (internals/specs/dependencies.md):
-- one for the whole graph. Pure: the sources are given as functions, so
-- nothing here touches the network or the disk.
--
-- A version already in the lock that satisfies every requirement on it is
-- kept; else the highest that does; none is E1204 (E1210 when only one
-- requirement asked and the source has no such version).
local req = require("luna.cmd.deps.req")
local t = require("luna.cmd.lib.i18n")

local resolve = {}

---The most packages one resolution takes (a graph made to exhaust luna would never end).
resolve.MAX_PACKAGES = 1000

local function sorted_keys(map)
  local list = {}
  for key in pairs(map) do list[#list + 1] = key end
  table.sort(list)
  return list
end

-- The requirements on each package that the roots and the picks make,
-- following only the packages that are picked: {[name] = {{from, requirement}}}, names in discovery order.
local function collect(roots, picks)
  local cons, order, seen = {}, {}, {}
  local function add(name, requirement, from)
    cons[name] = cons[name] or {}
    table.insert(cons[name], { from = from, requirement = requirement })
    if not seen[name] then
      seen[name] = true
      order[#order + 1] = name
    end
  end
  for _, name in ipairs(sorted_keys(roots)) do add(name, roots[name], "Luna.toml") end
  local i = 1
  while order[i] do
    local pick = picks[order[i]]
    if pick then
      for _, dependency in ipairs(pick.requires) do add(dependency.name, dependency.requirement, order[i]) end
    end
    i = i + 1
  end
  return cons, order
end

local function satisfies_all(list, candidate)
  for _, entry in ipairs(list) do
    if not req.satisfied(entry.requirement, candidate) then return false end
  end
  return true
end

local function wants(name, list)
  local lines = { t("no version of {name} satisfies every requirement:", { name = name }) }
  for _, entry in ipairs(list) do
    lines[#lines + 1] = "  " ..
      t("{from} wants {requirement}", { from = entry.from, requirement = req.describe(entry.requirement) })
  end
  return table.concat(lines, "\n")
end

local function available(list)
  local texts = {}
  for i = math.max(1, #list - 7), #list do
    if list[i].version then texts[#texts + 1] = list[i].version end
  end
  return #texts > 0 and table.concat(texts, ", ") or t("none")
end

---The highest of `versions` that satisfies every requirement of `list` (`{{requirement}}`).
---@param versions table[]
---@param list {requirement: table}[]
---@return table? candidate
function resolve.best(versions, list)
  local candidate
  for _, entry in ipairs(versions) do
    if satisfies_all(list, entry) and (not candidate or req.compare(entry, candidate) > 0) then candidate = entry end
  end
  return candidate
end

---Chooses a version of `name` for the requirements `list`.
local function choose(name, list, opts)
  local locked = opts.lock and opts.lock[name]
  if locked and not (opts.unlock and opts.unlock[name]) and satisfies_all(list, locked) then
    return {
      name = name,
      version = locked.version,
      commit = locked.commit,
      requires = locked.requires or {},
      locked = true,
    }
  end
  local candidate
  local commit_wanted
  for _, entry in ipairs(list) do commit_wanted = commit_wanted or entry.requirement.commit end
  if commit_wanted then
    local found, message, code = opts.source.commit(name, commit_wanted)
    if not found then return nil, message, code end
    if not satisfies_all(list, found) then return nil, wants(name, list), "E1204" end
    candidate = found
  else
    local versions, message, code = opts.source.versions(name)
    if not versions then return nil, message, code end
    candidate = resolve.best(versions, list)
    if not candidate then
      if #list == 1 then
        table.sort(versions, function(a, b) return req.compare(a, b) < 0 end)
        return nil, t("{name} has no version for {requirement} (available: {versions})",
          { name = name, requirement = req.describe(list[1].requirement), versions = available(versions) }), "E1210"
      end
      return nil, wants(name, list), "E1204"
    end
  end
  local requires, message, code = opts.source.requires(name, candidate)
  if not requires then return nil, message, code end
  return { name = name, version = candidate.version, commit = candidate.commit, requires = requires }
end

---Resolves the graph.
---@param opts table
---  roots: {[name] = requirement} the project's direct dependencies;
---  lock: {[name] = {version, commit, requires = {{name, requirement}}}} what Luna.lock pins;
---  unlock: {[name] = true} names whose locked version is not kept (luna add name@latest);
---  source: {versions = fun(name) -> {{version, commit}}, requires = fun(name, candidate) -> {{name, requirement}},
---  commit = fun(name, prefix) -> candidate}, each returning `nil, message, code` on failure
---@return {packages: table<string, table>, order: string[]}? graph packages by name, `order` sorted
---@return string? message
---@return string? code E1204, E1210, or the source's
function resolve.run(opts)
  local picks = {}
  for _ = 1, 10000 do
    local cons, order = collect(opts.roots, picks)
    if #order > resolve.MAX_PACKAGES then
      return nil, t("the dependencies need more than {max} packages: luna stops resolving them",
        { max = resolve.MAX_PACKAGES }), "E1213"
    end
    local changed = false
    for _, name in ipairs(order) do
      local pick = picks[name]
      if not (pick and satisfies_all(cons[name], pick)) then
        local chosen, message, code = choose(name, cons[name], opts)
        if not chosen then return nil, message, code end
        picks[name] = chosen
        changed = true
        break
      end
    end
    if not changed then
      local packages = {}
      for _, name in ipairs(order) do
        packages[name] = picks[name]
        packages[name].wanted_by = {}
        for _, entry in ipairs(cons[name]) do table.insert(packages[name].wanted_by, entry.from) end
      end
      return { packages = packages, order = sorted_keys(packages) }
    end
  end
  return nil, t("the requirements of the dependencies keep changing each other's choice"), "E1204"
end

---A module name given twice, or one that the project or @std already has.
---@param graph table from `run`
---@param modules table<string, string[]> the modules each package gives
---@param reserved? table<string, string> modules that are taken: name -> who (the project's)
---@return true|nil ok
---@return string? message
---@return string? code E1205
function resolve.clashes(graph, modules, reserved)
  local owner = {}
  for module, who in pairs(reserved or {}) do owner[module] = who end
  for _, name in ipairs(graph.order) do
    for _, module in ipairs(modules[name] or {}) do
      if module == "std" or module:find("^std%.") or module:find("^@std") or module == "luna" or module:find("^luna%.") then
        return nil, t("{package} gives the module {module}, a name of @std", { package = name, module = module }),
          "E1205"
      end
      local first = owner[module]
      if first then
        return nil, t("the module {module} is given by {first} and by {second}",
          { module = module, first = first, second = name }), "E1205"
      end
      owner[module] = name
    end
  end
  return true
end

return resolve
