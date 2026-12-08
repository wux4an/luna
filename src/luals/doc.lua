-- luna doc's export (internals/specs/luna-doc.md), run inside LuaLS's `--doc` as
-- its `Lua.docScriptPath`: it replaces LuaLS's export, which lists classes
-- and globals, with what luna documents, each module's value (what its file
-- returns). Only what needs LuaLS's types is found here: values, inferred
-- types, signatures, classes and the lines where each thing and its
-- comment start. luna reads the comments' text from the files itself
-- (luna.cmd.doc.model). Runs in LuaLS's Lua 5.5, with `export`, `ws`, `vm`,
-- `guide`, `getLabel`, `util` and `jsonb` given by LuaLS.
---@diagnostic disable: undefined-global
local furi = require("file-uri")
local files = require("files")

-- The raw model's version: luna refuses another.
local RAW = 1

local function path_of(uri)
  -- (Windows: `file:///d%3A/a/b` is `D:/a/b` for luna, which spells the drive in capitals and with `/`)
  local path = furi.decode(uri):gsub("\\", "/")
  return (path:gsub("^(%a):", function(drive) return drive:upper() .. ":" end))
end

-- A source's line (1-based).
local function line_of(source)
  return source and source.start and (guide.rowColOf(source.start)) + 1 or nil
end

local function view(source)
  return vm.getInfer(source):view(ws.rootUri)
end

-- The first line of the comment bound to a definition (its `---` block),
-- or nil.
local function doc_line(source)
  local first
  for _, d in ipairs(source and source.bindDocs or {}) do
    local l = line_of(d)
    if l and (not first or l < first) then first = l end
  end
  return first
end

-- The function a value is: the value itself, or what a local it names
-- holds (`M.twice = helper`).
local function function_of(value)
  if not value then return nil end
  if value.type == "function" then return value end
  if value.type == "getlocal" or value.type == "getglobal" then
    for _, def in ipairs(vm.getDefs(value)) do
      if def.type == "function" then return def end
      if def.value and def.value.type == "function" then return def.value end
    end
  end
  return nil
end

-- A function's signature: its label (LuaLS's, as hover shows it), its
-- parameters and returns with their inferred types.
local function signature(fn, is_method)
  local args = {}
  for i, a in ipairs(fn.args or {}) do
    args[i] = { name = a[1] or (a.type == "..." and "...") or a.type, type = view(a) }
  end
  local returns = {}
  local _, _, max = vm.countReturnsOfFunction(fn)
  for i = 1, max do
    local r = vm.getReturnOfFunction(fn, i)
    returns[i] = { type = r and view(r) or "unknown" }
  end
  return {
    label = getLabel(fn, is_method, 1),
    args = args,
    returns = returns,
    line = line_of(fn),
    async = vm.isAsync(fn, true) or nil,
  }
end

-- One field of a value: a function, a method, a value, a declared field.
local function field_of(field)
  local item = {
    name = guide.getKeyName(field),
    kind = field.type,
    line = line_of(field),
    doc_line = doc_line(field) or doc_line(field.parent),
    type = view(field),
    file = path_of(guide.getUri(field)),
    visible = vm.getVisibleType(field),
    deprecated = vm.getDeprecated(field) and true or nil,
  }
  if field.type == "doc.field" then
    item.owner = field.class and field.class.class and field.class.class[1] or nil
    item.doc = field.comment and field.comment.text or nil
  end
  -- A value taken from another file (`M.read = fs.read`): a re-export,
  -- named as the code names it.
  local value = field.value
  if value and (value.type == "getfield" or value.type == "getlocal" or value.type == "getglobal") then
    local uri = guide.getUri(field)
    for _, def in ipairs(vm.getDefs(value)) do
      local def_uri = guide.getUri(def)
      if def_uri and def_uri ~= uri and def.type ~= "local" then
        local state = files.getState(uri)
        local text = state and files.getText(uri)
        if text then
          item.reexport = text:sub(guide.positionToOffset(state, value.start) + 1,
            guide.positionToOffset(state, value.finish))
        end
        break
      end
    end
  end
  local fn = function_of(field.value)
  if fn then
    item.func = signature(fn, field.type == "setmethod")
    item.deprecated = item.deprecated or (vm.getDeprecated(fn) and true) or nil
    item.doc_line = item.doc_line or doc_line(fn)
  end
  return item
end

