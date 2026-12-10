-- An LSP client for the tests of tests/lsp/: runs `luna lsp` with pipes and
-- speaks JSON-RPC to it, with a deadline on every wait, so a missing
-- message fails with what did arrive instead of hanging. Requests of the
-- server (configuration, progress, registrations) are answered as an
-- editor would; notifications are kept in order for `wait`.
local env = require("@std.env")
local fs = require("@std.fs")
local json = require("@std.json")
local process = require("@std.process")
local time = require("@std.time")

local client = {}
client.LUNA = os.getenv("LUNA") or assert(env.executable())

local Client = {}
Client.__index = Client

-- Writes `files` ({path = text}) under a new temporary directory and runs
-- fn(dir); the directory is removed afterwards.
function client.project(files, fn)
  local dir = assert(fs.realpath(assert(fs.temp_dir())))
  for name, text in pairs(files) do assert(fs.write(dir .. "/" .. name, text, { parents = true })) end
  local ok, err = pcall(fn, dir)
  fs.remove(dir, { recursive = true })
  if not ok then error(err, 0) end
end

function client.uri(path)
  -- (Windows: `C:/a/b` is `file:///c%3A/a/b`, as editors write it)
  local drive, tail = path:match("^(%a):(/.*)$")
  if drive then path = "/" .. drive:lower() .. ":" .. tail end
  return "file://" .. path:gsub("[^%w/%-%._~]", function(c) return ("%%%02X"):format(c:byte()) end)
end

