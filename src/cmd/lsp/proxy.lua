-- The messages luna lsp changes (docs/specs/luna-lsp.md), in both
-- directions: each passes through `proxy:editor` (editor -> LuaLS) or
-- `proxy:server` (LuaLS -> editor), which return the message to pass on
-- and whether they changed it (an unchanged message goes on as the bytes
-- it came as). Responses are matched to the requests luna cares about by
-- id: ids are the editor's for its requests, LuaLS's for its own.
local json = require("@std.json")
local excluded = require("luna.cmd.lib.exclude")
local engine = require("luna.cmd.lint.engine")
local workspace = require("luna.cmd.lsp.workspace")

local proxy = {}

local Proxy = {}
Proxy.__index = Proxy

---A proxy for a workspace (luna.cmd.lsp.workspace's).
---@param ws table
---@return table
function proxy.new(ws)
  return setmetatable({ ws = ws, pending = {}, raw = {} }, Proxy)
end

-- LSP's severities for luna's levels.
local SEVERITY = { deny = 1, warn = 2 }

-- Whether a file is under [lint].exclude.
local function is_excluded(ws, uri)
  local root, lint = ws.root, ws.project and ws.project.lint
  local file = workspace.path(uri)
  if not (root and lint and lint.exclude and file and file:sub(1, #root + 1) == root .. "/") then return false end
  return excluded(file:sub(#root + 2), lint.exclude)
end

---LuaLS's diagnostics of a file as luna's (`publishDiagnostics` params):
---luna's code, `source` luna, the severity of the lint's level; lints at
---"allow" and files under [lint].exclude have none.
---@param params {uri: string, diagnostics: table[], version?: integer}
---@return table params
function Proxy:diagnostics(params)
  local list = {}
  if not is_excluded(self.ws, params.uri) then
    for _, d in ipairs(type(params.diagnostics) == "table" and params.diagnostics or {}) do
      local entry, level = engine.classify(tostring(d.code), self.ws.levels)
      if level ~= "allow" then
        local out = {}
        for k, v in pairs(d) do out[k] = v end
        out.code, out.source, out.severity = entry.code, "luna", SEVERITY[level] or 1
        list[#list + 1] = out
      end
    end
  end
  return { uri = params.uri, version = params.version, diagnostics = json.array(list) }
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
  if message.method == "textDocument/publishDiagnostics" and type(message.params) == "table" then
    -- Kept as LuaLS sent them: a change of levels republishes from here.
    self.raw[message.params.uri] = message.params
    return { jsonrpc = "2.0", method = message.method, params = self:diagnostics(message.params) }, true
  end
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
