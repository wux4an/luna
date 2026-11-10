-- `luna add <name>[@<version>|@<commit>|@latest]…` (internals/specs/dependencies.md): names
-- dependencies in Luna.toml, resolves them with what Luna.lock pins, fetches
-- their trees, writes the lock and mirrors them into .luna/deps/.
local cli = require("@std.cli")
local semver = require("@std.semver")
local lock = require("luna.cmd.deps.lock")
local names = require("luna.cmd.deps.names")
local req = require("luna.cmd.deps.req")
local gitver = require("luna.cmd.deps.semver")
local sources = require("luna.cmd.deps.sources")
local config = require("luna.cmd.lib.config")
local t = require("luna.cmd.lib.i18n")
local ui = require("luna.cmd.lib.ui")

local function load_project()
  local root = config.find(".")
  if not root then
    ui.fail("add", t("no Luna.toml in this directory or above: run `luna add` inside a project (luna init creates one)"),
      "E0607")
  end
  local project, err, code = config.load(root)
  if not project then ui.fail("add", err, code) end
  return project
end

-- A bare name (`inspect`) names no source: what could be meant, as notes.
local function suggestions(name, project)
  local lines = {}
  local value = lock.read(project.root)
  for _, pkg in pairs(value and value.packages or {}) do
    for _, module in ipairs(pkg.modules) do
      if module == name then
        lines[#lines + 1] = t("{package} already gives the module {module}", { package = pkg.name, module = module })
      end
    end
  end
  table.sort(lines)
  return lines
end

-- The requirement to write for an argument, or nil, message, code.
local function requirement_for(parsed, spec, source)
  if spec and spec ~= "latest" then
    if gitver.version(spec) then return req.parse(spec) end
    if names.is_commit(spec) then return req.parse({ commit = spec }) end
    return nil, t("{spec} is neither a version tag nor a commit", { spec = spec }), "E1210"
  end
  local candidates, message, code = source.versions(parsed.name)
  if not candidates then return nil, message, code end
  local best
  for _, candidate in ipairs(candidates) do
    local version = gitver.version(candidate.version)
    local stable = version and #semver.parse(version).prerelease == 0
    if stable and (not best or gitver.compare(candidate.version, best.version) > 0) then best = candidate end
  end
  if not best then
    for _, candidate in ipairs(candidates) do
      if not best or gitver.compare(candidate.version, best.version) > 0 then best = candidate end
    end
  end
  if best then return req.parse(best.version) end
  local head, head_message, head_code = source.default(parsed.name)
  if not head then return nil, head_message, head_code end
  return req.parse({ commit = head.commit }),
    t("{name} has no semver tags: pinned to the default branch at {commit}",
      { name = parsed.name, commit = head.commit:sub(1, 12) })
end

local flags = {
  offline = cli.flag("--offline", t("never use the network (an error for what must be fetched)")),
}

-- What `luna add` does for the arguments: {notes, result}, or nil, message, code (the command prints and exits).
local function add(ctx, project)
  local offline = ctx.flags.offline
  local source = sources.new({ offline = offline })
  local set, unlock, notes, seen = {}, {}, {}, {}
  -- the refs of every name, side by side: the loop below then finds them in the source
  local asked = {}
  for _, argument in ipairs(ctx.args.names) do
    local name = names.split(argument)
    local parsed = names.parse(name)
    if parsed and not project.dependencies[parsed.name] then asked[#asked + 1] = { name = parsed.name } end
  end
  source.warm(asked)
  for _, argument in ipairs(ctx.args.names) do
    local name, spec = names.split(argument)
    local parsed, message, code = names.parse(name)
    if not parsed then
      if code == "E1201" and not name:find("/", 1, true) and not name:find(":", 1, true) then
        local extra = suggestions(name, project)
        if #extra > 0 then message = message .. "\n  " .. table.concat(extra, "\n  ") end
      end
      return nil, message, code
    end
    if seen[parsed.name] then return nil, t("{name} is named twice", { name = parsed.name }), "E1201" end
    seen[parsed.name] = true
    if spec == "" then return nil, t("{name}@ needs a version, a commit or latest", { name = name }), "E1201" end
    -- (a version is written into Luna.toml: no control character, quote or backslash)
    if spec and spec:find('[%c"\\\127]') then
      return nil, t("{name}: the version, commit or requirement has a character that cannot be written to Luna.toml",
        { name = parsed.name }), "E1201"
    end
    if project.dependencies[parsed.name] and not spec then
      notes[#notes + 1] = t("{name} is already a dependency (luna add {name}@latest upgrades it)", { name = parsed.name })
    else
      local requirement, problem, problem_code = requirement_for(parsed, spec, source)
      if not requirement then return nil, problem, problem_code or "E1201" end
      if problem then notes[#notes + 1] = problem end
      set[parsed.name] = requirement
      unlock[parsed.name] = true
    end
  end
  local result, message, code = require("luna.cmd.deps.apply").run(project,
    { set = set, unlock = unlock, offline = offline, source = source })
  if not result then return nil, message, code end
  return { notes = notes, result = result }
end

return cli.command("add <names>...", t("Add dependencies: git repositories"), flags, function(ctx)
    local project = load_project()
    -- (one luna at a time changes a project's dependencies; Luna.toml is read again once it is held)
    local done, message, code = require("luna.cmd.deps.guard").run(project.root, function()
      local fresh, err, err_code = config.load(project.root)
      if not fresh then return nil, err, err_code end
      return add(ctx, fresh)
    end)
    if not done then ui.fail("add", message, code) end
    local apply = require("luna.cmd.deps.apply")
    local show = require("luna.cmd.build.permissions").line
    for _, note in ipairs(done.notes) do io.stdout:write(t("note:"), " ", show(note), "\n") end
    for _, change in ipairs(done.result.changes) do
      io.stdout:write(show(apply.describe(change)), "\n")
    end
    if #done.result.changes == 0 and #done.notes == 0 then io.stdout:write(t("nothing to change"), "\n") end
    return 0
  end):arg("names", t("the dependencies: <host>/<path>, with @version, @commit or @latest"))
  :example("luna add github.com/rxi/json.lua", t("the latest tag of a git repository"))
  :example("luna add github.com/ana/strings@v1.2", t("a git repository, in the 1.x series"))
  :example("luna add github.com/ana/strings@4f1c0de", t("a git repository at a commit"))
