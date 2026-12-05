-- The bridge's wire format (internals/specs/luna-bridge.md): messages `<length>\n<payload>`, a payload being
-- a Lua table literal of data only. Core Lua alone, no requires: the SDK (src/cmd/bridge/sdk/init.lua)
-- holds a copy of encode/decode that runs on Lua 5.1 to 5.4 and LuaJIT, and tests/bridge/wire_test.lua
-- checks that both agree. Nothing here ever calls `load`: the reader is a parser.
--
-- Grammar (no spaces anywhere):
--   value  = "nil" | "true" | "false" | "nan" | "inf" | "-inf" | number | string | table
--   number = -?digits[.digits][(e|E)[+-]digits]
--   string = '"' (any byte but control bytes, '"' and '\\' | '\\"' | '\\\\' | '\\' ddd) '"'
--   table  = "{" [entry {"," entry}] "}"      entry = value | "[" key "]=" value
--   key    = string | number | "true" | "false"
local wire = {}

--- The most bytes of a message's payload.
wire.MAX = 16 * 1024 * 1024
--- The deepest nesting of tables.
wire.DEPTH = 100

local format, byte, sub, find, concat = string.format, string.byte, string.sub, string.find, table.concat
local tostring, type, pairs, sort, tonumber = tostring, type, pairs, table.sort, tonumber

-- Encoding ---------------------------------------------------------------------------------------------

local function escape(c)
  if c == '"' then return '\\"' end
  if c == "\\" then return "\\\\" end
  return format("\\%03d", byte(c))
end

local function number_text(n)
  if n ~= n then return "nan" end
  if n == math.huge then return "inf" end
  if n == -math.huge then return "-inf" end
  return format("%.17g", n)
end

local function key_order(a, b)
  local ta, tb = type(a), type(b)
  if ta ~= tb then return ta < tb end
  if ta == "boolean" then return (not a) and b end
  return a < b
end

local encode_value

