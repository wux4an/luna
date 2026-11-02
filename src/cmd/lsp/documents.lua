-- The documents the editor has open (internals/specs/luna-lsp.md), their text
-- kept from didOpen and didChange (whole or by ranges), for luna's own
-- work on them: formatting, codestyle-check. Positions are in the code
-- units the server and the editor agreed on: UTF-16 (LSP's default),
-- UTF-8 or UTF-32.
local documents = {}

local Documents = {}
Documents.__index = Documents

---Open documents with positions in `encoding` ("utf-16" by default).
---@param encoding? "utf-8"|"utf-16"|"utf-32"
---@return table
function documents.new(encoding)
  return setmetatable({ encoding = encoding or "utf-16", open_docs = {} }, Documents)
end

-- The length of the UTF-8 sequence at `at` of `text`: 1 for a byte that
-- starts none, or whose continuation bytes are missing (a line break is
-- never taken into a sequence).
local function sequence(text, at)
  local byte = text:byte(at)
  local n = byte >= 0xF0 and byte < 0xF8 and 4 or byte >= 0xE0 and byte < 0xF0 and 3 or byte >= 0xC0 and 2 or 1
  for i = at + 1, at + n - 1 do
    local c = text:byte(i)
    if not c or c < 0x80 or c > 0xBF then return 1 end
  end
  return n
end

-- Code units of an `n`-byte sequence in `encoding`.
local function units(encoding, n)
  if encoding == "utf-8" then return n end
  if encoding == "utf-16" then return n == 4 and 2 or 1 end
  return 1
end

-- The byte offset (1-based, as string.sub's) of `position` in `text`,
-- clamped to the end of its line and of the text.
local function offset(self, text, position)
  local line, column = tonumber(position.line) or 0, tonumber(position.character) or 0
  local at = 1
  for _ = 1, line do
    local nl = text:find("[\r\n]", at)
    if not nl then return #text + 1 end
    at = nl + ((text:sub(nl, nl + 1) == "\r\n") and 2 or 1)
  end
  local counted = 0
  while counted < column and at <= #text do
    local byte = text:byte(at)
    if byte == 10 or byte == 13 then break end
    local n = sequence(text, at)
    counted = counted + units(self.encoding, n)
    at = at + n
  end
  return math.min(at, #text + 1)
end

---Opens `uri` with `text`.
---@param uri string
---@param text string
---@param version? integer
function Documents:open(uri, text, version)
  self.open_docs[uri] = { text = text, version = version }
end

---Applies didChange's `changes` (in order) to `uri`, if it is open.
---@param uri string
---@param changes table[]
---@param version? integer
function Documents:change(uri, changes, version)
  local doc = self.open_docs[uri]
  if not doc then return end
  for _, change in ipairs(changes) do
    if type(change.range) == "table" then
      local from = offset(self, doc.text, change.range.start)
      local to = offset(self, doc.text, change.range["end"])
      if to < from then from, to = to, from end
      doc.text = doc.text:sub(1, from - 1) .. (change.text or "") .. doc.text:sub(to)
    else
      doc.text = change.text or ""
    end
  end
  doc.version = version
end

---Forgets `uri`.
---@param uri string
function Documents:close(uri)
  self.open_docs[uri] = nil
end

---The text of `uri`, or nil when it is not open.
---@param uri string
---@return string?
function Documents:text(uri)
  local doc = self.open_docs[uri]
  return doc and doc.text
end

---The byte offset (1-based) of LSP's `position` in `text`.
---@param text string
---@param position {line: integer, character: integer}
---@return integer
function Documents:offset(text, position)
  return offset(self, text, position)
end

---The text of `uri` in `range`, or nil when it is not open.
---@param uri string
---@param range {start: table, ["end"]: table}
---@return string?
function Documents:slice(uri, range)
  local doc = self.open_docs[uri]
  if not doc or type(range) ~= "table" or type(range.start) ~= "table" or type(range["end"]) ~= "table" then
    return nil
  end
  return doc.text:sub(offset(self, doc.text, range.start), offset(self, doc.text, range["end"]) - 1)
end

---The position just past the end of `text`.
---@param text string
---@return {line: integer, character: integer}
function Documents:end_of(text)
  local line, start = 0, 1
  local at = 1
  while true do
    local nl = text:find("[\r\n]", at)
    if not nl then break end
    at = nl + ((text:sub(nl, nl + 1) == "\r\n") and 2 or 1)
    line, start = line + 1, at
  end
  local count, i = 0, start
  while i <= #text do
    local byte = text:byte(i)
    local n = sequence(text, i)
    count = count + units(self.encoding, n)
    i = i + n
  end
  return { line = line, character = count }
end

return documents
