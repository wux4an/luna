-- `luna doc --coverage` (internals/specs/luna-doc.md): per module, how many of
-- its public items have docs and how many of its functions have an
-- example (a ```lua block or `---@example`), as cargo doc's
-- --show-coverage.
local coverage = {}

local used = require("luna.cmd.doc.model").USED_METAMETHODS

local function has_example(item)
  return (item.doc or ""):find("```lua", 1, true) ~= nil or item.examples ~= nil
end

---The coverage of model `m`: one row per module (programs left out),
---`{name, items, documented, functions, examples}`, and their total.
---@param m table
---@return table[] rows
---@return table total
function coverage.compute(m)
  local rows = {}
  local total = { name = "", items = 0, documented = 0, functions = 0, examples = 0 }
  for _, mod in ipairs(m.modules) do
    if mod.kind ~= "program" then
      local row = { name = mod.name, items = 0, documented = 0, functions = 0, examples = 0 }
      local function count(item, is_function)
        if item.private then return end
        row.items = row.items + 1
        if (item.doc or "") ~= "" then row.documented = row.documented + 1 end
        if is_function then
          row.functions = row.functions + 1
          if has_example(item) then row.examples = row.examples + 1 end
        end
      end
      count(mod, false)
      for _, item in ipairs(mod.functions) do count(item, true) end
      for _, item in ipairs(mod.values) do count(item, false) end
      for _, item in ipairs(mod.metamethods or {}) do
        if used[item.name] then count(item, true) end
      end
      for _, ty in ipairs(m.types) do
        if ty.module == mod.name then
          count(ty, false)
          -- A callback of an options type (`---@field on_x fun(...)` of
          -- `x_options`) is an option to document, not a function to
          -- show in use.
          local options = ty.name:lower():match("options$") ~= nil
          for _, item in ipairs(ty.methods) do
            if not item.from then count(item, not (options and item.field and item.kind == "function")) end
          end
          for _, item in ipairs(ty.fields) do
            if not item.from then count(item, false) end
          end
          for _, item in ipairs(ty.metamethods or {}) do
            if not item.from and used[item.name] then count(item, true) end
          end
        end
      end
      rows[#rows + 1] = row
      for _, key in ipairs({ "items", "documented", "functions", "examples" }) do total[key] = total[key] + row[key] end
    end
  end
  return rows, total
end

local function share(part, whole)
  if whole == 0 then return "—" end
  return ("%d/%d %3d%%"):format(part, whole, math.floor(part * 100 / whole + 0.5))
end

---The table `luna doc --coverage` prints: a column of names, one of docs
---and one of examples, then the total.
---@param rows table[]
---@param total table
---@param labels {module: string, docs: string, examples: string, total: string}
---@return string
function coverage.render(rows, total, labels)
  local utf8 = require("@std.utf8")
  -- Padded to its width on a terminal (a label may be "módulo").
  local function pad(text, width)
    return text .. (" "):rep(width - (utf8.width(text) or #text))
  end
  local lines = { { labels.module, labels.docs, labels.examples } }
  for _, row in ipairs(rows) do
    lines[#lines + 1] = { row.name, share(row.documented, row.items), share(row.examples, row.functions) }
  end
  lines[#lines + 1] = { labels.total, share(total.documented, total.items), share(total.examples, total.functions) }
  local widths = { 0, 0 }
  for _, line in ipairs(lines) do
    for i = 1, 2 do widths[i] = math.max(widths[i], utf8.width(line[i]) or #line[i]) end
  end
  local out = {}
  for i, line in ipairs(lines) do
    out[i] = pad(line[1], widths[1]) .. "  " .. pad(line[2], widths[2]) .. "  " .. line[3]
  end
  return table.concat(out, "\n") .. "\n"
end

return coverage
