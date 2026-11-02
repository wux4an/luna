-- Where luna doc's items are used (internals/specs/luna-doc.md): "Found in the
-- code", the calls of each function in the project's examples and tests
-- (rustdoc's scraped examples), and "Mentioned in", the guides that link
-- to an item (DocC's). Calls are found in the text of files that require
-- the item's module: `greet.hello(` by the module's local, `:greeting(`
-- for a method of one of its types.
local fs = require("@std.fs")
local model = require("luna.cmd.doc.model")

local uses = {}

-- Up to this many calls per function, the shortest first.
local LIMIT = 5

-- The lines of a call starting on line `n`: until its parentheses close
-- (at most five lines).
local function call_lines(lines, n)
  local out, depth = {}, 0
  for i = n, math.min(#lines, n + 4) do
    local line = lines[i]
    out[#out + 1] = line
    local code = line:gsub('"[^"]*"', ""):gsub("'[^']*'", ""):gsub("%-%-.*$", "")
    for c in code:gmatch("[()]") do depth = depth + (c == "(" and 1 or -1) end
    if depth <= 0 then break end
  end
  return table.concat(out, "\n")
end

local function escape(s)
  return (s:gsub("%p", "%%%0"))
end

---The calls of the functions of `m` in the Lua files under `dirs` of
---`root`: `{[path] = {{file, line, code}…}}`, at most five per function,
---the shortest first (then by file and line).
---@param m table
---@param root string
---@param dirs string[]
---@return table<string, {file: string, line: integer, code: string}[]>
function uses.calls(m, root, dirs)
  local files = {}
  for _, dir in ipairs(dirs) do
    local absolute = root .. "/" .. dir
    if fs.is_dir(absolute) then
      for entry in fs.walk(absolute, { hidden = false }) do
        if entry.type == "file" and entry.name:match("%.lua$") then
          files[#files + 1] = entry.path:sub(#root + 2)
        end
      end
    end
  end
  table.sort(files)
  -- Each function as the code calls it: a module's by its local
  -- (`greet.hello`), a method by its name (`:greeting`).
  local wanted = {}
  for _, mod in ipairs(m.modules) do
    local short = mod.name:match("([%a_][%w_]*)$")
    if mod.kind ~= "program" and short then
      for _, item in ipairs(mod.functions) do
        local how = item.kind == "method" and (":" .. tostring(item.name)) or (short .. "." .. tostring(item.name))
        -- (A method is called on any value: `acct:deposit(`.)
        local before = item.kind == "method" and "" or "%f[%w_.:]"
        wanted[#wanted + 1] = { path = item.path, module = mod.name, pattern = before .. escape(how) .. "%s*[(\"'{]" }
      end
    end
  end
  for _, ty in ipairs(m.types) do
    for _, item in ipairs(ty.methods) do
      local how = (item.kind == "method" and ":" or ".") .. tostring(item.name)
      local prefix = item.kind == "method" and "" or "%f[%w_]" .. escape(tostring(ty.name))
      wanted[#wanted + 1] = { path = item.path, module = ty.module, pattern = prefix .. escape(how) .. "%s*[(\"'{]" }
    end
  end
  local found = {}
  for _, file in ipairs(files) do
    local text = fs.read(root .. "/" .. file) or ""
    local lines = {}
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do lines[#lines + 1] = line end
    for _, want in ipairs(wanted) do
      local requires = want.module and (text:find('require("' .. want.module .. '")', 1, true)
        or text:find("require('" .. want.module .. "')", 1, true) or text:find('require "' .. want.module .. '"', 1, true))
      if requires then
        for n, line in ipairs(lines) do
          local code = line:gsub("%-%-.*$", "")
          if code:find(want.pattern) and not line:match("^%s*%-%-") then
            found[want.path] = found[want.path] or {}
            table.insert(found[want.path], { file = file, line = n, code = call_lines(lines, n) })
          end
        end
      end
    end
  end
  for path, list in pairs(found) do
    table.sort(list, function(a, b)
      if #a.code ~= #b.code then return #a.code < #b.code end
      if a.file ~= b.file then return a.file < b.file end
      return a.line < b.line
    end)
    for i = #list, LIMIT + 1, -1 do list[i] = nil end
    found[path] = list
  end
  return found
end

---The guides that link to each item: `{[path] = {guide…}}`, in the
---guides' order. `guides` are luna.cmd.doc.site's (`{title, page, body}`).
---@param m table
---@param guides {title: string, page: string, body: string}[]
---@return table<string, table[]>
function uses.mentions(m, guides)
  if not m.names then model.index(m) end
  local out = {}
  for _, g in ipairs(guides) do
    local seen = {}
    for name in g.body:gmatch("%[`([^`%]]+)`%]") do
      local entry = model.lookup(m, name)
      if entry and not seen[entry.path] then
        seen[entry.path] = true
        out[entry.path] = out[entry.path] or {}
        table.insert(out[entry.path], g)
      end
    end
  end
  return out
end

return uses
