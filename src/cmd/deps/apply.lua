-- What `luna add` does (and `luna tidy` will): the project's direct
-- dependencies, changed as asked, resolved against the lock, fetched, written
-- to Luna.toml and Luna.lock, and mirrored into `.luna/deps/`. Nothing is
-- written unless everything resolved and fetched.
local lock = require("luna.cmd.deps.lock")
local manifest = require("luna.cmd.deps.manifest")
local modules = require("luna.cmd.deps.modules")
local project = require("luna.cmd.deps.project")
local req = require("luna.cmd.deps.req")
local resolve = require("luna.cmd.deps.resolve")
local sources = require("luna.cmd.deps.sources")

local apply = {}

-- The lock's packages as the resolver reads them.
local function lock_entries(value)
  local entries = {}
  for name, pkg in pairs(value.packages) do
    entries[name] = { version = pkg.version, commit = pkg.commit, requires = pkg.requires }
    -- (a package locked at a commit with no tag has the short commit as its version: that is not a tag)
    if pkg.version == pkg.commit:sub(1, 12) then entries[name].version = nil end
  end
  return entries
end

-- The modules of the project itself (a dependency may not give one of these names).
local project_modules = modules.project_reserved

---@class luna.deps.change
---@field kind "added"|"changed"|"removed"
---@field name string
---@field from? string the old version
---@field to? string the new version
---@field modules string[]

---Resolves and fetches into the cache (nothing of the project is written).
---@param config table the loaded Luna.toml (`config.load`)
---@param opts {set?: table<string, table>, remove?: string[], unlock?: table<string, boolean>, offline?: boolean, source?: luna.deps.sources}
---  `set`: name -> requirement (parsed) to put in `[dependencies]`
---@return {changes: luna.deps.change[], lock: table}? result
---@return string? message
---@return string? code
function apply.plan(config, opts)
  local root = config.root
  local current, lock_message, lock_code = lock.read(root)
  if not current then return nil, lock_message, lock_code end

  local roots = {}
  for name, dependency in pairs(config.dependencies) do roots[name] = dependency.requirement end
  for _, name in ipairs(opts.remove or {}) do roots[name] = nil end
  for name, requirement in pairs(opts.set or {}) do roots[name] = requirement end

  -- (one source per command: what it fetched, refs included, is not asked for again)
  local source = opts.source or sources.new({ offline = opts.offline })
  -- what is new or asked to move is fetched side by side (the resolver then finds it in the source)
  local warm = {}
  for name, requirement in pairs(opts.set or {}) do
    if not current.packages[name] or (opts.unlock and opts.unlock[name]) then
      warm[#warm + 1] = { name = name, requirement = requirement }
    end
  end
  table.sort(warm, function(a, b) return a.name < b.name end)
  source.warm(warm)
  local graph, message, code = resolve.run({
    roots = roots,
    lock = lock_entries(current),
    unlock = opts.unlock,
    source = source,
  })
  if not graph then return nil, message, code end

  -- What each package gives: from the lock when it was kept, else from what the source fetched.
  local fetched = {}
  local given = {}
  for name, pick in pairs(graph.packages) do
    local kept = current.packages[name]
    if pick.locked and kept then
      fetched[name] = { tree = kept.tree, modules = kept.modules }
      given[name] = kept.modules
    else
      local found = source.fetched[name]
      fetched[name] = { tree = found.tree, modules = found.modules }
      given[name] = found.modules
    end
  end
  local clash_ok, clash_message, clash_code = resolve.clashes(graph, given, project_modules(config))
  if not clash_ok then return nil, clash_message, clash_code end

  local updated = lock.from_graph(graph, fetched)
  -- (a kept package keeps its lock entry exactly)
  for name, pick in pairs(graph.packages) do
    if pick.locked and current.packages[name] then updated.packages[name] = current.packages[name] end
  end
  -- what is about to be written must be a lock luna reads back (a package may give names it does not accept)
  local readable, read_message, read_code = lock.decode(lock.encode(updated))
  if not readable then return nil, read_message, read_code end

  local set, remove = {}, {}
  for name, requirement in pairs(opts.set or {}) do set[name] = req.to_toml(requirement) end
  for _, name in ipairs(opts.remove or {}) do remove[#remove + 1] = name end
  local changes = {}
  local function version_of(pkg) return pkg.version end
  local list = {}
  for name in pairs(updated.packages) do list[#list + 1] = name end
  for name in pairs(current.packages) do
    if not updated.packages[name] then list[#list + 1] = name end
  end
  table.sort(list)
  for _, name in ipairs(list) do
    local old, new = current.packages[name], updated.packages[name]
    if new and not old then
      changes[#changes + 1] = { kind = "added", name = name, to = version_of(new), modules = new.modules }
    elseif old and not new then
      changes[#changes + 1] = { kind = "removed", name = name, from = version_of(old), modules = old.modules }
    elseif old.tree ~= new.tree or old.version ~= new.version then
      changes[#changes + 1] = {
        kind = "changed",
        name = name,
        from = version_of(old),
        to = version_of(new),
        modules = new.modules,
      }
    end
  end
  return {
    config = config,
    changes = changes,
    lock = updated,
    current = current,
    set = set,
    remove = remove,
    source = source,
    graph = graph,
  }
end

---Writes what a plan decided: Luna.toml's table, Luna.lock, then `.luna/deps/`.
---@param plan table from `plan`
---@return table? plan
---@return string? message
---@return string? code
function apply.commit(plan)
  local root = plan.config.root
  -- (before anything is written: the mirror is not made through a link)
  local paths = require("luna.cmd.lib.paths")
  local link = paths.link_in(root, project.DIR)
  if link then
    return nil,
      require("luna.cmd.lib.i18n")(
        "the mirror of the dependencies is not written through a link: {path} is one (or not a directory)",
        { path = paths.from_cwd(link) }), "E1211"
  end
  local ok, message, code = manifest.write(root, { set = plan.set, remove = plan.remove })
  if ok == nil then return nil, message, code end
  ok, message, code = lock.write(root, plan.lock)
  if ok == nil then return nil, message, code end
  ok, message, code = project.sync(root, plan.lock, plan.source)
  if not ok then return nil, message, code end
  return plan
end

---`plan` and `commit`: what `luna add` does.
---@param config table
---@param opts table as `plan`
---@return table? plan
---@return string? message
---@return string? code
function apply.run(config, opts)
  local plan, message, code = apply.plan(config, opts)
  if not plan then return nil, message, code end
  return apply.commit(plan)
end

---One line of the change list.
---@param change luna.deps.change
---@return string
function apply.describe(change)
  local shown = { unpack(change.modules, 1, 6) }
  if #change.modules > 6 then shown[#shown + 1] = ("… +%d"):format(#change.modules - 6) end
  local modules = #shown > 0 and (" (" .. table.concat(shown, ", ") .. ")") or ""
  if change.kind == "added" then return ("+ %s %s%s"):format(change.name, change.to, modules) end
  if change.kind == "removed" then return ("- %s %s"):format(change.name, change.from) end
  return ("~ %s %s → %s"):format(change.name, change.from, change.to)
end

return apply
