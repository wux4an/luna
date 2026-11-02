-- L8051 missing-param-type: a public function's parameter without a
-- `---@param` type. Its fix (luna doc --annotate, luna lint --fix, the
-- editor's quick fix) writes the type LuaLS infers above the function,
-- when it infers one.
local files = require("files")
local lint = require("luna.lint")

return function(uri, callback)
  local state = files.getState(uri)
  if not state or not state.ast then return end
  for _, export in ipairs(lint.exports(state)) do
    local func = export.func
    if func and func.args then
      local documented = {}
      for _, doc in ipairs(export.docs) do
        if doc.type == "doc.param" and doc.param then documented[doc.param[1]] = true end
      end
      for i, arg in ipairs(func.args) do
        local name = arg.type == "..." and "..." or arg[1]
        if name and name ~= "self" and name ~= "_" and not documented[name] then
          local kind = lint.inferred(uri, arg)
          local data
          if kind then
            local line, text, indent = lint.annotation_place(uri, export)
            data = { insert = indent .. "---@param " .. name .. " " .. kind, line = line, text = text, order = i }
          end
          callback({
            start = arg.start,
            finish = arg.finish,
            message = lint.message("missing-param-type", name, export.name),
            data = data,
          })
        end
      end
    end
  end
end
