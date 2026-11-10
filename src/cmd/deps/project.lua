-- The project's `.luna/deps/` (internals/specs/dependencies.md, decision 9): what the editor
-- and luna's fast path read. One directory per locked package with its modules
-- laid out by their `require` names (a module `x.y` is `x/y.lua`, one that
-- came from an `init.lua` is `x/y/init.lua`), `path`, the search templates
-- of `luna run`, and `stamp`, what vouches that luna wrote it for this Luna.lock (D34). It is
-- rewritten to match the lock (only what differs, removing what the lock no
-- longer has) and never trusted over it.
local fs = require("@std.fs")
local lock = require("luna.cmd.deps.lock")
local modules = require("luna.cmd.deps.modules")
local names = require("luna.cmd.deps.names")
local sources = require("luna.cmd.deps.sources")
local t = require("luna.cmd.lib.i18n")

local project = {}

project.DIR = ".luna/deps"

---@param root string
---@return string
function project.deps_dir(root)
  return root .. "/" .. project.DIR
end

-- The file a module is laid out in, relative to its package's directory.
local function layout(module, source_file)
  local path = module:gsub("%.", "/")
  -- a file called init.lua is `<name>/init.lua`, unless the name already ends in .init
  if source_file:match("([^/]+)$") == "init.lua" and not module:match("%.init$") then return path .. "/init.lua" end
  return path .. ".lua"
end

