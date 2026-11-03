-- L8050 missing-doc: a public item of a module (a field of the table its
-- file returns) without a comment of prose.
local files = require("files")
local lint = require("luna.lint")

return function(uri, callback)
  local state = files.getState(uri)
  if not state or not state.ast then return end
  for _, export in ipairs(lint.exports(state)) do
    local prose = false
    for _, line in ipairs(lint.doc_lines(export.docs)) do
      if line.text:match("%S") then prose = true end
    end
    if not prose and not lint.prose_above(uri, export.source) then
      callback({ start = export.key.start, finish = export.key.finish, message = lint.message("missing-doc", export.name) })
    end
  end
end
