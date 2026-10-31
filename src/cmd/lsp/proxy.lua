-- The messages luna lsp changes (docs/specs/luna-lsp.md), in both
-- directions: each passes through `proxy:editor` (editor -> LuaLS) or
-- `proxy:server` (LuaLS -> editor), which return the message to pass on
-- and whether they changed it (an unchanged message goes on as the bytes
-- it came as). Responses are matched to the requests luna cares about by
-- id: ids are the editor's for its requests, LuaLS's for its own.
local proxy = {}

local Proxy = {}
Proxy.__index = Proxy

---A proxy for a workspace (luna.cmd.lsp.workspace's).
---@param ws table
---@return table
function proxy.new(ws)
  return setmetatable({ ws = ws, pending = {} }, Proxy)
end

-- Capabilities luna does not offer: luna fmt formats whole files.
local DROPPED = { "documentRangeFormattingProvider", "documentOnTypeFormattingProvider" }

---An editor's message on its way to LuaLS.
---@param message table
---@return table? message to pass on (nil: none)
---@return boolean changed
function Proxy:editor(message)
  if message.method == "initialize" and message.id ~= nil then self.pending[message.id] = "initialize" end
  return message, false
end

---A message of LuaLS on its way to the editor.
---@param message table
---@return table? message to pass on (nil: none)
---@return boolean changed
function Proxy:server(message)
  if message.method == nil and message.id ~= nil then
    local kind = self.pending[message.id]
    self.pending[message.id] = nil
    if kind == "initialize" and type(message.result) == "table" and type(message.result.capabilities) == "table" then
      for _, name in ipairs(DROPPED) do message.result.capabilities[name] = nil end
      return message, true
    end
  end
  return message, false
end

return proxy
