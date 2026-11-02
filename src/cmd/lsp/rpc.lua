-- JSON-RPC's framing for luna lsp (internals/specs/luna-lsp.md): each message is
-- a header block (`Content-Length: N`, others ignored) and N bytes of
-- JSON. The reader takes the stream in pieces of any size; a body is
-- gathered as a list of pieces and joined once, never grown a piece at a
-- time.
local json = require("@std.json")
local t = require("luna.cmd.lib.i18n")

local rpc = {}

-- Bounds: a header block is short; a body may be a large response.
local MAX_HEADER = 64 * 1024
local MAX_BODY = 256 * 1024 * 1024

---`body` with its header.
---@param body string
---@return string
function rpc.frame(body)
  return "Content-Length: " .. #body .. "\r\n\r\n" .. body
end

-- `value` with every NUL byte of its strings as U+FFFD.
local function without_nul(value)
  if type(value) == "string" then return (value:gsub("%z", "\239\191\189")) end
  if type(value) ~= "table" or value == json.null then return value end
  local copy = {}
  for k, v in pairs(value) do copy[k] = without_nul(v) end
  return setmetatable(copy, getmetatable(value))
end

---A message as JSON. A NUL byte, which @std.json does not write (LuaLS
---quotes a line of code holding one), becomes U+FFFD.
---@param value any
---@return string
function rpc.encode(value)
  local ok, text = pcall(json.encode, value)
  if ok then return text end
  return json.encode(without_nul(value))
end

-- The body's length from a header block, or nil and a message.
local function length_of(headers)
  local length
  for line in (headers .. "\r\n"):gmatch("(.-)\r\n") do
    local name, value = line:match("^([^:]+):%s*(.-)%s*$")
    if name and name:lower() == "content-length" then length = value end
  end
  if not length then return nil, t("a message has no Content-Length header") end
  local n = length:match("^%d+$") and #length <= 10 and tonumber(length)
  if not n or n > MAX_BODY then return nil, t("a message has a bad Content-Length: {value}", { value = length }) end
  return n
end

---A reader: `reader:feed(bytes)` returns the messages completed by those
---bytes (a list of bodies, maybe empty), or nil and a message when the
---stream is not JSON-RPC (the reader is then of no further use).
---@return {feed: fun(self: table, bytes: string): string[]?, string?}
function rpc.reader()
  local header, need, pieces, have = "", nil, {}, 0
  local reader = {}
  function reader:feed(bytes)
    local out = {}
    while true do
      if not need then
        header = header .. bytes
        bytes = ""
        local stop = header:find("\r\n\r\n", 1, true)
        if not stop then
          if #header > MAX_HEADER then return nil, t("a message's header is too long") end
          return out
        end
        local n, err = length_of(header:sub(1, stop - 1))
        if not n then return nil, err end
        local rest = header:sub(stop + 4)
        header, need, pieces, have = "", n, { rest }, #rest
      else
        if bytes ~= "" then
          pieces[#pieces + 1] = bytes
          have = have + #bytes
          bytes = ""
        end
        if have < need then return out end
        local all = table.concat(pieces)
        out[#out + 1] = all:sub(1, need)
        bytes = all:sub(need + 1)
        need, pieces, have = nil, {}, 0
      end
    end
  end

  return reader
end

return rpc
