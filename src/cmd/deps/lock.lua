-- Luna.lock (internals/specs/dependencies.md): TOML, written only by luna, sorted, one
-- table per package of the whole graph, the same bytes for the same graph.
-- A lock that does not parse, has a version luna does not know or a table it
-- does not understand is E1203; it is never rewritten silently.
local fs = require("@std.fs")
local toml = require("@std.toml")
local names = require("luna.cmd.deps.names")
local req = require("luna.cmd.deps.req")
local t = require("luna.cmd.lib.i18n")

local lock = {}

lock.FILE = "Luna.lock"
lock.VERSION = 1

local HEADER = "# Written by luna (luna add, luna tidy). Do not edit.\n"

local KEYS = { name = true, version = true, commit = true, tree = true, modules = true, requires = true }

local function bad(message)
  return nil, t("{file}: {problem}", { file = lock.FILE, problem = message }), "E1203"
end

-- A requirement as the lock writes it: `v1.2.0`, `commit 4f1c0de2`, `~> 1.1`.
local function requirement_text(r)
  if r.commit then return "commit " .. r.commit end
  return r.text
end

---One entry of `requires`: `<name> <requirement>`.
---@param dependency {name: string, requirement: table}
---@return string
function lock.dependency_text(dependency)
  return dependency.name .. " " .. requirement_text(dependency.requirement)
end

-- The reverse: {name, requirement} | nil, message.
local function parse_dependency(text)
  local name, rest = text:match("^(%S+) (.+)$")
  if not name then return nil, t("{text}: expected <name> <requirement>", { text = text }) end
  local parsed, message = names.parse(name)
  if not parsed or parsed.name ~= name then return nil, message or name end
  local value = rest
  local commit = rest:match("^commit (%x+)$")
  if commit then value = { commit = commit } end
  local requirement, problem = req.parse(value)
  if not requirement then return nil, name .. ": " .. problem end
  return { name = name, requirement = requirement }
end

local function string_list(value)
  if type(value) ~= "table" or getmetatable(value) ~= toml.array then return nil end
  local out = {}
  for i, item in ipairs(value) do
    if type(item) ~= "string" then return nil end
    out[i] = item
  end
  return out
end

---Reads `Luna.lock` in a project's root.
---@param root string
---@return {version: integer, packages: table<string, table>, exists: boolean}? lock empty when the file is absent
---@return string? message
---@return string? code E1203
function lock.read(root)
  local text = fs.read(root .. "/" .. lock.FILE)
  if not text then return { version = lock.VERSION, packages = {}, exists = false } end
  return lock.decode(text)
end

---Parses the text of a lock.
---@param text string
---@return table? lock
---@return string? message
---@return string? code
function lock.decode(text)
  local decoded, err = toml.decode(text)
  if not decoded then return bad((err:gsub("^toml%.decode: ", ""))) end
  if decoded.version ~= lock.VERSION then
    return bad(t("version {version} is not one luna knows (it knows {known})",
      { version = tostring(decoded.version), known = lock.VERSION }))
  end
  for key in pairs(decoded) do
    if key ~= "version" and key ~= "package" then return bad(t("unknown key") .. ": " .. tostring(key)) end
  end
  local result = { version = lock.VERSION, packages = {}, exists = true }
  local list = decoded.package or {}
  if type(list) ~= "table" then return bad(t("package must be an array of tables")) end
  for index, raw in ipairs(list) do
    local where = ("package %d"):format(index)
    if type(raw) ~= "table" then return bad(where .. ": " .. t("must be a table")) end
    for key in pairs(raw) do
      if not KEYS[key] then return bad(where .. ": " .. t("unknown key") .. ": " .. tostring(key)) end
    end
    local parsed, message = names.parse(tostring(raw.name))
    if not parsed or parsed.name ~= raw.name then return bad(where .. ": " .. (message or t("invalid name"))) end
    where = raw.name
    if result.packages[raw.name] then return bad(where .. ": " .. t("the package appears twice")) end
    if type(raw.version) ~= "string" or raw.version == "" or #raw.version > 128 or raw.version:find("[%c%s]") then
      return bad(where .. ": " .. t("version must be a string"))
    end
    if raw.commit == nil then return bad(where .. ": " .. t("a git package needs a commit")) end
    if type(raw.commit) ~= "string" or not raw.commit:match("^%x+$") or #raw.commit ~= 40 then
      return bad(where .. ": " .. t("commit must be 40 hexadecimal digits"))
    end
    if type(raw.tree) ~= "string" or not raw.tree:match("^h1:[A-Za-z0-9+/]+=*$") or #raw.tree ~= 47 then
      return bad(where .. ": " .. t("tree must be h1: and a base64 sha256"))
    end
    local modules = string_list(raw.modules)
    if not modules then return bad(where .. ": " .. t("modules must be an array of strings")) end
    for _, module in ipairs(modules) do
      if not module:match("^[%w_.%-]+$") then
        return bad(where .. ": " .. t("a module name may only hold letters, digits, _, . and -") .. ": " .. module)
      end
    end
    local requires = string_list(raw.requires)
    if not requires then return bad(where .. ": " .. t("requires must be an array of strings")) end
    local dependencies = {}
    for i, entry in ipairs(requires) do
      local dependency, problem = parse_dependency(entry)
      if not dependency then return bad(where .. ": " .. problem) end
      dependencies[i] = dependency
    end
    result.packages[raw.name] = {
      name = raw.name,
      version = raw.version,
      commit = raw.commit,
      tree = raw.tree,
      modules = modules,
      requires = dependencies,
    }
  end
  return result
