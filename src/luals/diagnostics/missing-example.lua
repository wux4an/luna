-- L8055 missing-example: a public function whose docs have no ```lua
-- block and no `---@example`.
local files = require("files")
local lint = require("luna.lint")

return function(uri, callback)
  local state = files.getState(uri)
  if not state or not state.ast then return end
  for _, export in ipairs(lint.exports(state)) do
    if export.func and not lint.has_example(uri, export.docs) then
      callback({
        start = export.key.start,
        finish = export.key.finish,
        message = lint.message("missing-example", export.name),
      })
    end
  end
end
