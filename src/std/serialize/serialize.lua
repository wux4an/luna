-- Saves Lua values as Lua source and reads them back, without running code.
-- [`dump`] writes a value as `return …`; [`load`] reads that text, or the same
-- literal subset written by hand. It never calls `load`, so no code runs and
-- a file cannot do harm.
--
-- Keys keep their types: an integer key stays an integer, and an int64 keeps
-- every digit. The same value gives the same text every time, so the text can
-- be diffed and stored. Functions, threads, other userdata and cycles raise.
--
-- # Examples
--
-- ```lua
-- local text = serialize.dump({ name = "luna", [1] = true, nested = { 1, 2 } })
-- local value = assert(serialize.load(text))
-- value.nested[2] --> 2
-- ```

-- Developer notes: a Lua module over @std.int64; its reader is a recursive
-- descent parser (internals/specs/std-serialize.md).
local int64 = require("@std.int64")

---@class std.serialize
local serialize = {}

local MAX_DEPTH = 1000

local KEYWORDS = {}
for word in ([[and break do else elseif end false for function if in local nil not or repeat return then true
    until while]]):gmatch("%a+") do KEYWORDS[word] = true end

-- --- dump ------------------------------------------------------------------

local ESCAPES = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }

local function valid_utf8_char(s, i)
  local c = s:byte(i)
  local n = c >= 0xC2 and c <= 0xDF and 1 or c >= 0xE0 and c <= 0xEF and 2 or c >= 0xF0 and c <= 0xF4 and 3 or 0
  if n == 0 then return 0 end
  for k = 1, n do
    local b = s:byte(i + k)
    if not b or b < 0x80 or b > 0xBF then return 0 end
  end
  return n + 1
end