end

-- A TOML basic string.
local function quote(text)
  return '"' .. text:gsub('[%c"\\\127]', function(c)
    local named = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\t"] = "\\t", ["\r"] = "\\r" }
    return named[c] or ("\\u%04X"):format(c:byte())
  end) .. '"'
end

local function array(list)
  local items = {}
  for i, item in ipairs(list) do items[i] = quote(item) end
  return "[" .. table.concat(items, ", ") .. "]"
end

---The text of a lock: the same for the same packages.
---@param value {packages: table<string, table>}
---@return string
function lock.encode(value)
  local list = {}
  for name in pairs(value.packages) do list[#list + 1] = name end
  table.sort(list)
  local out = { HEADER, "version = ", tostring(lock.VERSION), "\n" }
  for _, name in ipairs(list) do
    local pkg = value.packages[name]
    out[#out + 1] = "\n[[package]]\n"
    out[#out + 1] = "name = " .. quote(name) .. "\n"
    out[#out + 1] = "version = " .. quote(pkg.version) .. "\n"
    if pkg.commit then out[#out + 1] = "commit = " .. quote(pkg.commit) .. "\n" end
    out[#out + 1] = "tree = " .. quote(pkg.tree) .. "\n"
    local modules = { unpack(pkg.modules) }
    table.sort(modules)
    out[#out + 1] = "modules = " .. array(modules) .. "\n"
    local requires = {}
    for i, dependency in ipairs(pkg.requires) do requires[i] = lock.dependency_text(dependency) end
    table.sort(requires)
    out[#out + 1] = "requires = " .. array(requires) .. "\n"
  end
  return table.concat(out)
end

---Writes the lock in a project's root, only when the text changes, through a
---temporary and a rename.
---@param root string
---@param value table
---@return boolean? changed
---@return string? message
---@return string? code E1203 for a lock `decode` refuses, E0002
function lock.write(root, value)
  local text = lock.encode(value)
  -- (never a lock that luna itself would refuse to read: a project made unusable by what a package gave)
  local decoded, message, code = lock.decode(text)
  if not decoded then return nil, message, code end
  local path = root .. "/" .. lock.FILE
  if fs.read(path) == text then return false end
  local ok, message = fs.write(path, text, { atomic = true })
  if not ok then return nil, message, "E0002" end
  return true
end

---A lock from a resolved graph and what was fetched for each package.
---@param graph {packages: table<string, table>}
---@param fetched table<string, {tree: string, modules: string[]}>
---@return table lock
function lock.from_graph(graph, fetched)
  local packages = {}
  for name, pkg in pairs(graph.packages) do
    local info = fetched[name]
    packages[name] = {
      name = name,
      version = pkg.version or pkg.commit:sub(1, 12),
      commit = pkg.commit,
      tree = info.tree,
      modules = info.modules,
      requires = pkg.requires,
    }
  end
  return { version = lock.VERSION, packages = packages, exists = true }
end

return lock
