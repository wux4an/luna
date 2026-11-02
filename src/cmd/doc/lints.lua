-- luna doc's lints from its model (internals/specs/luna-doc.md, the doc group):
-- broken-doc-link (a `` [`name`] `` that names nothing of the project or
-- of @std) and private-doc-link (a public item's link to a private one).
-- They run in luna doc and luna lint; the others of the group are LuaLS
-- diagnostics of luna's plugin (src/luals/diagnostics/), and
-- doctest-failed is the doctests' (luna.cmd.doc.doctest).
local fs = require("@std.fs")
local codes = require("luna.cmd.diagnostics.codes")
local model = require("luna.cmd.doc.model")
local t = require("luna.cmd.lib.i18n")

local lints = {}

-- @std's library (the stubs LuaLS reads), for the names of @std.
local function library()
  return require("luna.internal").prefix() .. "/lib/luna/tools/luals/luna/library/@std"
end

---Whether `name` is one of @std's: a module (`@std.fs`, `std.fs`, `fs`),
---or a name its stub defines (`fs.read`, `std.fs.file`,
---`std.fs.file:read`). It reads the stubs, not @std's whole model.
---@param name string
---@return boolean
function lints.std_has(name)
  local short = name:match("^@std%.(.+)$") or name:match("^std%.(.+)$") or name
  local parts = {}
  for part in short:gmatch("[^.:]+") do parts[#parts + 1] = part end
  -- The longest prefix that is a module (http.server before http).
  for n = #parts, 1, -1 do
    local file = library() .. "/" .. table.concat(parts, "/", 1, n) .. ".lua"
    if fs.is_file(file) then
      if n == #parts then return true end
      local text = fs.read(file) or ""
      local last = parts[#parts]
      return text:find("%f[%w_]" .. last:gsub("%p", "%%%0") .. "%f[^%w_]") ~= nil
    end
  end
  return false
end

-- Where `text` is first found in the lines `first`..`last` of `lines`:
-- the line and the column (bytes), or the first line.
local function position(lines, first, last, text)
  for n = first, last do
    local at = (lines[n] or ""):find(text, 1, true)
    if at then return n, at end
  end
  return first, 1
end

---The diagnostics of model `m` (luna.cmd.doc.model's, with its links
---resolved), each as luna lint's (`{file, line, column, end_line,
---end_column, code, name, group, level, message}`, `file` absolute),
---for the lints `levels` does not allow.
---@param m table
---@param opts {root: string, levels: table<string, string>, links?: table<string, string>}
---@return table[]
function lints.check(m, opts)
  local out = {}
  local broken, private = opts.levels["broken-doc-link"], opts.levels["private-doc-link"]
  if broken == "allow" and private == "allow" and opts.levels["topics-unknown-item"] == "allow" then return out end
  if not m.names then model.index(m) end
  model.resolve_links(m)
  local other_sites = require("luna.cmd.doc.links").resolver(opts.links)
  -- Re-exports (`re.read = fs.read`) name what they take.
  local reexported, owner_of = {}, {}
  for _, mod in ipairs(m.modules) do
    owner_of[mod] = mod.name
    for _, list in ipairs({ mod.functions, mod.values, mod.metamethods }) do
      for _, item in ipairs(list) do owner_of[item] = mod.name end
    end
    for _, item in ipairs(mod.reexports or {}) do reexported[item.path] = item.reexport end
  end
  local lines_cache = {}
  local function lines_of(file)
    if not lines_cache[file] then
      local lines = {}
      for line in ((fs.read(opts.root .. "/" .. file) or "") .. "\n"):gmatch("([^\n]*)\n") do lines[#lines + 1] = line end
      lines_cache[file] = lines
    end
    return lines_cache[file]
  end
  local function add(thing, name, lint, message)
    local level = opts.levels[lint]
    -- (A ---@field's docs are on its own line.)
    local span = thing.doc_lines or (thing.line and { thing.line, thing.line })
    if level == "allow" or not thing.file or not span then return end
    local entry = codes.get(lint)
    local lines = lines_of(thing.file)
    local text = "[`" .. name .. "`]"
    local line, column = position(lines, span[1], span[2], text)
    if column == 1 and not (lines[line] or ""):find(text, 1, true) then
      text = "](" .. name .. ")"
      line, column = position(lines, span[1], span[2], text)
    end
    out[#out + 1] = {
      file = opts.root .. "/" .. thing.file,
      line = line,
      column = column,
      end_line = line,
      end_column = column + #text - 1,
      code = entry.code,
      name = entry.name,
      group = entry.group,
      level = level,
      message = message,
    }
  end
  local function check(thing)
    for name, path in pairs(thing.links or {}) do
      -- `` [`x`](url) `` is a link of its own, not a name to look up.
      local explicit = (thing.doc or ""):find("[`" .. name .. "`](", 1, true)
      if name:sub(1, 1) ~= "#" and not explicit then
        local other, is_other = other_sites(name)
        local target = reexported[name] or reexported[(owner_of[thing] or "") .. "." .. name]
        if path == false and not lints.std_has(target or name) and not (is_other and other) then
          add(thing, name, "broken-doc-link",
            t("`{name}` names nothing that the docs of the project or of @std know", { name = name }))
        elseif path and not thing.private then
          local _, target = model.find(m, path)
          if target and target.private then
            add(thing, name, "private-doc-link",
              t("`{name}` is private: the docs of a public item link to it, and it has no page", { name = name }))
          end
        end
      end
    end
  end
  for _, mod in ipairs(m.modules) do
    check(mod)
    for _, topic in ipairs(mod.topics or {}) do
      for _, name in ipairs(topic.names) do
        local entry = model.lookup(m, name, mod.name)
        local item = entry and select(2, model.find(m, entry.path))
        local owned = false
        for _, type_name in ipairs(mod.types) do
          if entry and entry.path == type_name then owned = true end
        end
        for _, list in ipairs({ mod.functions, mod.values, mod.metamethods }) do
          for _, it in ipairs(list) do
            if it == item then owned = true end
          end
        end
        if not owned then
          add(mod, name, "topics-unknown-item",
            t("`{name}` is in the Topics of {module}, which has no such item", { name = name, module = mod.name }))
        end
      end
    end
    for _, list in ipairs({ mod.functions, mod.values, mod.metamethods }) do
      for _, item in ipairs(list) do check(item) end
    end
  end
  for _, ty in ipairs(m.types) do
    check(ty)
    for _, list in ipairs({ ty.fields, ty.methods, ty.metamethods }) do
      for _, item in ipairs(list) do check(item) end
    end
  end
  table.sort(out, function(a, b)
    if a.file ~= b.file then return a.file < b.file end
    if a.line ~= b.line then return a.line < b.line end
    return a.column < b.column
  end)
  return out
end

---Whether a project's docs may have intra-doc links (a quick look before
---the model): one of its Lua files has `` [` `` or `](`.
---@param root string
---@return boolean
function lints.likely(root)
  for entry in fs.walk(root, { hidden = false }) do
    if entry.type == "dir" and (entry.name == "dist" or entry.name == "build" or entry.name == "deps") then
      entry:skip()
    end
    if entry.type == "file" and entry.name:match("%.lua$") then
      -- Only comments: `t[i](x)` in code is no link.
      for line in ((fs.read(entry.path) or "") .. "\n"):gmatch("([^\n]*)\n") do
        if line:match("^%s*%-%-") and (line:find("[`", 1, true) or line:find("](", 1, true)) then return true end
      end
    end
  end
  return false
end

return lints
