-- luna lint --fix (internals/specs/luna-lint.md): the fixes lints mark safe,
-- applied to the files. luna's lints give theirs (`fix`: the text that
-- replaces the diagnostic's range, `fix_text`: the text they saw there);
-- for LuaLS's, luna writes the ones it can prove safe here
-- (`unused-local` -> `_name`). A fix whose range does not hold the text
-- its lint saw, or a file that would no longer compile, is left alone.
local fs = require("@std.fs")
local internal = require("luna.internal")

local fix = {}

local KEYWORDS = {}
for word in ("and break do else elseif end false for function if in local nil not or repeat return then true until while")
:gmatch("%a+") do
  KEYWORDS[word] = true
end

-- The byte offset where each line starts.
local function line_starts(text)
  local starts, at = { 1 }, 1
  while true do
    local newline = text:find("\n", at, true)
    if not newline then return starts end
    at = newline + 1
    starts[#starts + 1] = at
  end
end

-- How often `word` appears in `text` as a whole name.
local function count(text, word)
  local n = 0
  for _ in text:gmatch("%f[%w_]" .. word .. "%f[^%w_]") do n = n + 1 end
  return n
end

-- The fix LuaLS's `unused-local` does not give: `_name`, when the name
-- (the one its message quotes) appears nowhere else in the file, not even
-- in a comment or a string, and `_name` appears nowhere at all: no write
-- or other scope can refer to it, and the new name shadows nothing.
local function unused_local(text, span, message)
  local quoted = message:match("`([%a_][%w_]*)`")
  if span ~= quoted or KEYWORDS[span] or span:sub(1, 1) == "_" then return nil end
  if count(text, span) ~= 1 or count(text, "_" .. span) ~= 0 then return nil end
  return "_" .. span
end

-- A diagnostic's range in `text` (columns are bytes): its first and last byte.
local function span(starts, d)
  local first = starts[d.line] and starts[d.line] + d.column - 1
  local last = starts[d.end_line] and starts[d.end_line] + d.end_column - 1
  if not first or not last or last < first then return nil end
  return first, last
end

---Applies the fixes of `diagnostics` that belong to `text` (one file's):
---the new text and how many fixes went in. A fix that overlaps another
---is left for a next run.
---@param text string
---@param diagnostics table[] luna lint's (`fix`, `fix_text`, `name`, ranges in bytes; `fix_insert`, `fix_line`, `fix_order`)
---@return string text
---@return integer count
function fix.apply(text, diagnostics)
  local starts = line_starts(text)
  local edits = {}
  for _, d in ipairs(diagnostics) do
    local first, last = span(starts, d)
    -- Lines added above line `fix_line`, when it still is the line the
    -- lint saw (several at one place go in their `fix_order`).
    if d.fix_insert and starts[d.fix_line] then
      local at = starts[d.fix_line]
      local line = text:match("^[^\n]*", at)
      if line == d.fix_text then
        edits[#edits + 1] = { first = at, last = at - 1, text = d.fix_insert .. "\n", order = d.fix_order or 0 }
      end
      first = nil
    end
    if first then
      local seen = text:sub(first, last)
      local replacement
      if d.fix and d.fix_text == seen then
        replacement = d.fix
      elseif not d.fix and d.name == "unused-local" then
        replacement = unused_local(text, seen, d.message or "")
      end
      if replacement and replacement ~= seen then
        edits[#edits + 1] = { first = first, last = last, text = replacement }
      end
    end
  end
  table.sort(edits, function(a, b)
    if a.first ~= b.first then return a.first > b.first end
    return (a.order or 0) > (b.order or 0)
  end)
  local done, limit = 0, #text + 1
  local fixed = text
  for _, edit in ipairs(edits) do
    if edit.last < limit then
      fixed = fixed:sub(1, edit.first - 1) .. edit.text .. fixed:sub(edit.last + 1)
      done = done + 1
      limit = edit.first
    end
  end
  -- A file that compiled and would not any more keeps its text.
  if done > 0 and internal.compile(text, "=fix") and not internal.compile(fixed, "=fix") then
    return text, 0
  end
  return fixed, done
end

---Fixes every file of `diagnostics`: how many fixes and how many files
---changed, or nil and a message when a file cannot be read or written.
---@param diagnostics table[]
---@return integer? count
---@return (integer|string)? files_or_message
function fix.run(diagnostics)
  local by_file, order = {}, {}
  for _, d in ipairs(diagnostics) do
    if not by_file[d.file] then
      by_file[d.file] = {}
      order[#order + 1] = d.file
    end
    local list = by_file[d.file]
    list[#list + 1] = d
  end
  local total, changed = 0, 0
  for _, file in ipairs(order) do
    local text, err = fs.read(file)
    if not text then return nil, err end
    local fixed, n = fix.apply(text, by_file[file])
    if n > 0 then
      -- A link's target is what changes (an atomic write to the link
      -- would replace the link with a file).
      local target = fs.realpath(file) or file
      local info = fs.stat(target)
      local ok, write_err = fs.write(target, fixed, { atomic = true, mode = info and info.mode })
      if not ok then return nil, write_err end
      total, changed = total + n, changed + 1
    end
  end
  return total, changed
end

return fix