-- A string literal: printable UTF-8 kept, anything else as \ddd.
local function quote(s)
  local out, i, n = { '"' }, 1, #s
  while i <= n do
    local c = s:sub(i, i)
    local b = c:byte()
    if ESCAPES[c] then
      out[#out + 1] = ESCAPES[c]
      i = i + 1
    elseif b >= 0x20 and b < 0x7F then
      out[#out + 1] = c
      i = i + 1
    else
      local len = b >= 0x80 and valid_utf8_char(s, i) or 0
      if len > 0 then
        out[#out + 1] = s:sub(i, i + len - 1)
        i = i + len
      else
        out[#out + 1] = ("\\%03d"):format(b)
        i = i + 1
      end
    end
  end
  out[#out + 1] = '"'
  return table.concat(out)
end

local function number_text(x)
  if x ~= x then return "0/0" end
  if x == math.huge then return "1/0" end
  if x == -math.huge then return "-1/0" end
  if x == math.floor(x) and math.abs(x) < 1e15 then return ("%d"):format(x) end
  for precision = 15, 17 do
    local text = ("%." .. precision .. "g"):format(x)
    if tonumber(text) == x then return text end
  end
  return ("%.17g"):format(x)
end

local RANK = { number = 1, string = 2, boolean = 3 }

local function key_less(a, b)
  local ta, tb = type(a), type(b)
  if ta ~= tb then
    local ra, rb = RANK[ta] or 4, RANK[tb] or 4
    if ra ~= rb then return ra < rb end
    return ta < tb
  end
  if ta == "number" or ta == "string" then return a < b end
  if ta == "boolean" then return not a and b end
  return tostring(a) < tostring(b)
end

local function scalar(v, path)
  local kind = type(v)
  if kind == "nil" then return "nil" end
  if kind == "boolean" then return tostring(v) end
  if kind == "number" then return number_text(v) end
  if kind == "string" then return quote(v) end
  if kind == "userdata" and int64.is(v) then
    local text = ("%q"):format(tostring(v))
    return v:is_unsigned() and "int64.unsigned(" .. text .. ")" or "int64(" .. text .. ")"
  end
  error(("serialize.dump: cannot write a %s at %s"):format(kind, path), 0)
end

--- The options of [`dump`].
---@class std.serialize.dump_options
---@field pretty? boolean writes one entry per line; default `false`
---@field indent? string the text of one level; default two spaces

--- Returns `value` as Lua source that [`load`] reads back.
---
--- The keys come in a fixed order: the list part first, then the other
--- numbers, the strings and the booleans, each sorted. A table that appears
--- twice is written twice.
---
--- # Examples
---
--- ```lua
--- local text = serialize.dump({ name = "luna", [1] = true, nested = { 1, 2 } })
--- text --> 'return {true, name = "luna", nested = {1, 2}}'
--- ```
---
--- With `pretty`, each entry gets its own line, indented by two spaces:
---
--- ```lua
--- local text = serialize.dump({ a = { 1, 2 }, b = {} }, { pretty = true })
--- text --> "return {\n  a = {\n    1,\n    2,\n  },\n  b = {},\n}"
--- ```
---
--- # Raises
---
--- Raises if `value` holds a cycle, a function, a thread or a userdata other
--- than int64, or if it nests deeper than 1000 levels.
---
--- ```lua should-raise
--- serialize.dump({ f = print })
--- ```
---
--- # Notes
---
--- - A `nil` ends the list part: `serialize.dump({ 1, nil, 3 })` gives `{1, [3] = 3}`.
---@param value any
---@param opts? std.serialize.dump_options
---@return string source the Lua source, starting with `return`
function serialize.dump(value, opts)
  local pretty = opts and opts.pretty
  local indent = opts and opts.indent or "  "
  local open = {}
  local function write(v, depth, path)
    if type(v) ~= "table" then return scalar(v, path) end
    if open[v] then error(("serialize.dump: a table contains itself (a cycle) at %s"):format(path), 0) end
    if depth >= MAX_DEPTH then error("serialize.dump: nesting deeper than 1000 levels", 0) end
    open[v] = true
    local n = 0
    while v[n + 1] ~= nil do n = n + 1 end
    local entries = {}
    for i = 1, n do entries[#entries + 1] = write(v[i], depth + 1, ("%s[%d]"):format(path, i)) end
    local keys = {}
    for k in pairs(v) do
      if not (type(k) == "number" and k >= 1 and k <= n and k == math.floor(k)) then keys[#keys + 1] = k end
    end
    table.sort(keys, key_less)
    for _, k in ipairs(keys) do
      local key
      if type(k) == "string" and k:match("^[%a_][%w_]*$") and not KEYWORDS[k] then
        key = k
      else
        key = "[" .. scalar(k, path) .. "]"
      end
      entries[#entries + 1] = key .. " = " .. write(v[k], depth + 1, path .. "." .. tostring(k))
    end
    open[v] = nil
    if #entries == 0 then return "{}" end
    if not pretty then return "{" .. table.concat(entries, ", ") .. "}" end
    local pad = indent:rep(depth + 1)
    return "{\n" .. pad .. table.concat(entries, ",\n" .. pad) .. ",\n" .. indent:rep(depth) .. "}"
  end
  local ok, text = pcall(write, value, 0, "the top")
  if not ok then error(text, 2) end
  return "return " .. text
end

-- --- load ------------------------------------------------------------------

local Reader = {}
Reader.__index = Reader

function Reader:fail(what, at)
  local pos = at or self.pos
  local before = self.text:sub(1, pos - 1)
  local _, lines = before:gsub("\n", "")
  local column = pos - (before:match(".*\n()") or 1) + 1
  error({ message = ("line %d, column %d: %s"):format(lines + 1, column, what) }, 0)
end

-- Skips whitespace and comments.
function Reader:skip()
  local text = self.text
  while true do
    local pos = text:find("[^ \t\r\n]", self.pos)
    if not pos then
      self.pos = #text + 1
      return
    end
    self.pos = pos
    if text:sub(pos, pos + 1) ~= "--" then return end
    local level = text:match("^%-%-%[(=*)%[", pos)
    if level then
      local close = text:find("]" .. level .. "]", pos, true)
      if not close then self:fail("unfinished comment") end
      self.pos = close + #level + 2
    else
      self.pos = (text:find("\n", pos, true) or #text) + 1
    end
  end
end

function Reader:peek(pattern)
  self:skip()
  return self.text:match("^" .. pattern, self.pos)
end

function Reader:expect(literal)
  self:skip()
  if self.text:sub(self.pos, self.pos + #literal - 1) ~= literal then
    self:fail(("%q expected"):format(literal))
  end
  self.pos = self.pos + #literal
end

local SIMPLE = {
  a = "\a",
  b = "\b",
  f = "\f",
  n = "\n",
  r = "\r",
  t = "\t",
  v = "\v",
  ["\\"] = "\\",
  ['"'] = '"',
  ["'"] = "'",
  ["\n"] = "\n",
}

function Reader:string()
  local text, start = self.text, self.pos
  local quote_char = text:sub(start, start)
  local level = text:match("^%[(=*)%[", start)
  if level then
    local body = start + #level + 2
    local close = text:find("]" .. level .. "]", body, true)
    if not close then self:fail("unfinished long string", start) end
    self.pos = close + #level + 2
    local s = text:sub(body, close - 1)
    return (s:gsub("^\r?\n", ""))
  end
  local out, i = {}, start + 1
  while true do
    local c = text:sub(i, i)
    if c == "" or c == "\n" then self:fail("unfinished string", start) end
    if c == quote_char then break end
    if c == "\\" then
      local e = text:sub(i + 1, i + 1)
      if SIMPLE[e] then
        out[#out + 1], i = SIMPLE[e], i + 2
      elseif e:match("%d") then
        local digits = text:match("^%d%d?%d?", i + 1)
        local b = tonumber(digits) --[[@as integer]]
        if b > 255 then self:fail("escape too large", i) end
        out[#out + 1], i = string.char(b), i + 1 + #digits
      else
        self:fail("invalid escape", i)
      end
    else
      out[#out + 1], i = c, i + 1
    end
  end
  self.pos = i + 1
  return table.concat(out)
end

function Reader:number()
  local text = self.text
  local literal = text:match("^0[xX]%x+", self.pos) or text:match("^%d+%.?%d*[eE][%+%-]?%d+", self.pos)
    or text:match("^%.%d+[eE][%+%-]?%d+", self.pos) or text:match("^%d+%.?%d*", self.pos)
    or text:match("^%.%d+", self.pos)
  if not literal then self:fail("number expected") end
  self.pos = self.pos + #literal
  local value = tonumber(literal)
  -- 1/0, -1/0 and 0/0: the only division allowed
  if self:peek("/") then
    if not (literal == "1" or literal == "0") then self:fail("only 1/0 and 0/0 are allowed") end
    self.pos = self.pos + 1
    self:skip()
    if not self.text:match("^0[^%w%.]", self.pos) and self.text:sub(self.pos) ~= "0" then
      self:fail("only 1/0 and 0/0 are allowed")
    end
    self.pos = self.pos + 1
    return literal == "1" and math.huge or 0 / 0
  end
  return value
end

function Reader:value(depth)
  if depth > MAX_DEPTH then self:fail("nesting deeper than 1000 levels") end
  self:skip()
  local text, pos = self.text, self.pos
  local c = text:sub(pos, pos)
  if c == "{" then return self:table(depth) end
  if c == '"' or c == "'" or text:match("^%[=*%[", pos) then return self:string() end
  if c == "-" then
    self.pos = pos + 1
    self:skip()
    local v = self:number()
    return -v
  end
  if c:match("[%d%.]") then return self:number() end
  local word = text:match("^[%a_][%w_]*", pos)
  if word == "true" or word == "false" or word == "nil" then
    self.pos = pos + #word
    if word == "nil" then return nil end
    return word == "true"
  end
  if word == "int64" then
    self.pos = pos + 5
    local unsigned = false
    if self:peek("%.unsigned") then
      self.pos, unsigned = self.pos + 9, true
    end
    self:expect("(")
    self:skip()
    local digits = self:string()
    self:expect(")")
    local v, err = (unsigned and int64.unsigned or int64.signed)(digits)
    if not v then self:fail(err) end
    return v
  end
  if c == "" then self:fail("value expected, found the end") end
  self:fail(("unexpected %q"):format(word or c))
end

function Reader:table(depth)
  self.pos = self.pos + 1
  local t, n = {}, 0
  while true do
    self:skip()
    local c = self.text:sub(self.pos, self.pos)
    if c == "}" then
      self.pos = self.pos + 1
      return t
    end
    if c == "[" and not self.text:match("^%[=*%[", self.pos) then
      self.pos = self.pos + 1
      local key = self:value(depth + 1)
      if key == nil or key ~= key then self:fail("invalid key") end
      self:expect("]")
      self:expect("=")
      t[key] = self:value(depth + 1)
    else
      local name = self.text:match("^([%a_][%w_]*)%s*=[^=]", self.pos)
      if name and not KEYWORDS[name] then
        self.pos = self.text:find("=", self.pos, true) + 1
        t[name] = self:value(depth + 1)
      else
        n = n + 1
        t[n] = self:value(depth + 1)
      end
    end
    self:skip()
    local sep = self.text:sub(self.pos, self.pos)
    if sep == "," or sep == ";" then
      self.pos = self.pos + 1
    elseif sep ~= "}" then
      self:fail("',' or '}' expected")
    end
  end
end

--- Reads a value that [`dump`] wrote, or the same literal subset written by hand.
---
--- The text holds tables, strings, numbers, booleans, `nil`, `1/0`, `-1/0`,
--- `0/0`, `int64("…")` and `int64.unsigned("…")`. Comments, both quote kinds,
--- long strings, `;` separators, trailing commas and an optional `return` are
--- accepted. Calls, operators and names are not.
---
--- # Examples
---
--- ```lua
--- # local fs = require("@std.fs")
--- # assert(fs.write("cache.lua", serialize.dump({ n = 1 })))
--- local value = assert(serialize.load(assert(fs.read("cache.lua"))))
--- value.n --> 1
--- ```
---
--- A value written by hand, with a comment and a trailing comma:
---
--- ```lua
--- local value = assert(serialize.load([[
--- -- settings written by hand
--- return { port = 8080, hosts = { "a", "b", }; debug = false }
--- ]]))
--- value.port --> 8080
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: the text is not in the literal subset. The message gives the
---   line and the column.
---
--- ```lua
--- local value, message, code = serialize.load("return {\n  a = ?\n}")
--- code --> "invalid"
--- message --> 'serialize.load: line 2, column 7: unexpected "?"'
--- ```
---
--- # Raises
---
--- Raises if `text` is not a string.
---
--- # Notes
---
--- - `nil` is a value too: `serialize.load("return nil")` returns `nil` with no
---   message, so check the message to tell a `nil` value from an error.
--- - Nesting is limited to 1000 levels; deeper text is `invalid`.
---@param text string
---@return any value the value, or `nil` when the text is invalid
---@return string? message why it failed, with the line and the column
---@return string? code `invalid`
function serialize.load(text)
  if type(text) ~= "string" then
    error(("bad argument #1 to 'load' (string expected, got %s)"):format(type(text)), 2)
  end
  local reader = setmetatable({ text = text, pos = 1 }, Reader)
  local ok, result = pcall(function()
    if reader:peek("return%f[^%w_]") then reader.pos = reader.pos + 6 end
    local value = reader:value(1)
    reader:skip()
    if reader.pos <= #text then reader:fail("unexpected text after the value") end
    return value
  end)
  if ok then return result end
  if type(result) == "table" then return nil, "serialize.load: " .. result.message, "invalid" end
  error(result, 0)
end

return serialize
