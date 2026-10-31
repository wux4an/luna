-- The messages luna lsp changes (docs/specs/luna-lsp.md), in both
-- directions: each passes through `proxy:editor` (editor -> LuaLS) or
-- `proxy:server` (LuaLS -> editor), which return the message to pass on
-- and whether they changed it (an unchanged message goes on as the bytes
-- it came as). Responses are matched to the requests luna cares about by
-- id: ids are the editor's for its requests, LuaLS's for its own.
local json = require("@std.json")
local excluded = require("luna.cmd.lib.exclude")
local engine = require("luna.cmd.lint.engine")
local documents = require("luna.cmd.lsp.documents")
local lsp_format = require("luna.cmd.lsp.format")
local workspace = require("luna.cmd.lsp.workspace")

local proxy = {}

local Proxy = {}
Proxy.__index = Proxy

---A proxy for a workspace (luna.cmd.lsp.workspace's).
---@param ws table
---@return table
function proxy.new(ws)
  return setmetatable({ ws = ws, pending = {}, raw = {}, docs = documents.new() }, Proxy)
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

-- LSP's error code for a request that could not be done.
local REQUEST_FAILED = -32803

---The answer to a formatting request: luna fmt on the document's text,
---one edit of the whole document (none when nothing changes, when the
---document is not open, not Lua or under [fmt].exclude), or an error with
---luna fmt's message and code.
---@param message table
---@return table response
function Proxy:format(message)
  local uri = type(message.params) == "table" and type(message.params.textDocument) == "table"
    and message.params.textDocument.uri
  local text = uri and self.docs:text(uri)
  local response = { jsonrpc = "2.0", id = message.id, result = json.array({}) }
  if not text or not lsp_format.applies(self.ws, uri) then return response end
  local formatted, problem = lsp_format.text(self.ws, uri, text)
  if not formatted then
    response.result = nil
    response.error = {
      code = REQUEST_FAILED,
      message = ("%s (%s)"):format(problem.message, problem.code),
      data = { code = problem.code },
    }
  elseif formatted ~= text then
    response.result = json.array({ {
      range = { start = { line = 0, character = 0 }, ["end"] = self.docs:end_of(text) },
      newText = formatted,
    } })
  end
  return response
end

---An editor's message on its way to LuaLS.
---@param message table
---@return table? message to pass on (nil: none)
---@return boolean changed
---@return (fun(): table)? job luna's own answer, to run in a task of its own and send to the editor
function Proxy:editor(message)
  local method, params = message.method, type(message.params) == "table" and message.params or {}
  local doc = type(params.textDocument) == "table" and params.textDocument or {}
  if method == "initialize" and message.id ~= nil then
    self.pending[message.id] = "initialize"
  elseif method == "textDocument/didOpen" and type(doc.text) == "string" then
    self.docs:open(doc.uri, doc.text, doc.version)
  elseif method == "textDocument/didChange" and type(params.contentChanges) == "table" then
    self.docs:change(doc.uri, params.contentChanges, doc.version)
  elseif method == "textDocument/didClose" then
    self.docs:close(doc.uri)
  elseif method == "textDocument/formatting" and message.id ~= nil then
    return nil, false, function() return self:format(message) end
  end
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
      local caps = message.result.capabilities
      for _, name in ipairs(DROPPED) do caps[name] = nil end
      -- The documents' positions are in the units LuaLS chose.
      if type(caps.positionEncoding) == "string" then self.docs.encoding = caps.positionEncoding end
      return message, true
    end
  end
  return message, false
end

return proxy
