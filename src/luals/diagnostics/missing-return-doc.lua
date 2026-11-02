-- L8052 missing-return-doc: a public function that returns values and has
-- no `---@return`. Its fix writes one `---@return` per value, with the
-- types LuaLS infers (a value some returns leave out is optional), when
-- it infers them all.
local files = require("files")
local lint = require("luna.lint")

-- The type of the `i`-th value over every return of `func`, or nil.
local function return_type(uri, func, i)
  local kinds, seen, optional = {}, {}, false
  for _, ret in ipairs(func.returns) do
    local expr = ret[i]
    if not expr then
      optional = true
    else
      local kind = lint.inferred(uri, expr)
      if not kind then return nil end
      if kind == "nil" then
        optional = true
      else
        local base = kind:gsub("%?$", "")
        if base ~= kind then optional = true end
        if not seen[base] then
          seen[base] = true
          kinds[#kinds + 1] = base
        end
      end
    end
  end
  if #kinds == 0 then return nil end
  local text = table.concat(kinds, "|")
  if optional then text = (#kinds > 1 and "(" .. text .. ")" or text) .. "?" end
  return text
end

return function(uri, callback)
  local state = files.getState(uri)
  if not state or not state.ast then return end
  for _, export in ipairs(lint.exports(state)) do
    local func = export.func
    local count = 0
    for _, ret in ipairs(func and func.returns or {}) do
      if #ret > count then count = #ret end
    end
    local documented = false
    for _, doc in ipairs(export.docs) do
      if doc.type == "doc.return" then documented = true end
    end
    if count > 0 and not documented then
      local lines, data = {}, nil
      local line, text, indent = lint.annotation_place(uri, export)
      for i = 1, count do
        local kind = return_type(uri, func, i)
        if not kind then
          lines = nil
          break
        end
        lines[#lines + 1] = indent .. "---@return " .. kind
      end
      if lines then data = { insert = table.concat(lines, "\n"), line = line, text = text, order = 1000 } end
      callback({
        start = export.key.start,
        finish = export.key.finish,
        message = lint.message("missing-return-doc", export.name),
        data = data,
      })
    end
  end
end