-- The classes, aliases and enums a file declares.
local function types_of(ast)
  local types = {}
  for _, d in ipairs(ast.docs or {}) do
    if d.type == "doc.class" then
      local parents = {}
      for i, e in ipairs(d.extends or {}) do parents[i] = view(e) end
      -- Its members, wherever they are set (fields, methods of its table).
      local members, seen = {}, {}
      local global = vm.getGlobal("type", d.class[1])
      if global then
        vm.getClassFields(ws.rootUri, global, vm.ANY, function(field)
          if not seen[field] then
            seen[field] = true
            members[#members + 1] = field_of(field)
          end
        end)
      end
      table.sort(members, function(a, b)
        if tostring(a.name) ~= tostring(b.name) then return tostring(a.name) < tostring(b.name) end
        return (a.line or 0) < (b.line or 0)
      end)
      types[#types + 1] = {
        kind = "class",
        name = d.class[1],
        line = line_of(d),
        doc_line = doc_line(d),
        parents = parents,
        members = members,
      }
    elseif d.type == "doc.alias" then
      -- Its values, one per `---| value # doc` line (or the union).
      local values = {}
      local extends = d.extends
      for _, t in ipairs(extends and (extends.types or { extends }) or {}) do
        local state = files.getState(guide.getUri(d))
        local text = state and files.getText(guide.getUri(d))
        local value = text and
          text:sub(guide.positionToOffset(state, t.start) + 1, guide.positionToOffset(state, t.finish))
        values[#values + 1] = { value = value, doc = t.comment, line = line_of(t) }
      end
      types[#types + 1] = { kind = "alias", name = d.alias[1], line = line_of(d), type = view(d), values = values }
    elseif d.type == "doc.enum" then
      -- Its values: the fields of the table it names.
      local values = {}
      local source = d.bindSource
      local uri = guide.getUri(d)
      local state, text = files.getState(uri), files.getText(uri)
      for _, field in ipairs(source and source.type == "table" and source or {}) do
        local key = field.type == "tablefield" and field.field and field.field[1]
          or field.type == "tableindex" and field.index and field.index[1]
        if key ~= nil then
          -- The value as written (`1`, `"red"`), not its type.
          local value = field.value and state and text and text:sub(guide.positionToOffset(state, field.value.start) + 1,
            guide.positionToOffset(state, field.value.finish))
          values[#values + 1] = { name = tostring(key), value = value, line = line_of(field) }
        end
      end
      types[#types + 1] = { kind = "enum", name = d.enum[1], line = line_of(d), values = values }
    end
  end
  return types
end

-- A module: the value its main chunk returns, walked.
local function module_of(uri)
  local state = files.getState(uri)
  local mod = { file = path_of(uri), fields = {}, types = {} }
  if not state or not state.ast then return mod end
  mod.types = types_of(state.ast)
  local value = state.ast.returns and state.ast.returns[1] and state.ast.returns[1][1]
  if not value then
    mod.kind = "none"
    return mod
  end
  mod.line, mod.type = line_of(value), view(value)
  local table_value = value
  if value.type == "call" and value.node and value.node[1] == "setmetatable" and value.args then
    -- setmetatable(M, {__call = f}): M's fields, and calling the module.
    table_value = value.args[1]
    local meta = value.args[2]
    for _, f in ipairs(meta and meta.type == "table" and meta or {}) do
      local call = guide.getKeyName(f) == "__call" and function_of(f.value)
      if call then mod.call = signature(call, true) end
    end
    mod.kind = "table"
  elseif function_of(value) then
    mod.kind = "function"
    mod.call = signature(function_of(value), false)
    return mod
  else
    mod.kind = "table"
  end
  -- A field that is a table of its own (`M.sub = {}`, then
  -- `function M.sub.run()`): its fields too, three levels down.
  local function nested(field, depth)
    local item = field_of(field)
    local value = field.value
    if depth < 3 and value and value.type == "table" and not item.func then
      local children = {}
      -- (The fields of the field itself: those set later, `M.sub.run = …`,
      -- and the table's own.)
      local seen = {}
      for _, source in ipairs({ field, value }) do
        for _, child in ipairs(vm.getFields(source)) do
          if not seen[child] then
            seen[child] = true
            children[#children + 1] = nested(child, depth + 1)
          end
        end
      end
      table.sort(children, function(a, b)
        if tostring(a.name) ~= tostring(b.name) then return tostring(a.name) < tostring(b.name) end
        return (a.line or 0) < (b.line or 0)
      end)
      if #children > 0 then item.fields = children end
    end
    return item
  end
  for _, field in ipairs(vm.getFields(table_value)) do
    mod.fields[#mod.fields + 1] = nested(field, 1)
  end
  table.sort(mod.fields, function(a, b)
    if tostring(a.name) ~= tostring(b.name) then return tostring(a.name) < tostring(b.name) end
    return (a.line or 0) < (b.line or 0)
  end)
  return mod
end

function export.gatherGlobals()
  local list = {}
  for uri in files.eachFile() do
    if not files.isLibrary(uri) and files.isLua(uri) then list[#list + 1] = uri end
  end
  table.sort(list)
  return list
end

function export.makeDocs(uris)
  local modules = {}
  for _, uri in ipairs(uris) do modules[#modules + 1] = module_of(uri) end
  return modules
end

function export.serializeAndExport(modules, out)
  local file = out .. "/luna-doc.json"
  local ok, err = util.saveFile(file, jsonb.beautify({ raw = RAW, root = path_of(ws.rootUri), modules = modules }))
  return ok, { file }, { err }
end