-- Starts `luna lsp` in `dir` with a cache of its own (`cache`).
function client.start(dir, cache)
  local child = assert(process.spawn({ client.LUNA, "lsp" }, {
    cwd = dir,
    -- (LuaLS's log at debug level, or the level LUNA_LUALS_LOG names: a failure shows what LuaLS did, its file
    -- events and what it published)
    env = {
      LUNA_CACHE_DIR = cache,
      LUNA_LUALS_LOG = os.getenv("LUNA_LUALS_LOG") or "debug",
      LUNA_LSP_TRACE = cache .. "/lsp-trace.log",
    },
    clear_env = true,
    stdin = "pipe",
    stdout = "pipe",
    stderr = "capture", -- (what luna lsp says when it ends on its own comes with a failure's message)
  }))
  return setmetatable({
    child = child,
    dir = dir,
    cache = cache,
    buffer = "",
    next_id = 0,
    responses = {},
    notifications = {},
    server_requests = {},
    seen_diagnostics = {},
    started = time.monotonic(),
    history = {},
  }, Client)
end

-- Sends a message. `quiet` is for the answer to a request of the server: once `exit` was sent, the server may be
-- gone (it ends with 0 when it has read `exit`, whatever LuaLS still asks), and an editor that cannot write to a
-- server that has ended drops the answer.
function Client:send(message, quiet)
  message.jsonrpc = "2.0"
  self:record(">", message)
  local body = json.encode(message)
  local ok, message, code = self.child:write("Content-Length: " .. #body .. "\r\n\r\n" .. body)
  if not ok then
    if quiet and self.exit_sent then return end
    -- (the server is gone: how it ended is what the test needs, since luna lsp says nothing when it dies at once)
    local result = self.child:wait(5)
    -- (and what it had written: a server that ends at once with code 0 may have said why on stdout)
    local said = self.child:read(400, 0.2)
    error(("%s (%s): the server %s%s%s"):format(tostring(message), tostring(code),
      result and ("ended with code %s, signal %s, after %.1f s"):format(tostring(result.code), tostring(result.signal),
        result.duration) or "is still running",
      said and said ~= "" and (", having written %q"):format(said) or ", having written nothing",
      result and result.stderr ~= "" and (", its stderr being %q"):format(result.stderr) or ""), 0)
  end
end

-- Reads one message within `left` seconds: the decoded message, or nil
-- (time is up, or the server ended).
function Client:read_one(left)
  while true do
    local stop = self.buffer:find("\r\n\r\n", 1, true)
    if stop then
      local n = tonumber(self.buffer:sub(1, stop):match("Content%-Length: (%d+)"))
      if #self.buffer >= stop + 3 + n then
        local body = self.buffer:sub(stop + 4, stop + 3 + n)
        self.buffer = self.buffer:sub(stop + 4 + n)
        local message = assert(json.decode(body))
        -- The bytes too, for checks of the encoding ([] and not {}).
        if type(message) == "table" and message.method then message.body = body end
        self:record("<", message)
        return message
      end
    end
    if left <= 0 then return nil end
    local started = time.monotonic()
    local chunk, _, code = self.child:read(nil, left)
    if not chunk then
      if code ~= "timeout" then self.ended = true end
      return nil
    end
    self.buffer = self.buffer .. chunk
    left = left - (time.monotonic() - started)
  end
end

-- Takes in one message: a response is kept by id, a server's request is
-- answered, a notification is queued.
function Client:take(message)
  if message.method and message.id ~= nil then
    self.server_requests[#self.server_requests + 1] = message.method
    local result = json.null
    if message.method == "workspace/configuration" then
      result = {}
      for i = 1, #(message.params.items or {}) do result[i] = json.null end
    end
    self:send({ id = message.id, result = result }, true)
  elseif message.method then
    if message.method == "textDocument/publishDiagnostics" then
      local seen = self.seen_diagnostics[message.params.uri] or {}
      seen[#seen + 1] = message.params.diagnostics
      self.seen_diagnostics[message.params.uri] = seen
    end
    self.notifications[#self.notifications + 1] = message
  else
    self.responses[message.id] = message
  end
end

-- One line of the conversation, for a failure's message: seconds since the start, `>` to the server or `<` from it,
-- the method (or the id of a response), and for documents their uri's file, version and diagnostics' codes.
function Client:record(way, message)
  if type(message) ~= "table" then return end
  local params = type(message.params) == "table" and message.params or {}
  -- (a progress's reports are many and say nothing here: its begin and end are kept)
  if type(params.value) == "table" and params.value.kind == "report" then return end
  local doc = type(params.textDocument) == "table" and params.textDocument or {}
  local uri = params.uri or doc.uri
  local parts = { ("%7.2f %s %s"):format(time.monotonic() - self.started, way,
    message.method or ("response " .. tostring(message.id))) }
  if message.method and message.id ~= nil then parts[#parts + 1] = "id " .. tostring(message.id) end
  if type(uri) == "string" then parts[#parts + 1] = uri:match("[^/]*$") end
  local version = params.version or doc.version
  if version ~= nil then parts[#parts + 1] = "v" .. tostring(version) end
  if type(params.diagnostics) == "table" then
    local codes = {}
    for _, d in ipairs(params.diagnostics) do codes[#codes + 1] = tostring(type(d) == "table" and d.code) end
    parts[#parts + 1] = "[" .. table.concat(codes, " ") .. "]"
  end
  if type(params.value) == "table" and params.value.kind then
    parts[#parts + 1] = tostring(params.value.kind) .. " " .. tostring(params.value.title or params.value.message or "")
  end
  self.history[#self.history + 1] = table.concat(parts, " ")
end

-- What LuaLS's own logs say (`<cache>/luals/run-*/`, where luna lsp puts them): `service.log` until the editor names
-- its folder, then a log per workspace (`file_<path>.log`), which says what LuaLS did with the documents (at debug
-- level, which the client asks for: file events, publishes). The end of each; "" when there is none.
function Client:luals_log()
  local base = self.cache and (self.cache .. "/luals")
  local runs = base and fs.list(base)
  if not runs then return "" end
  local log = ""
  for _, entry in ipairs(runs) do
    local name = type(entry) == "table" and entry.name or entry
    if tostring(name):find("^run%-") then
      local dir = base .. "/" .. name
      local files = fs.list(dir) or {}
      table.sort(files, function(a, b) return tostring(a) > tostring(b) end) -- (service.log first)
      for _, file in ipairs(files) do
        file = type(file) == "table" and file.name or file
        if tostring(file):find("%.log$") then
          local text = fs.read(dir .. "/" .. file) or ""
          log = log .. ("== %s (%d bytes)\n%s\n"):format(file, #text, text:sub(-20000))
        end
      end
    end
  end
  return log
end

-- Why a read found nothing: time is up, or the server ended (how: its code and what it wrote to stderr).
function Client:why()
  if not self.ended then
    local log = self:luals_log()
    local said = ("time is up; the messages, in seconds since the server started:\n%s"):format(
      table.concat(self.history, "\n"))
    local traced = self.cache and fs.read(self.cache .. "/lsp-trace.log")
    if traced then
      -- (without progress and the byte counts of reads: the messages about documents are what is looked for)
      local kept = {}
      for line in traced:gmatch("[^\n]+") do
        if not line:find("$/progress", 1, true) and not line:find(" read ", 1, true) then kept[#kept + 1] = line end
      end
      said = ("%s\nluna lsp's trace (LUNA_LSP_TRACE):\n%s"):format(said, table.concat(kept, "\n"):sub(-8000))
    end
    return log ~= "" and ("%s\nthe end of LuaLS's logs:\n%s"):format(said, log) or said
  end
  local result = self.child:wait(5)
  if not result then return "the server ended" end
  return ("the server ended with code %s, signal %s, after %.1f s, its stderr being %q"):format(tostring(result.code),
    tostring(result.signal), result.duration, result.stderr)
end

-- Waits for the response to request `id`.
function Client:response(id, timeout)
  local deadline = time.monotonic() + (timeout or 60)
  while not self.responses[id] do
    local message = self:read_one(deadline - time.monotonic())
    if not message then
      error(("no response to request %s (%s)"):format(id, self:why()), 2)
    end
    self:take(message)
  end
  local response = self.responses[id]
  self.responses[id] = nil
  return response
end

function Client:request(method, params, timeout)
  self.next_id = self.next_id + 1
  local id = self.next_id
  self:send({ id = id, method = method, params = params or json.null })
  return self:response(id, timeout)
end

-- A request about a position, sent again while LuaLS is still loading
-- the workspace (it answers "Workspace loading" or nothing meanwhile).
function Client:ask(method, uri, line, character, extra, timeout)
  local deadline = time.monotonic() + (timeout or 60)
  while true do
    local params = { textDocument = { uri = uri }, position = { line = line, character = character } }
    for k, v in pairs(extra or {}) do params[k] = v end
    local response = self:request(method, params, deadline - time.monotonic())
    local text = json.encode(response.result or json.null)
    if response.error or (text ~= "null" and not text:find("Workspace loading", 1, true)) then return response end
    if time.monotonic() > deadline then return response end
    time.sleep(0.2)
  end
end

function Client:notify(method, params)
  if method == "exit" then self.exit_sent = true end
  self:send({ method = method, params = params or json.null })
end

-- Waits for a notification for which `match(message)` is true (queued ones
-- first, which are consumed up to it). Returns it.
function Client:wait(match, timeout, what)
  local deadline = time.monotonic() + (timeout or 60)
  while true do
    while #self.notifications > 0 do
      local message = table.remove(self.notifications, 1)
      if match(message) then return message end
    end
    local message = self:read_one(deadline - time.monotonic())
    if not message then
      error(("no %s (%s)"):format(what or "notification", self:why()), 2)
    end
    self:take(message)
  end
end

-- Waits for the diagnostics of `uri` for which `match(list)` is true.
function Client:diagnostics(uri, match, timeout)
  local last
  local ok, err = pcall(function()
    self:wait(function(m)
      if m.method ~= "textDocument/publishDiagnostics" or m.params.uri ~= uri then return false end
      last = m.params.diagnostics
      self.last_diagnostics_body = m.body
      return match == nil or match(last)
    end, timeout, "diagnostics for " .. uri)
  end)
  if not ok then error(err .. "; the last ones were " .. json.encode(last or {}), 2) end
  return last
end

-- initialize + initialized, with the editor's capabilities a common
-- editor has.
function Client:initialize(timeout)
  return self:finish_initialize(self:start_initialize(), timeout)
end

-- Sends the initialize request: its id (so several servers can be started at the same moment).
function Client:start_initialize()
  self.next_id = self.next_id + 1
  self:send({
    id = self.next_id,
    method = "initialize",
    params = {
      processId = json.null,
      rootUri = client.uri(self.dir),
      workspaceFolders = { { uri = client.uri(self.dir), name = "test" } },
      capabilities = {
        workspace = { configuration = true, workspaceFolders = true, didChangeWatchedFiles = { dynamicRegistration = true } },
        window = { workDoneProgress = true },
        textDocument = {
          hover = { contentFormat = { "markdown", "plaintext" } },
          publishDiagnostics = { relatedInformation = true },
          synchronization = { didSave = true },
        },
      },
    },
  })
  return self.next_id
end

function Client:finish_initialize(id, timeout)
  local response = self:response(id, timeout)
  self:notify("initialized", {})
  return response
end

function Client:open(path, text, language)
  local uri = client.uri(self.dir .. "/" .. path)
  self:notify("textDocument/didOpen", {
    textDocument = { uri = uri, languageId = language or "lua", version = 1, text = text or assert(fs.read(self.dir .. "/" .. path)) },
  })
  return uri
end

-- shutdown, exit, and the server's exit code (nil if it is still running
-- after `timeout`).
function Client:stop(timeout)
  self:request("shutdown", nil, timeout)
  self:notify("exit")
  return self:finish(timeout)
end

function Client:finish(timeout)
  -- An editor keeps reading: a server whose output nobody reads would
  -- block on a full pipe.
  local deadline = time.monotonic() + (timeout or 10)
  while not self.ended and time.monotonic() < deadline do
    local message = self:read_one(deadline - time.monotonic())
    if message then self:take(message) end
  end
  local result = self.child:wait(math.max(deadline - time.monotonic(), 0.5))
  if not result then
    self.child:kill("KILL")
    self.child:wait()
    return nil
  end
  return result.code
end

-- The processes whose command line mentions `text` (LuaLS started with a
-- cache directory names it): /proc on Linux, ps on macOS, PowerShell on Windows.
function client.processes(text)
  local found = {}
  if env.os == "linux" then
    for _, name in ipairs(fs.list("/proc") or {}) do
      if name:match("^%d+$") then
        local cmdline = fs.read("/proc/" .. name .. "/cmdline")
        if cmdline and cmdline:find(text, 1, true) then found[#found + 1] = tonumber(name) end
      end
    end
    return found
  end
  local cmd, pattern
  if env.os == "windows" then
    local root = os.getenv("SYSTEMROOT") or "C:/Windows"
    cmd = { root .. "/System32/WindowsPowerShell/v1.0/powershell.exe", "-NoProfile", "-NonInteractive", "-Command",
      "Get-CimInstance Win32_Process | ForEach-Object { \"$($_.ProcessId)`t$($_.CommandLine)\" }" }
    pattern = "^(%d+)\t(.*)$"
  else
    cmd = { "/bin/ps", "-axww", "-o", "pid=,command=" }
    pattern = "^%s*(%d+)%s+(.*)$"
  end
  -- (PowerShell's first query of the system's processes is slow on a busy runner: it is given three minutes, and a
  -- second try when the first ran out of time)
  local result
  for _ = 1, 2 do
    result = process.run(cmd, { clear_env = true, env = { SYSTEMROOT = os.getenv("SYSTEMROOT") }, timeout = 180 })
    if not (result and result.timed_out) then break end
  end
  if not result or result.code ~= 0 then
    error(("cannot list the processes: %s (exit %s, timed out: %s, %.1f s)\n%s%s"):format(
      tostring(result and result.stderr), tostring(result and result.code), tostring(result and result.timed_out),
      result and result.duration or 0, tostring(result and result.stdout):sub(1, 300),
      tostring(result and result.signal or "")))
  end
  -- (a command line spells a path as it was given: either slash)
  local function plain(value) return (value:gsub("\\", "/"):lower()) end
  local wanted = plain(text)
  for line in result.stdout:gmatch("[^\r\n]+") do
    local pid, command = line:match(pattern)
    if pid and plain(command):find(wanted, 1, true) then
      found[#found + 1] = tonumber(pid)
    end
  end
  return found
end

return client
