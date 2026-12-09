-- luna doc's files of --format md and json (internals/specs/luna-doc.md): the
-- model as JSON (keys sorted, indented: the same model gives the same
-- bytes), and Markdown, one file per module and per type with their
-- items in full, linked to each other, and an index.
local json = require("@std.json")
local md = require("luna.cmd.doc.markdown")

local export = {}

-- Keys whose values are lists, `[]` when empty.
local LISTS = {
  modules = true,
  reexports = true,
  topics = true,
  names = true,
  types = true,
  functions = true,
  values = true,
  metamethods = true,
  fields = true,
  methods = true,
  params = true,
  returns = true,
  keywords = true,
  see = true,
  examples = true,
  overloads = true,
  parents = true,
}

-- `value` as JSON at `indent`; `list`: an empty table is `[]`.
local function encode(value, indent, list)
  if type(value) ~= "table" then return json.encode(value) end
  local pad, inner = ("  "):rep(indent), ("  "):rep(indent + 1)
  if #value > 0 or (list and next(value) == nil) then
    if #value == 0 then return "[]" end
    local parts = {}
    for i, v in ipairs(value) do parts[i] = inner .. encode(v, indent + 1, false) end
    return "[\n" .. table.concat(parts, ",\n") .. "\n" .. pad .. "]"
  end
  local keys = {}
  for k in pairs(value) do keys[#keys + 1] = tostring(k) end
  table.sort(keys)
  if #keys == 0 then return "{}" end
  local parts = {}
  for i, k in ipairs(keys) do
    parts[i] = inner .. json.encode(k) .. ": " .. encode(value[k], indent + 1, LISTS[k])
  end
  return "{\n" .. table.concat(parts, ",\n") .. "\n" .. pad .. "}"
end

---The model as JSON (without its name index, which it is made from).
---@param m table
---@return string
function export.json(m)
  local copy = {}
  for k, v in pairs(m) do
    if k ~= "names" and k ~= "root" and k ~= "private" then copy[k] = v end
  end
  return encode(copy, 0, false) .. "\n"
end

-- The base of a module's or a type's file name.
local function base_of(name)
  return (name:gsub("[^%w%._@-]", "_"))
end

-- The names that differ from another only in case: on Windows and macOS `User.md` and `user.md` are one file, so the
-- one with capitals is written `User.case.md` (the site's pages do the same).
local function folded_names(m)
  local seen, folded = {}, {}
  for _, list in ipairs({ m.modules or {}, m.types or {} }) do
    for _, item in ipairs(list) do
      local base = base_of(item.name)
      local key = base:lower()
      if seen[key] and seen[key] ~= base then folded[key] = true end
      seen[key] = seen[key] or base
    end
  end
  return folded
end

-- A module's or a type's file name.
local function file_of(name, folded)
  local base = base_of(name)
  if folded and folded[base:lower()] and base ~= base:lower() then base = base .. ".case" end
  -- `index.md` is the overview's: a module named index gets `index.module.md`.
  if base == "index" then base = "index.module" end
  return base .. ".md"
end

---The model as Markdown files: `{[name] = text}`, `index.md` (the
---modules) and one file per module and per type, each item in full under
---its owner, names linked to their files.
---@param m table
---@param title string
---@param opts? {file_of?: fun(name: string): string} how a module's or type's file is named (the site's own)
---@return table<string, string>
function export.markdown(m, title, opts)
  local folded = folded_names(m)
  local file_of = opts and opts.file_of or function(name) return file_of(name, folded) end
  local owner = {}
  for _, mod in ipairs(m.modules) do
    owner[mod.name] = mod.name
    for _, list in ipairs({ mod.functions, mod.values }) do
      for _, item in ipairs(list) do owner[item.path] = mod.name end
    end
  end
  for _, ty in ipairs(m.types) do
    owner[ty.name] = ty.name
    for _, list in ipairs({ ty.fields, ty.methods }) do
      for _, item in ipairs(list) do owner[item.path] = ty.name end
    end
  end
  local function link(path)
    return owner[path] and file_of(owner[path]) or nil
  end
  md.use(m.language)
  local files = { ["index.md"] = md.overview(m, title) }
  for _, mod in ipairs(m.modules) do
    local parts = { md.module(mod, m, link) }
    for _, list in ipairs({ mod.functions, mod.values }) do
      for _, item in ipairs(list) do
        if not item.private or m.private then parts[#parts + 1] = md.item(item, link, 2, m.root) end
      end
    end
    files[file_of(mod.name)] = table.concat(parts, "\n")
  end
  for _, ty in ipairs(m.types) do
    local parts = { md.type(ty, link) }
    for _, item in ipairs(ty.methods) do
      if not item.private or m.private then parts[#parts + 1] = md.item(item, link, 2, m.root) end
    end
    files[file_of(ty.name)] = table.concat(parts, "\n")
  end
  return files
end

return export
