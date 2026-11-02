-- The messages luna lsp changes (internals/specs/luna-lsp.md), in both
-- directions: each passes through `proxy:editor` (editor -> LuaLS) or
-- `proxy:server` (LuaLS -> editor), which return the message to pass on
-- and whether they changed it (an unchanged message goes on as the bytes
-- it came as). Responses are matched to the requests luna cares about by
-- id: ids are the editor's for its requests, LuaLS's for its own.
local json = require("@std.json")
local codes = require("luna.cmd.diagnostics.codes")
local excluded = require("luna.cmd.lib.exclude")
local t = require("luna.cmd.lib.i18n")
local engine = require("luna.cmd.lint.engine")
local documents = require("luna.cmd.lsp.documents")
local lsp_format = require("luna.cmd.lsp.format")
local templates = require("luna.cmd.lsp.templates")
local workspace = require("luna.cmd.lsp.workspace")

local proxy = {}

local Proxy = {}
Proxy.__index = Proxy

---A proxy for a workspace (luna.cmd.lsp.workspace's).
---@param ws table
---@return table
function proxy.new(ws)
  return setmetatable({ ws = ws, pending = {}, raw = {}, docs = documents.new(), style = {}, turns = {}, tmpl = {} },
    Proxy)
end

-- LSP's severities for luna's levels.
local SEVERITY = { deny = 1, warn = 2 }

-- Whether a file is under [lint].exclude.
local function is_excluded(ws, uri)
  local root, lint = ws.root, ws.project and ws.project.lint
  local file = workspace.real(uri)
  if not (root and lint and lint.exclude and file and file:sub(1, #root + 1) == root .. "/") then return false end
  return excluded(file:sub(#root + 2), lint.exclude)
end

---What luna knows of the template `uri` (templates.read's), from its
---open text or the file: nil when it is no template or cannot be read.
---@param uri string
---@return {text: string, spans?: table, declared?: boolean, error?: table}?
function Proxy:template(uri)
  if not templates.is(uri) then return nil end
  local text = self.docs:text(uri)
  local cached = self.tmpl[uri]
  if cached and cached.text == text and text then return cached end
  if not text then
    local path = workspace.path(uri)
    text = path and require("@std.fs").read(path)
    if not text then return nil end
  end
  local info = templates.read(text, uri:match("[^/]*$"))
  info.text = text
  self.tmpl[uri] = info
  return info
end

-- Whether LSP's `range` of the template `info` lies in its code.
-- With `places`, an empty range is out too: LuaLS's place for a local of
-- the chunk's first line (a declared input), which the template never
-- shows.
function Proxy:in_code(info, range, places)
  if type(range) ~= "table" or type(range.start) ~= "table" or type(range["end"]) ~= "table" then return false end
  local from, to = self.docs:offset(info.text, range.start), self.docs:offset(info.text, range["end"])
  if places and from == to then return false end
  return templates.in_code(info, from) and templates.in_code(info, to)
end

---LuaLS's places (Location, LocationLink, DocumentHighlight, or a list of
---them) without those of templates outside their code.
---@param result any
---@return any
function Proxy:keep_places(result)
  if type(result) ~= "table" then return result end
  local list = result[1] == nil and (result.uri or result.targetUri) and { result } or result
  local kept = {}
  for _, place in ipairs(list) do
    local uri = type(place) == "table" and (place.uri or place.targetUri)
    local info = uri and self:template(uri)
    -- A DocumentHighlight has no uri: it is of the request's document.
    if type(place) == "table" and not uri then info = self.places_of and self:template(self.places_of) end
    local range = type(place) == "table" and (place.range or place.targetSelectionRange)
    if not info or (info.spans and self:in_code(info, range, true)) then kept[#kept + 1] = place end
  end
  return json.array(kept)
end

---A WorkspaceEdit without the edits of templates outside their code
---(LuaLS would rename a declared input in the line the template never
---shows): true when it dropped any.
---@param edit any
---@return boolean dropped
function Proxy:keep_code(edit)
  if type(edit) ~= "table" then return false end
  local dropped = false
  local function filter(uri, edits)
    local info = self:template(uri)
    if not info or type(edits) ~= "table" then return edits end
    local kept = {}
    for _, e in ipairs(edits) do
      if type(e) == "table" and info.spans and self:in_code(info, e.range, true) then kept[#kept + 1] = e end
    end
    dropped = dropped or #kept < #edits
    return json.array(kept)
  end
  if type(edit.changes) == "table" then
    for uri, edits in pairs(edit.changes) do edit.changes[uri] = filter(uri, edits) end
  end
  for _, change in ipairs(type(edit.documentChanges) == "table" and edit.documentChanges or {}) do
    if type(change) == "table" and type(change.textDocument) == "table" then
      change.edits = filter(change.textDocument.uri, change.edits)
    end
  end
  return dropped
end

---Whether a WorkspaceEdit still has an edit.
---@param edit any
---@return boolean
function Proxy:has_edits(edit)
  if type(edit) ~= "table" then return false end
  for _, edits in pairs(type(edit.changes) == "table" and edit.changes or {}) do
    if type(edits) == "table" and #edits > 0 then return true end
  end
  for _, change in ipairs(type(edit.documentChanges) == "table" and edit.documentChanges or {}) do
    if type(change) ~= "table" or type(change.edits) ~= "table" or #change.edits > 0 then return true end
  end
  return false
end

---LuaLS's diagnostics of a file as luna's (`publishDiagnostics` params):
---luna's code, `source` luna, the severity of the lint's level; lints at
---"allow" and files under [lint].exclude have none.
---@param params {uri: string, diagnostics: table[], version?: integer}
---@param only_luals? boolean without luna's own (codestyle-check)
---@return table params
function Proxy:diagnostics(params, only_luals)
  local list = {}
  -- A template: its own error, or LuaLS's diagnostics of its code (and no
  -- undefined names when it declares no inputs: they come from its data).
  local template = self:template(params.uri)
  if template and template.error then
    if not only_luals then list[1] = template.error end
    -- One that does not translate: LuaLS was given its line breaks only.
    if not template.spans then return { uri = params.uri, version = params.version, diagnostics = json.array(list) } end
  end
  if not is_excluded(self.ws, params.uri) then
    for _, d in ipairs(type(params.diagnostics) == "table" and params.diagnostics or {}) do
      local entry, level = engine.classify(tostring(d.code), self.ws.levels)
      if template and (not self:in_code(template, d.range)
          or (not template.declared and entry.name == "undefined-global")
          or (template.compiled == false and entry.name == "parse-error")) then
        level = "allow"
      end
      if level ~= "allow" then
        local out = {}
        for k, v in pairs(d) do out[k] = v end
        out.code, out.source, out.severity = entry.code, "luna", SEVERITY[level] or 1
        list[#list + 1] = out
      end
    end
  end
  -- luna's own: codestyle-check (when its level says so).
  local style = self.style[params.uri]
  local level = self.ws.levels["codestyle-check"]
  if style and not only_luals and level and level ~= "allow" and not is_excluded(self.ws, params.uri) then
    local d = {}
    for k, v in pairs(style) do d[k] = v end
    d.severity = SEVERITY[level] or 1
    list[#list + 1] = d
  end
  return { uri = params.uri, version = params.version, diagnostics = json.array(list) }
end

---The diagnostics to publish for `uri` now: LuaLS's last ones (or none)
---with luna's, as a notification.
---@param uri string
---@return table notification
function Proxy:publish(uri)
  return {
    jsonrpc = "2.0",
    method = "textDocument/publishDiagnostics",
    params = self:diagnostics(self.raw[uri] or { uri = uri, diagnostics = {} }),
  }
end

-- Seconds of quiet after a change before codestyle-check runs.
local STYLE_DELAY = 0.5

---A job for codestyle-check of `uri` (L6007, internals/specs/luna-lsp.md):
---half a second after the document's last change, luna fmt on its text;
---the notification to publish when what it says changed, else nil. A
---newer change makes an older job give up. Nil when the lint is at
---allow or the file is not formatted by luna fmt.
---@param uri string
---@return (fun(): table?)?
function Proxy:style_job(uri)
  local level = self.ws.levels["codestyle-check"]
  if not level or level == "allow" or not lsp_format.applies(self.ws, uri) then
    if self.style[uri] then
      self.style[uri] = nil
      return function() return self:publish(uri) end
    end
    return nil
  end
  local turn = (self.turns[uri] or 0) + 1
  self.turns[uri] = turn
  return function()
    require("@std.async").sleep(STYLE_DELAY)
    local text = self.docs:text(uri)
    if self.turns[uri] ~= turn or not text then return nil end
    local formatted = lsp_format.text(self.ws, uri, text)
    if self.turns[uri] ~= turn or self.docs:text(uri) ~= text then return nil end
    local before = self.style[uri]
    self.style[uri] = nil
    if formatted and formatted ~= text then
      local line, at = 0, 1
      while at <= #text and text:sub(at, at) == formatted:sub(at, at) do
        if text:byte(at) == 10 then line = line + 1 end
        at = at + 1
      end
      local entry = codes.get("codestyle-check")
      self.style[uri] = {
        range = { start = { line = line, character = 0 }, ["end"] = { line = line, character = 0 } },
        code = entry.code,
        source = "luna",
        message = t("luna fmt would change this file from this line on"),
      }
    end
    if before == nil and self.style[uri] == nil then return nil end
    return self:publish(uri)
  end
end

-- Capabilities luna does not offer: luna fmt formats whole files.
local DROPPED = { "documentRangeFormattingProvider", "documentOnTypeFormattingProvider" }

-- LSP's error codes: a request that could not be done, one whose
-- document changed before its answer.
local REQUEST_FAILED = -32803
local CONTENT_MODIFIED = -32801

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
  -- Changed meanwhile: an edit of the old text would undo the change.
  if self.docs:text(uri) ~= text then
    response.result = nil
    response.error = { code = CONTENT_MODIFIED, message = t("the document changed while it was formatted") }
    return response
  end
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

-- Whether two ranges are the same.
local function same_range(a, b)
  return type(a) == "table" and type(b) == "table" and type(a.start) == "table" and type(b.start) == "table"
    and a.start.line == b.start.line and a.start.character == b.start.character
    and a["end"].line == b["end"].line and a["end"].character == b["end"].character
end

-- LuaLS's own diagnostic for one luna published (same range and
-- message), or nil (luna's own, like codestyle-check).
function Proxy:original(uri, d)
  local raw = self.raw[uri]
  for _, r in ipairs(raw and raw.diagnostics or {}) do
    if same_range(r.range, d.range) and r.message == d.message then return r end
  end
  return nil
end

---A code action request on its way to LuaLS: the diagnostics of its
---context back as LuaLS published them (it offers its actions by name),
---and luna's quick fixes kept for the response: a luna lint's fix (what
---luna lint --fix writes), when the range still holds the text the lint
---saw.
---@param message table
---@return table message
function Proxy:code_action(message)
  local params = message.params
  local uri = params.textDocument.uri
  local context = type(params.context) == "table" and params.context or {}
  local originals, fixes = {}, {}
  for _, d in ipairs(type(context.diagnostics) == "table" and context.diagnostics or {}) do
    local original = type(d) == "table" and self:original(uri, d)
    if original then
      originals[#originals + 1] = original
      local data = original.data
      -- Lines added above a line (luna doc's annotations), when that line
      -- is still the one the lint saw.
      local line_range = type(data) == "table" and type(data.insert) == "string" and type(data.line) == "number"
        and type(data.text) == "string"
        and { start = { line = data.line, character = 0 }, ["end"] = { line = data.line, character = #data.text } }
      if line_range and self.docs:slice(uri, line_range) == data.text then
        local at = { start = line_range.start, ["end"] = line_range.start }
        fixes[#fixes + 1] = {
          title = t("luna: apply the fix of {name} ({code})", { name = tostring(original.code), code = d.code }),
          kind = "quickfix",
          diagnostics = json.array({ d }),
          isPreferred = true,
          edit = { changes = { [uri] = json.array({ { range = at, newText = data.insert .. "\n" } }) } },
        }
      elseif type(data) == "table" and type(data.fix) == "string" and type(data.text) == "string"
        and self.docs:slice(uri, original.range) == data.text then
        fixes[#fixes + 1] = {
          title = t("luna: apply the fix of {name} ({code})", { name = tostring(original.code), code = d.code }),
          kind = "quickfix",
          diagnostics = json.array({ d }),
          isPreferred = true,
          edit = { changes = { [uri] = json.array({ { range = original.range, newText = data.fix } }) } },
        }
      end
    end
  end
  context.diagnostics = json.array(originals)
  params.context = context
  self.pending[message.id] = { kind = "codeAction", uri = uri, fixes = fixes }
  return message
end

-- Requests of a template answered with nothing whatever their position.
local OUTSIDE_CODE = {
  ["textDocument/semanticTokens/full"] = true,
  ["textDocument/semanticTokens/full/delta"] = true,
  ["textDocument/semanticTokens/range"] = true,
  -- Of the whole chunk: its first line's locals, folds of generated code.
  ["textDocument/documentSymbol"] = true,
  ["textDocument/inlayHint"] = true,
  ["textDocument/codeLens"] = true,
  ["textDocument/foldingRange"] = true,
  ["textDocument/documentColor"] = true,
  ["textDocument/documentLink"] = true,
}

-- Requests whose answers are places, of templates too.
local PLACES = {
  ["textDocument/definition"] = true,
  ["textDocument/declaration"] = true,
  ["textDocument/typeDefinition"] = true,
  ["textDocument/implementation"] = true,
  ["textDocument/references"] = true,
  ["textDocument/documentHighlight"] = true,
}

---The job after a document changed: codestyle-check's for Lua files; for
---a template, publishing its diagnostics again (its own error comes and
---goes with the text, before LuaLS says anything).
---@param uri string
---@return (fun(): table?)?
function Proxy:changed_job(uri)
  if templates.is(uri) then return function() return self:publish(uri) end end
  return self:style_job(uri)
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
    return message, false, self:changed_job(doc.uri)
  elseif method == "textDocument/didChange" and type(params.contentChanges) == "table" then
    self.docs:change(doc.uri, params.contentChanges, doc.version)
    return message, false, self:changed_job(doc.uri)
  elseif method == "textDocument/didClose" then
    self.docs:close(doc.uri)
    self.style[doc.uri], self.turns[doc.uri] = nil, nil
  elseif message.id ~= nil and templates.is(doc.uri) and (OUTSIDE_CODE[method] or type(params.position) == "table") then
    -- A template: the HTML around its tags is no Lua, and semantic tokens
    -- would paint it as Lua.
    local info = self:template(doc.uri)
    if OUTSIDE_CODE[method] or not info or not info.spans
      or not templates.in_code(info, self.docs:offset(info.text, params.position)) then
      return nil, false, function() return { jsonrpc = "2.0", id = message.id, result = json.null } end
    end
    if method == "textDocument/rename" then self.pending[message.id] = { kind = "edit" } end
    if PLACES[method] then self.pending[message.id] = { kind = "places", uri = doc.uri } end
    return message, false
  elseif PLACES[method] and message.id ~= nil then
    self.pending[message.id] = { kind = "places", uri = doc.uri }
  elseif method == "textDocument/codeAction" and message.id ~= nil and type(doc.uri) == "string" then
    return self:code_action(message), true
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
    return self:publish(message.params.uri), true
  end
  if message.method == "workspace/applyEdit" and type(message.params) == "table" then
    self:keep_code(message.params.edit)
    return message, true
  end
  if message.method == nil and message.id ~= nil then
    local kind = self.pending[message.id]
    self.pending[message.id] = nil
    if type(kind) == "table" and kind.kind == "codeAction" then
      -- LuaLS's actions name its diagnostics; the editor knows luna's.
      local all = type(message.result) == "table" and message.result or {}
      local list = {}
      for _, action in ipairs(all) do
        -- One whose edits all fell outside a template's code does nothing.
        local emptied = type(action) == "table" and self:keep_code(action.edit) and not action.command
          and not self:has_edits(action.edit)
        if not emptied then list[#list + 1] = action end
        if type(action) == "table" and type(action.diagnostics) == "table" then
          local converted = self:diagnostics({ uri = kind.uri, diagnostics = action.diagnostics }, true).diagnostics
          action.diagnostics = converted
        end
      end
      for _, fix in ipairs(kind.fixes) do list[#list + 1] = fix end
      if message.error == nil then message.result = json.array(list) end
      return message, true
    end
    if type(kind) == "table" and kind.kind == "places" then
      self.places_of = kind.uri
      message.result = self:keep_places(message.result)
      self.places_of = nil
      return message, true
    end
    if type(kind) == "table" and kind.kind == "edit" then
      self:keep_code(message.result)
      return message, true
    end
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
