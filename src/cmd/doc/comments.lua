-- luna doc's comments (internals/specs/luna-doc.md): the `---` block above a
-- definition, the comment at the top of a file, and what they say: their
-- prose (Markdown) and their annotations, those LuaLS reads and luna's
-- own (`@since`, `@keyword`, `@example`). Types come from LuaLS; here a
-- type is only skipped over to find the name and the description after
-- it.
local comments = {}

-- A comment line's text: without `---`/`--` and one space after it; nil
-- for a line that is no line comment (or opens a long comment).
local function text_of(line)
  local rest = line:match("^%s*%-%-%-?(.*)$")
  if not rest or rest:match("^%[=*%[") then return nil end
  return (rest:gsub("^ ", ""))
end

---A comment line's text (without `---`/`--` and one space), or nil.
comments.text = text_of

---The `---` block right above line `line` of `lines` (no blank line in
---between): its lines' text, top to bottom (empty when there is none),
---and the line the block starts at.
---@param lines string[]
---@param line integer
---@return string[]
---@return integer first
function comments.block(lines, line)
  local out = {}
  local i = line - 1
  while i >= 1 and lines[i] and lines[i]:match("^%s*%-%-%-") do
    local text = text_of(lines[i])
    if not text then break end
    table.insert(out, 1, text)
    i = i - 1
  end
  return out, i + 1
end

