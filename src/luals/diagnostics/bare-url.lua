-- L8053 bare-url: a URL in a `---` comment that CommonMark leaves as text
-- (not `<url>`, not `[text](url)`, not in code).
local files = require("files")
local lint = require("luna.lint")

return function(uri, callback)
  local state = files.getState(uri)
  if not state or not state.ast or not state.ast.docs or lint.undocumented(state) then return end
  local fenced = false
  for _, line in ipairs(lint.doc_lines(state.ast.docs)) do
    local text = line.text
    if text:match("^%s*```") then
      fenced = not fenced
    elseif not fenced and not text:match("^@") and not text:match("^%s*%[[^%]]+%]:%s") then
      -- (`[ref]: https://…` is a link definition: CommonMark's.)
      -- Inline code is code: its URLs are left alone.
      local masked = text:gsub("`[^`]*`", function(code) return ("\0"):rep(#code) end)
      local at = 1
      while true do
        local first, last = masked:find("https?://[^%s<>\"%)%]\0]+", at)
        if not first then break end
        local before = first > 1 and masked:sub(first - 1, first - 1) or ""
        local url = text:sub(first, last):gsub("[.,;:]+$", "")
        if before ~= "<" and before ~= "(" then
          callback({
            start = line.start + first - 1,
            finish = line.start + first - 1 + #url,
            message = lint.message("bare-url", url),
          })
        end
        at = last + 1
      end
    end
  end
end