local function encode_table(value, out, depth, active)
  if depth > wire.DEPTH then return nil, "table nested too deep" end
  if active[value] then return nil, "table with a cycle" end
  active[value] = true
  local n = #value
  local keyed = {}
  for key in pairs(value) do
    local kind = type(key)
    if kind == "number" then
      if key ~= key then return nil, "NaN key" end
      if not (key >= 1 and key <= n and key == math.floor(key)) then keyed[#keyed + 1] = key end
    elseif kind == "string" or kind == "boolean" then
      keyed[#keyed + 1] = key
    else
      return nil, "key of type " .. kind
    end
  end
  sort(keyed, key_order)
  out[#out + 1] = "{"
  local first = true
  for i = 1, n do
    if not first then out[#out + 1] = "," end
    first = false
    local ok, err = encode_value(value[i], out, depth + 1, active)
    if not ok then return nil, err end
  end
  for _, key in ipairs(keyed) do
    if not first then out[#out + 1] = "," end
    first = false
    out[#out + 1] = "["
    local ok, err = encode_value(key, out, depth + 1, active)
    if not ok then return nil, err end
    out[#out + 1] = "]="
    ok, err = encode_value(value[key], out, depth + 1, active)
    if not ok then return nil, err end
  end
  out[#out + 1] = "}"
  active[value] = nil
  return true
end

encode_value = function(value, out, depth, active)
  local kind = type(value)
  if kind == "string" then
    out[#out + 1] = '"' .. value:gsub('[%c"\\\127]', escape) .. '"'
  elseif kind == "number" then
    out[#out + 1] = number_text(value)
  elseif kind == "boolean" then
    out[#out + 1] = value and "true" or "false"
  elseif kind == "nil" then
    out[#out + 1] = "nil"
  elseif kind == "table" then
    return encode_table(value, out, depth, active)
  else
    return nil, "a " .. kind .. " cannot cross"
  end
  return true
end

--- Encodes data: nil, booleans, numbers, strings and tables of those. A function, a userdata, a cycle or a
--- table nested deeper than `wire.DEPTH` is `nil, message`.
---@param value any
---@return string|nil payload
---@return string? message
function wire.encode(value)
  local out = {}
  local ok, err = encode_value(value, out, 1, {})
  if not ok then return nil, err end
  local text = concat(out)
  if #text > wire.MAX then return nil, "message too large" end
  return text
end

-- Decoding ---------------------------------------------------------------------------------------------

local decode_value

local function problem(pos, message) return nil, format("%s at byte %d", message, pos) end

local function decode_string(text, pos)
  local out, start = {}, pos + 1
  while true do
    local stop = find(text, '[%c"\\\127]', start)
    if not stop then return problem(pos, "unterminated string") end
    local c = sub(text, stop, stop)
    out[#out + 1] = sub(text, start, stop - 1)
    if c == '"' then return concat(out), stop + 1 end
    if c ~= "\\" then return problem(stop, "control byte in a string") end
    local nxt = sub(text, stop + 1, stop + 1)
    if nxt == '"' or nxt == "\\" then
      out[#out + 1] = nxt
      start = stop + 2
    else
      local digits = sub(text, stop + 1, stop + 3)
      local code = find(digits, "^%d%d%d$") and tonumber(digits)
      if not code or code > 255 then return problem(stop, "bad escape") end
      out[#out + 1] = string.char(code)
      start = stop + 4
    end
  end
end

local function decode_number(text, pos)
  local _, stop = find(text, "^%-?%d+", pos)
  if not stop then return problem(pos, "unexpected byte") end
  local _, frac = find(text, "^%.%d+", stop + 1)
  stop = frac or stop
  local _, exp = find(text, "^[eE][%+%-]?%d+", stop + 1)
  stop = exp or stop
  if stop - pos > 40 then return problem(pos, "number too long") end
  local number = tonumber(sub(text, pos, stop))
  if not number then return problem(pos, "bad number") end
  return number, stop + 1
end

local WORDS = { ["nil"] = true, ["true"] = true, ["false"] = true, ["nan"] = true, ["inf"] = true, ["-inf"] = true }

local function decode_table(text, pos, depth)
  if depth > wire.DEPTH then return problem(pos, "table nested too deep") end
  local result, index = {}, 0
  pos = pos + 1
  if sub(text, pos, pos) == "}" then return result, pos + 1 end
  while true do
    if sub(text, pos, pos) == "[" then
      local key, after, err = decode_value(text, pos + 1, depth + 1)
      if after == nil then return nil, err end
      local kind = type(key)
      if kind ~= "string" and kind ~= "number" and kind ~= "boolean" or key ~= key then return problem(pos, "bad key") end
      if sub(text, after, after + 1) ~= "]=" then return problem(after, "expected ]=") end
      if result[key] ~= nil then return problem(pos, "duplicate key") end
      local value, after_value, err2 = decode_value(text, after + 2, depth + 1)
      if after_value == nil then return nil, err2 end
      result[key], pos = value, after_value
    else
      local value, after, err = decode_value(text, pos, depth + 1)
      if after == nil then return nil, err end
      index = index + 1
      if result[index] ~= nil then return problem(pos, "duplicate key") end
      result[index], pos = value, after
    end
    local c = sub(text, pos, pos)
    if c == "}" then return result, pos + 1 end
    if c ~= "," then return problem(pos, "expected , or }") end
    pos = pos + 1
  end
end

-- Returns value, next position; or nil, nil + the message in a third result when it fails. A decoded
-- `nil` is `nil, next position` (so a failure is told by its missing position).
decode_value = function(text, pos, depth)
  local c = sub(text, pos, pos)
  if c == '"' then
    local value, after = decode_string(text, pos)
    if value == nil then return nil, nil, after end
    return value, after
  elseif c == "{" then
    local value, after = decode_table(text, pos, depth)
    if value == nil then return nil, nil, after end
    return value, after
  elseif c == "-" and sub(text, pos, pos + 3) == "-inf" then
    return -math.huge, pos + 4
  elseif c:find("^[%d%-]") then
    local value, after = decode_number(text, pos)
    if value == nil then return nil, nil, after end
    return value, after
  end
  for word in pairs(WORDS) do
    if sub(text, pos, pos + #word - 1) == word then
      local value
      if word == "true" then
        value = true
      elseif word == "false" then
        value = false
      elseif word == "nan" then
        value = 0 / 0
      elseif word == "inf" then
        value = math.huge
      end
      return value, pos + #word
    end
  end
  return nil, nil, format("unexpected byte at %d", pos)
end

--- Decodes a payload: the data, or `nil, message`. Never runs the text as code.
---@param text string
---@return any value
---@return string? message
function wire.decode(text)
  if type(text) ~= "string" then return nil, "a string expected" end
  if #text > wire.MAX then return nil, "message too large" end
  local value, after, message = decode_value(text, 1, 1)
  if after == nil then return nil, tostring(message) end
  if after ~= #text + 1 then return nil, format("trailing bytes at %d", after) end
  return value
end

-- Frames -----------------------------------------------------------------------------------------------

--- `<length>\n<payload>` for a value, or `nil, message`.
---@param value any
---@return string|nil frame
---@return string? message
function wire.frame(value)
  local payload, message = wire.encode(value)
  if not payload then return nil, message end
  return #payload .. "\n" .. payload
end

---@class std.bridge.internal.wire.Reader
---@field chunks string[]
---@field first integer
---@field last integer
---@field offset integer
---@field size integer
---@field want integer?
local Reader = {}
Reader.__index = Reader

--- A reader of frames that arrive in pieces. `push` the bytes, then call `next` until it has nothing.
---@return std.bridge.internal.wire.Reader
function wire.reader()
  return setmetatable({ chunks = {}, first = 1, last = 0, offset = 0, size = 0, want = nil }, Reader)
end

--- Adds the bytes that arrived.
---@param data string
function Reader:push(data)
  if data == "" then return end
  self.last = self.last + 1
  self.chunks[self.last] = data
  self.size = self.size + #data
end

-- The first `n` bytes without removing them (n small), or nil.
function Reader:peek(n)
  if self.size < n then return nil end
  local out, got, i = {}, 0, self.first
  while got < n do
    local chunk = self.chunks[i]
    local from = (i == self.first) and self.offset + 1 or 1
    local piece = sub(chunk, from, from + n - got - 1)
    out[#out + 1] = piece
    got = got + #piece
    i = i + 1
  end
  return concat(out)
end

-- Removes and returns the first `n` bytes.
function Reader:take(n)
  local out, got = {}, 0
  while got < n do
    local chunk = self.chunks[self.first]
    local from = self.offset + 1
    local piece = sub(chunk, from, from + n - got - 1)
    out[#out + 1] = piece
    got = got + #piece
    if from + #piece > #chunk then
      self.chunks[self.first] = nil
      self.first = self.first + 1
      self.offset = 0
    else
      self.offset = self.offset + #piece
    end
  end
  self.size = self.size - n
  return concat(out)
end

--- The next message: its value (`true, value`), `false` when more bytes are needed, or `nil, message`
--- when the stream is not a bridge's (the caller drops the connection).
---@return boolean|nil ready
---@return any value_or_message
function Reader:next()
  if not self.want then
    local head = self:peek(math.min(self.size, 10))
    if not head or head == "" then return false end
    local digits, rest = head:match("^(%d*)(.*)$")
    if #digits > 8 then return nil, "bad frame header" end
    if rest == "" then return false end
    if sub(rest, 1, 1) ~= "\n" or digits == "" then return nil, "bad frame header" end
    local length = tonumber(digits)
    if length > wire.MAX then return nil, "message too large" end
    self:take(#digits + 1)
    self.want = length
  end
  if self.size < self.want then return false end
  local payload = self:take(self.want)
  self.want = nil
  local value, message = wire.decode(payload)
  if value == nil and message then return nil, message end
  return true, value
end

return wire