---The comment at the top of a file (after a shebang) when it is the
---module's: its lines' text and the line it starts at, or nil. A
---block with annotations belongs to the definition under it, not to the
---module.
---@param lines string[]
---@return string[]?
---@return integer? first
---@return integer? last
function comments.leading(lines)
  local i = (lines[1] or ""):match("^#") and 2 or 1
  local first = i
  local out = {}
  while lines[i] and lines[i]:match("^%s*%-%-") do
    local text = text_of(lines[i])
    if not text then break end
    -- `---@diagnostic`, `---@meta` and `---@module` say nothing of a
    -- definition: the module's comment goes on past them.
    -- Only `---@x` is an annotation: `-- @std.fs: …` is prose.
    local tag = lines[i]:match("^%s*%-%-%-@(%w+)")
    if tag and tag ~= "diagnostic" and tag ~= "meta" and tag ~= "module" then return nil end
    if not tag then out[#out + 1] = text end
    i = i + 1
  end
  if #out == 0 then return nil end
  return out, first, i - 1
end

-- The type at the start of `s` (balanced brackets, unions, a function's
-- return), and the rest after it.
local function split_type(s)
  local depth, i, n = 0, 1, #s
  while i <= n do
    local c = s:sub(i, i)
    if c == "(" or c == "{" or c == "[" or c == "<" then
      depth = depth + 1
    elseif c == ")" or c == "}" or c == "]" or c == ">" then
      depth = depth - 1
    elseif c == '"' or c == "'" then
      local close = s:find(c, i + 1, true)
      i = close or n
    elseif c:match("%s") and depth == 0 then
      -- A union or a function's return goes on past a space.
      local before, after = s:sub(1, i - 1), s:sub(i):match("^%s*(.)")
      if not (before:match("[|,:]$") or after == "|" or (after == ":" and before:match("%)$"))) then break end
    end
    i = i + 1
  end
  local kind = s:sub(1, i - 1):gsub("%s+$", "")
  return kind, (s:sub(i):gsub("^%s+", ""))
end

-- A description after a type: without a leading `#`, nil when empty.
local function description(s)
  s = (s or ""):gsub("^#%s*", ""):gsub("%s+$", "")
  return s ~= "" and s or nil
end

local VISIBILITY = { private = true, package = true, protected = true }

---What a block says: `prose` (Markdown, the lines that are no
---annotation), `params` (by name: type, doc, optional), `returns` (type,
---name, doc), `since`, `keywords`, `see`, `deprecated` (its text, or
---true), `examples` (files), `overloads`, `operators` (a class's
---`---@operator add(T): T`), `version` (Lua versions), `generics` (`T`,
---`K: string`), `async`, `nodiscard` and `visibility`.
---@param block string[]
---@return table
function comments.parse(block)
  local doc = {
    params = {},
    returns = {},
    keywords = {},
    see = {},
    examples = {},
    overloads = {},
    operators = {},
    generics = {},
  }
  local prose = {}
  for _, line in ipairs(block) do
    -- Lines of comments.block, or a comment's own lines.
    if line:match("^%s*%-%-") then line = text_of(line) or line end
    -- A tag is a word and a space (or the end): `@std.fs: …` is prose.
    local tag, rest = line:match("^@(%w+)%s+(.-)%s*$")
    if not tag then tag, rest = line:match("^@(%w+)%s*$"), "" end
    if not tag and line:match("^|") then
      -- An alias's `---| value # doc` line: one of its values, no prose.
    elseif not tag then
      prose[#prose + 1] = line
    elseif tag == "param" then
      local name, optional, after = rest:match("^([%w_%.]+)(%??)%s+(.*)$")
      if name then
        local kind, tail = split_type(after)
        doc.params[name] = { type = kind, doc = description(tail), optional = optional == "?" }
      end
    elseif tag == "return" then
      local kind, tail = split_type(rest)
      local name, more = tail:match("^([%a_][%w_]*)%s*(.*)$")
      if name and not tail:match("^#") then
        doc.returns[#doc.returns + 1] = { type = kind, name = name, doc = description(more) }
      else
        doc.returns[#doc.returns + 1] = { type = kind, name = nil, doc = description(tail) }
      end
    elseif tag == "since" then
      doc.since = rest
    elseif tag == "keyword" then
      for word in rest:gmatch("[^,%s]+") do doc.keywords[#doc.keywords + 1] = word end
    elseif tag == "see" then
      doc.see[#doc.see + 1] = rest
    elseif tag == "example" then
      doc.examples[#doc.examples + 1] = rest
    elseif tag == "deprecated" then
      doc.deprecated = rest ~= "" and rest or true
    elseif tag == "overload" then
      doc.overloads[#doc.overloads + 1] = rest
    elseif tag == "operator" then
      doc.operators[#doc.operators + 1] = rest
    elseif tag == "version" then
      doc.version = rest
    elseif tag == "generic" then
      for name in rest:gmatch("[^,]+") do doc.generics[#doc.generics + 1] = (name:gsub("^%s+", ""):gsub("%s+$", "")) end
    elseif tag == "async" then
      doc.async = true
    elseif tag == "nodiscard" then
      doc.nodiscard = true
    elseif VISIBILITY[tag] then
      doc.visibility = tag
    end
  end
  doc.prose = table.concat(prose, "\n"):gsub("^%s+", ""):gsub("%s+$", "")
  return doc
end

---The first sentence of `text`: up to a full stop followed by a capital
---letter or the end, within its first paragraph (a code block is no
---sentence).
---@param text string
---@return string
function comments.summary(text)
  local paragraph = (text or ""):match("^(.-)\n%s*\n") or text or ""
  -- The paragraph ends where a code block, a list or a heading starts.
  local kept = {}
  for line in (paragraph .. "\n"):gmatch("([^\n]*)\n") do
    if line:match("^%s*```") or line:match("^%s*[-*+]%s") or line:match("^%s*%d+[.)]%s") or line:match("^%s*#") then
      break
    end
    kept[#kept + 1] = line
  end
  paragraph = table.concat(kept, "\n"):gsub("%s*\n%s*", " "):gsub("^%s+", ""):gsub("%s+$", "")
  local at = 1
  while true do
    local stop = paragraph:find(".", at, true)
    if not stop then return paragraph end
    -- A sentence ends at a full stop before a space and anything that is
    -- not lower case (`e.g. this` goes on; `Fast. 5x faster` stops).
    local after = paragraph:sub(stop + 1, stop + 2)
    if after == "" or (after:match("^%s") and not after:match("^%s%l")) then return paragraph:sub(1, stop) end
    at = stop + 1
  end
end

return comments