---The search templates for a project's dependencies, root-relative (as in `path`).
---@param value {packages: table<string, table>}
---@return string[]
function project.search_path(value)
  local list = {}
  for name in pairs(value.packages) do list[#list + 1] = name end
  table.sort(list)
  local out = {}
  for _, name in ipairs(list) do
    local dir = project.DIR .. "/" .. names.dir(name)
    out[#out + 1] = dir .. "/?.lua"
    out[#out + 1] = dir .. "/?/init.lua"
  end
  return out
end

-- Writes `data` at `path` unless it already holds it.
local function put(path, data)
  if fs.read(path) == data then return true end
  local ok, err = fs.write(path, data, { parents = true, atomic = true })
  if not ok then return nil, err, "E0002" end
  return true
end

---Makes `.luna/deps/` match a lock: fetches the trees that are missing (hash
---checked), lays out the modules and removes what the lock does not have. Each
---package's directory is made whole in a fresh directory of its own and renamed
---into place, so nothing is ever written through what a project (or a program)
---left in the old one: a link inside it is removed, never followed.
---@param root string
---@param value table a lock (`lock.read`, `lock.from_graph`)
---@param source luna.deps.sources
---@return boolean? ok
---@return string? message
---@return string? code
function project.sync(root, value, source)
  local base = project.deps_dir(root)
  -- Never through a link: a `.luna` or `.luna/deps` that leads elsewhere is not written or emptied.
  local paths = require("luna.cmd.lib.paths")
  local link = paths.link_in(root, project.DIR)
  if link then
    return nil, t("the mirror of the dependencies is not written through a link: {path} is one (or not a directory)",
      { path = paths.from_cwd(link) }), "E1211"
  end
  local pid = require("luna.internal").pid()
  local built = {}
  local function abort(...)
    for _, temporary in pairs(built) do fs.remove(temporary, { recursive = true }) end
    return nil, ...
  end
  local list = {}
  for name in pairs(value.packages) do list[#list + 1] = name end
  table.sort(list)
  local ok, mkdir_err = fs.mkdir(base, { parents = true })
  if not ok and not fs.is_dir(base) then return nil, mkdir_err, "E0002" end
  for _, name in ipairs(list) do
    local pkg = value.packages[name]
    local dir, message, code = source.ensure(pkg)
    if not dir then return abort(message, code) end
    local info, info_message, info_code = source.of_tree(dir, pkg)
    if not info then return abort(("%s: %s"):format(name, info_message), info_code) end
    if table.concat(info.names, "\0") ~= table.concat(pkg.modules, "\0") then
      return abort(t("{name}: the tree gives other modules than Luna.lock lists ({actual} instead of {expected})", {
        name = name, actual = table.concat(info.names, ", "), expected = table.concat(pkg.modules, ", ") }), "E1203")
    end
    local directory = names.dir(name)
    local package_link = paths.link_in(root, project.DIR .. "/" .. directory)
    if package_link then
      return abort(t("the mirror of the dependencies is not written through a link: {path} is one (or not a directory)",
        { path = paths.from_cwd(package_link) }), "E1211")
    end
    local temporary = ("%s/.new%d-%s"):format(base, pid, directory)
    fs.remove(temporary, { recursive = true })
    local made, make_err = fs.mkdir(temporary, { parents = true })
    if not made then return abort(make_err, "E0002") end
    built[directory] = temporary
    for _, module in ipairs(info.names) do
      local from = info.modules[module]
      local relative = layout(module, from)
      local data, read_err = fs.read(dir .. "/" .. from)
      if not data then return abort(read_err, "E0001") end
      local written, write_err = fs.write(temporary .. "/" .. relative, data, { parents = true })
      if not written then return abort(write_err, "E0002") end
    end
  end
  -- every package is made: swap each into place, then drop what the lock does not have
  local wanted = { path = true, stamp = true }
  for _, name in ipairs(list) do wanted[names.dir(name)] = true end
  fs.remove(base .. "/stamp")
  for directory, temporary in pairs(built) do
    fs.remove(base .. "/" .. directory, { recursive = true })
    local moved, move_err = fs.rename(temporary, base .. "/" .. directory)
    if not moved then return abort(move_err, "E0002") end
    built[directory] = nil
  end
  for _, entry in ipairs(fs.list(base) or {}) do
    if not wanted[entry] then fs.remove(base .. "/" .. entry, { recursive = true }) end
  end
  local err, code
  ok, err, code = put(base .. "/path",
    table.concat(project.search_path(value), "\n") .. (next(value.packages) and "\n" or ""))
  if not ok then return nil, err, code end
  -- the stamp last, written by luna alone: keyed with the machine's key over the lock's hash and what is on
  -- disk (D34), so a mirror that arrived with a repository is never taken for this one
  local sealed, seal_err, seal_kind = require("luna.internal").mirror_seal(root)
  if not sealed and seal_kind == "key" then
    return nil, require("luna.cmd.deps.fetch").untrusted(require("luna.cmd.build.runtime").cache_dir() or "?"),
      "E1215"
  end
  if not sealed then
    return nil, t("cannot vouch for the mirror of the dependencies: {error}", { error = seal_err }),
      "E0002"
  end
  return true
end

---What `luna run`, `test` and `build` call first: when the project has a
---Luna.lock, `.luna/deps/` is made to match it (fetching a missing tree, the
---lock unchanged); a mirror that already matches costs a hash of the lock and an lstat per entry. One
---luna at a time makes it (luna.cmd.deps.guard).
---@param root string
---@param opts? {offline?: boolean}
---@return boolean? ok
---@return string? message
---@return string? code
function project.ensure(root, opts)
  if not fs.is_file(root .. "/" .. lock.FILE) then return true end
  local internal = require("luna.internal")
  if internal.mirror_valid(root) then return true end
  return require("luna.cmd.deps.guard").run(root, function()
    -- (another luna may have made it while this one waited)
    if internal.mirror_valid(root) then return true end
    local value, message, code = lock.read(root)
    if not value then return nil, message, code end
    return project.sync(root, value, sources.new(opts))
  end)
end

---Does a relative path hold a whole `..` component (`a..b` is an ordinary name)?
---@param path string
---@return boolean
local function has_parent(path)
  for component in (path .. "/"):gmatch("([^/]*)/") do
    if component == ".." then return true end
  end
  return false
end

---Is `<root>/.luna/deps/<directory>` a package directory that holds nothing but real files and
---directories? A link anywhere in it would make an editor read what it points at.
---@param root string
---@param directory string
---@return boolean
local function plain_package(root, directory)
  local base = project.deps_dir(root) .. "/" .. directory
  local info = fs.lstat(base)
  if not info or info.type ~= "dir" then return false end
  for entry in fs.walk(base, { hidden = true }) do
    if type(entry) ~= "table" or entry.err or (entry.type ~= "file" and entry.type ~= "dir") then return false end
  end
  return true
end

---The modules of the locked packages as search templates, absolute: only for a project that has a
---Luna.lock, and only while the mirror is the one luna wrote for it (`internal.mirror_valid`: a `.luna/deps/`
---that came from somewhere else is not a source of modules). With `loose`, for a reader that runs none of
---it (the editor's library, D34), a mirror luna did not seal still counts, but only the templates that name
---a package directory of `.luna/deps` itself, and only when every component on the way (`.luna`,
---`.luna/deps`, `path`, the package's directory and what is in it) is a real directory or file, never a
---link (D38): a project must not make an editor index what a link points at.
---@param root string
---@param loose? boolean
---@return string[]
function project.templates(root, loose)
  if not fs.is_file(root .. "/" .. lock.FILE) then return {} end
  if not require("luna.internal").mirror_valid(root) and not loose then return {} end
  if loose then
    for _, component in ipairs({ ".luna", ".luna/deps", ".luna/deps/path" }) do
      local info = fs.lstat(root .. "/" .. component)
      local want = component == ".luna/deps/path" and "file" or "dir"
      if not info or info.type ~= want or info.size > 1048576 and want == "file" then return {} end
    end
  end
  local path = fs.read(project.deps_dir(root) .. "/path")
  local list = {}
  local plain = {}
  for line in (path or ""):gmatch("[^\n]+") do
    if not loose then
      list[#list + 1] = root .. "/" .. line
    else
      local directory = line:match("^%.luna/deps/([^/]+)/%?[%w/%.]*%.lua$")
      if directory and not has_parent(line) and directory ~= "." and directory ~= ".." then
        if plain[directory] == nil then plain[directory] = plain_package(root, directory) end
        if plain[directory] then list[#list + 1] = root .. "/" .. line end
      end
    end
  end
  return list
end

return project
