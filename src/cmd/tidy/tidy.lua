-- `luna tidy [--check]` (internals/specs/dependencies.md): Luna.toml's [dependencies] and
-- Luna.lock true to the code. Reads what the project requires, resolves what
-- the lock lacks, removes the direct dependencies nothing requires (and the
-- packages nothing reaches), fetches the missing trees and checks every pinned
-- tree against its hash. `--check` does the same without writing or fetching
-- anything new, and exits 1 with what would change.
local cli = require("@std.cli")
local apply = require("luna.cmd.deps.apply")
local fetch = require("luna.cmd.deps.fetch")
local lock = require("luna.cmd.deps.lock")
local scan = require("luna.cmd.deps.scan")
local config = require("luna.cmd.lib.config")
local t = require("luna.cmd.lib.i18n")
local ui = require("luna.cmd.lib.ui")

local function load_project()
  local root = config.find(".")
  if not root then
    ui.fail("tidy",
      t("no Luna.toml in this directory or above: run `luna tidy` inside a project (luna init creates one)"),
      "E0607")
  end
  local project, err, code = config.load(root)
  if not project then ui.fail("tidy", err, code) end
  return project
end

-- The modules every locked package gives.
local function provided(value)
  local out = {}
  for name, pkg in pairs(value.packages) do
    for _, module in ipairs(pkg.modules) do out[module] = out[module] or name end
  end
  return out
end

-- E1202 text: the module, who requires it, what to try.
local function missing_message(module, places)
  local lines = { t("the module {module} is required but no dependency gives it", { module = module }) }
  for i, place in ipairs(places) do
    if i > 5 then
      lines[#lines + 1] = "  " .. t("and {n} more", { n = #places - 5 })
      break
    end
    lines[#lines + 1] = "  " .. t("required at {place}", { place = place })
  end
  lines[#lines + 1] = "  " .. t("name its source: luna add <host>/<path>")
  return table.concat(lines, "\n")
end

local flags = {
  check = cli.flag("--check", t("change nothing: list what would change, and exit 1 if anything would")),
  offline = cli.flag("--offline", t("never use the network (an error for what must be fetched)")),
}

-- The work of `luna tidy`: 0 or 1, or nil, message, code (the command prints and exits).
local function tidy(ctx, project)
  local fs = require("@std.fs")
  local check = ctx.flags.check
  local offline = ctx.flags.offline or check
  local required, optional, dynamic = scan.requires(project)
  local source = require("luna.cmd.deps.sources").new({ offline = offline })

  -- 1. resolve what Luna.toml names (the lock keeps what it has)
  local plan, message, code = apply.plan(project, { offline = offline, source = source })
  if not plan then
    if check and code == "E1207" then
      io.stdout:write(t("Luna.lock lacks a dependency of Luna.toml: run luna tidy"), "\n")
      return 1
    end
    return nil, message, code
  end
  -- 3. a direct dependency none of whose modules is required is removed (an optional use, pcall(require, "x"),
  -- counts as a use; and while the code has a use luna cannot read, nothing is removed: it may need any of them)
  local unused = {}
  for name in pairs(project.dependencies) do
    local pkg = plan.lock.packages[name]
    local used = false
    for _, module in ipairs(pkg and pkg.modules or {}) do
      if required[module] or optional[module] then used = true end
    end
    if not used then unused[#unused + 1] = name end
  end
  table.sort(unused)
  if #unused > 0 and #dynamic > 0 then
    local lines = { t(
      "{n} dependencies look unused, and none is removed: the code requires modules by a name luna cannot read:",
      { n = #unused }) }
    for i, place in ipairs(dynamic) do
      if i > 5 then
        lines[#lines + 1] = "  " .. t("and {n} more", { n = #dynamic - 5 })
        break
      end
      lines[#lines + 1] = "  " .. t("required at {place}", { place = place })
    end
    lines[#lines + 1] = "  " .. t("kept: {names}", { names = table.concat(unused, ", ") })
    ui.warn(table.concat(lines, "\n"), "W1201")
    unused = {}
  end
  if #unused > 0 then
    plan, message, code = apply.plan(project,
      { remove = unused, offline = offline, source = source })
    if not plan then return nil, message, code end
  end
  -- 2. a required module that nothing gives
  local given = provided(plan.lock)
  local gone = {}
  for module in pairs(required) do
    if not given[module] then gone[#gone + 1] = module end
  end
  table.sort(gone)
  if #gone > 0 then return nil, missing_message(gone[1], required[gone[1]]), "E1202" end

  local differences = {}
  for _, name in ipairs(unused) do
    differences[#differences + 1] = ("- %s (%s)"):format(name, t("nothing requires it"))
  end
  local dropped = {}
  for _, name in ipairs(unused) do dropped[name] = true end
  for _, change in ipairs(plan.changes) do
    if not (change.kind == "removed" and dropped[change.name]) then
      differences[#differences + 1] = apply.describe(change)
    end
  end
  local lock_text = fs.read(project.root .. "/" .. lock.FILE)
  if #differences == 0 and lock_text ~= lock.encode(plan.lock) and (lock_text or next(plan.lock.packages)) then
    differences[#differences + 1] = t("Luna.lock is not in luna's form")
  end

  -- 4. every pinned tree in the cache matches its hash (one hash of each per run: D35)
  local checked = {}
  for _, name in ipairs(plan.graph.order) do
    local pkg = plan.lock.packages[name]
    if fetch.have(pkg.tree) then
      local ok, verify_message, verify_code = fetch.verify(pkg.tree, checked)
      if not ok then return nil, ("%s: %s"):format(name, verify_message), verify_code or "E1203" end
    end
  end

  if check then
    for _, line in ipairs(differences) do io.stdout:write(line, "\n") end
    if #differences > 0 then
      io.stdout:write(t("luna tidy would change {n} thing(s)", { n = #differences }), "\n")
      return 1
    end
    return 0
  end
  local done, commit_message, commit_code = apply.commit(plan)
  if not done then return nil, commit_message, commit_code end
  -- the trees just fetched are checked too
  for _, name in ipairs(plan.graph.order) do
    local ok, verify_message, verify_code = fetch.verify(plan.lock.packages[name].tree, checked)
    if not ok then return nil, ("%s: %s"):format(name, verify_message), verify_code or "E1203" end
  end
  for _, line in ipairs(differences) do io.stdout:write(line, "\n") end
  if #differences == 0 then io.stdout:write(t("nothing to change"), "\n") end
  return 0
end

return cli.command("tidy", t("Make Luna.toml and Luna.lock true to the code"), flags, function(ctx)
    local project = load_project()
    local result, message, code
    if ctx.flags.check then
      result, message, code = tidy(ctx, project)
    else
      -- (one luna at a time changes a project's dependencies; Luna.toml is read again once it is held)
      result, message, code = require("luna.cmd.deps.guard").run(project.root, function()
        local fresh, err, err_code = config.load(project.root)
        if not fresh then return nil, err, err_code end
        return tidy(ctx, fresh)
      end)
    end
    if result == nil then ui.fail("tidy", message, code) end
    return result
  end)
  :example("luna tidy", t("add, remove and check what the code needs"))
  :example("luna tidy --check", t("for CI: change nothing, fail if anything would change"))
