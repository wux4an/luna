-- L8054 unknown-doc-section: a heading in a public item's docs that is
-- not one of its sections (Examples, Errors, Raises, Notes); headings in
-- code blocks are code.
local files = require("files")
local lint = require("luna.lint")

local SECTIONS = { Examples = true, Errors = true, Raises = true, Notes = true }

return function(uri, callback)
  local state = files.getState(uri)
  if not state or not state.ast then return end
  for _, export in ipairs(lint.exports(state)) do
    local fenced = false
    for _, line in ipairs(lint.doc_lines(export.docs)) do
      if line.text:match("^%s*```") then
        fenced = not fenced
      elseif not fenced then
        local hashes, title = line.text:match("^(#+)%s+(.-)%s*$")
        if hashes and not SECTIONS[title] then
          callback({
            start = line.start,
            finish = line.start + #line.text,
            message = lint.message("unknown-doc-section", title),
          })
        end
      end
    end
  end
end
