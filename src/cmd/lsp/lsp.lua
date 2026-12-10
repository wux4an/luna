-- `luna lsp` (internals/specs/luna-lsp.md): a language server on stdin and
-- stdout. LuaLS does the work with luna's settings; luna sits between it
-- and the editor, one task per direction, and changes the few messages
-- that make it luna's.
local cli = require("@std.cli")
local fs = require("@std.fs")
local json = require("@std.json")
local t = require("luna.cmd.lib.i18n")
local luals = require("luna.cmd.lib.luals")
local ui = require("luna.cmd.lib.ui")
local rpc = require("luna.cmd.lsp.rpc")

-- JSON-RPC's code for a request luna failed on.
local INTERNAL_ERROR = -32603

-- Bytes read from a stream at a time.
local CHUNK = 64 * 1024

-- LUNA_LSP_TRACE=<file>: a line per message where luna lsp moves it, appended to that file (a bug report's evidence,
-- and the tests' when a document gets no diagnostics): seconds since the start, where (`editor>` read from the
-- editor, `>luals` written to LuaLS, `luals>` read from LuaLS, `>editor` written to the editor), the method or the
-- response's id, the document's file name and version, the diagnostics' count; `read` lines count the bytes of each read.
local trace_file = os.getenv("LUNA_LSP_TRACE")
local trace_handle, trace_start

local function trace(where, body)
  if not trace_file then return end
  local clock = require("@std.time").monotonic
  if not trace_handle then
    trace_handle = io.open(trace_file, "a")
    trace_start = clock()
    if not trace_handle then
      trace_file = nil
      return
    end
  end
  local line = { ("%8.3f %s"):format(clock() - trace_start, where) }
  local message = type(body) == "string" and body:sub(1, 1) == "{" and json.decode(body) or nil
  if type(message) == "table" then
    local params = type(message.params) == "table" and message.params or {}
    local doc = type(params.textDocument) == "table" and params.textDocument or {}
    line[#line + 1] = tostring(message.method or ("response " .. tostring(message.id)))
    if message.method and message.id ~= nil then line[#line + 1] = "id " .. tostring(message.id) end
    local uri = params.uri or doc.uri
    if type(uri) == "string" then line[#line + 1] = uri:match("[^/]*$") end
    local version = params.version or doc.version
    if version ~= nil then line[#line + 1] = "v" .. tostring(version) end
    if type(params.diagnostics) == "table" then line[#line + 1] = "#" .. #params.diagnostics end
  elseif body ~= nil then
    line[#line + 1] = tostring(body)
  end
  trace_handle:write(table.concat(line, " "), "\n")
  trace_handle:flush()
end

-- Writes a message to the editor.
local function to_editor(body)
  fs.stdout:write(rpc.frame(body))
  fs.stdout:flush()
  trace(">editor", body)
end

-- A notification for the editor: a message to show (1 error, 2 warning).
local function show(kind, message)
  to_editor(rpc.encode({ jsonrpc = "2.0", method = "window/showMessage", params = { type = kind, message = message } }))
end

local function serve()
  local async = require("@std.async")
  local native = require("luna.cmd.native")
  local proxy = require("luna.cmd.lsp.proxy")
  local workspace = require("luna.cmd.lsp.workspace")
  local home, home_err = luals.home()
  if not home then ui.fail("lsp", home_err, "E0002") end
  local reader = rpc.reader()
  -- The editor's shutdown, then its exit: the only clean end.
  local shutdown, exited = false, false

  -- The editor's next messages (bodies), waiting for them; nil at the end
  -- of its input or when it is not JSON-RPC.
  local function next_messages()
    while true do
      local debug_lsp = os.getenv("LUNA_DEBUG_LUALS")
      local ready, ready_err = async.readable(0)
      if debug_lsp then io.stderr:write("luna lsp: readable: ", tostring(ready), " ", tostring(ready_err), "\n") end
      local bytes, read_err = native.read(0, CHUNK)
      trace("editor read", bytes and #bytes or ("nil " .. tostring(read_err)))
      if debug_lsp then io.stderr:write("luna lsp: read: ", bytes and #bytes or "nil", " ", tostring(read_err), "\n") end
      if not bytes or bytes == "" then return nil end
      local messages = reader:feed(bytes)
      if debug_lsp then io.stderr:write("luna lsp: messages: ", tostring(messages and #messages), "\n") end
      if not messages then return nil end
      if #messages > 0 then return messages end
    end
  end

  -- LuaLS starts with the settings of the editor's folder, which the
  -- first request (initialize) names; what comes before it waits.
  local early, initialize = {}, nil
  while not initialize do
    local messages = next_messages()
    if not messages then
      io.stderr:write("luna lsp: the editor's input ended before initialize\n")
      os.exit(1)
    end
    for _, body in ipairs(messages) do
      local message = json.decode(body)
      if type(message) == "table" and message.method == "initialize" then initialize = message end
      early[#early + 1] = { body = body, message = message }
    end
  end
  local ws, ws_err, ws_code = workspace.load(workspace.folder(initialize.params))
  -- What was last said about Luna.toml: the same error is said once.
  local shown
  if ws_err then
    shown = t("luna lsp: Luna.toml: {message} ({code})", { message = ws_err, code = ws_code })
    show(1, shown)
  end
  local server, err = luals.serve(luals.settings(home, ws.options), { locale = ws.options.locale })
  if not server then ui.fail("lsp", err, "E0002") end
  local child = server.child
  local through = proxy.new(ws)

  -- luna's own work for the editor (formatting, codestyle-check), in a
  -- task of its own: its answer, if any, goes to the editor.
  -- A job that fails (luna's bug) answers its request with the error.
  local function run_job(job, id)
    async.spawn(function()
      local ok, answer = pcall(job)
      if not ok then
        if id == nil then return io.stderr:write("luna lsp: ", tostring(answer), "\n") end
        answer = { jsonrpc = "2.0", id = id, error = { code = INTERNAL_ERROR, message = tostring(answer) } }
      end
      if answer then to_editor(rpc.encode(answer)) end
    end)
  end

  -- An editor's message to LuaLS; false when LuaLS cannot take it or the
  -- editor said exit.
  local function pass_up(body, message)
    trace("editor>", body)
    if type(message) ~= "table" then return child:write(rpc.frame(body)) ~= nil end
    if message.method == "shutdown" then shutdown = true end
    -- A message luna cannot read (a field missing, of another type) goes
    -- on as it came: LuaLS answers it.
    local ok_proxy, out, changed, job = pcall(through.editor, through, message)
    if not ok_proxy then
      io.stderr:write("luna lsp: ", tostring(out), "\n")
      out, changed, job = message, false, nil
    end
    if job then run_job(job, message.method and message.id) end
    local ok = true
    if out then
      local up_body = changed and rpc.encode(out) or body
      ok = child:write(rpc.frame(up_body)) ~= nil
      trace(ok and ">luals" or ">luals failed", up_body)
    end
    if message.method == "exit" then
      exited = true
      return false
    end
    return ok
  end

  local function up()
    for _, m in ipairs(early) do
      if not pass_up(m.body, m.message) then return end
    end
    while true do
      local messages = next_messages()
      if not messages then return end
      for _, body in ipairs(messages) do
        if not pass_up(body, json.decode(body)) then return end
      end
    end
  end

  -- LuaLS's messages to the editor.
  local function down()
    local from = rpc.reader()
    while true do
      local bytes, read_err, read_code = child:read(CHUNK)
      trace("luals read", bytes and #bytes or ("nil " .. tostring(read_code)))
      if not bytes then
        io.stderr:write("luna lsp: LuaLS's output: ", tostring(read_err), " ", tostring(read_code), "\n")
        return
      end
      local messages = from:feed(bytes)
      if not messages then return end
      for _, body in ipairs(messages) do
        trace("luals>", body)
        local message = json.decode(body)
        if type(message) ~= "table" then
          to_editor(body)
        else
          local ok_proxy, out, changed = pcall(through.server, through, message)
          if not ok_proxy then
            io.stderr:write("luna lsp: ", tostring(out), "\n")
            out, changed = message, false
          end
          if out then to_editor(changed and rpc.encode(out) or body) end
        end
      end
    end
  end

  -- Luna.toml: a change reloads the project, gives LuaLS its settings (it
  -- reloads the file itself) and republishes with the new levels. A file
  -- that does not load is said once and the last good one stays.
  local function watch()
    local watcher = fs.watch((ws.root or ws.folder) .. "/" .. require("luna.cmd.lib.config").FILE)
    if not watcher then return async.event():wait() end
    while true do
      local events = watcher:wait()
      if events and #events > 0 then
        local new, err, code = workspace.load(ws.folder)
        if err then
          local text = t("luna lsp: Luna.toml: {message} ({code})", { message = err, code = code })
          if text ~= shown then show(1, text) end
          shown = text
        else
          shown = nil
          ws, through.ws = new, new
          fs.write(server.config, json.encode(luals.settings(home, new.options)))
          for uri in pairs(through.raw) do to_editor(rpc.encode(through:publish(uri))) end
          -- codestyle-check may have been turned on or off.
          for uri in pairs(through.docs.open_docs) do
            local ok_job, job = pcall(through.style_job, through, uri)
            if ok_job and job then run_job(job) end
          end
        end
      end
    end
  end

  -- TERM, INT and HUP end it as an exit does, LuaLS and its files with it.
  local function signal(name) return function() async.signal(name) end end
  -- Which of them ended first, for the editor's log: a server that ends with no exit is the editor's question.
  local first
  local function named(name, fn)
    return function(...)
      local result = fn(...)
      first = first or name
      return result
    end
  end
  local ok, race_err = pcall(async.race, named("the editor's input", up), named("LuaLS's output", down),
    named("the Luna.toml watcher", watch), named("TERM", signal("TERM")), named("INT", signal("INT")),
    named("HUP", signal("HUP")))
  if not ok then io.stderr:write("luna lsp: ", tostring(race_err), "\n") end
  if not exited then
    -- (LuaLS's output closes a moment before the process is reaped: give it that moment)
    local gone = first == "LuaLS's output" and child:wait(1)
    io.stderr:write("luna lsp: ended with no exit: ", tostring(first), " ended first; LuaLS ",
      gone and ("had stopped with " .. tostring(gone.code or gone.signal)) or
      (child:running() and "runs" or "had stopped"),
      "\n")
  end
  -- LuaLS ended first: the editor is told, so it can start the server again.
  if not exited and not child:running() then show(1, t("luna lsp: LuaLS stopped; restart the language server")) end
  child:close_stdin()
  if not child:wait(2) then
    child:kill("KILL")
    child:wait()
  end
  fs.remove(server.dir, { recursive = true })
  os.exit((exited and shutdown) and 0 or 1)
end

return cli.command("lsp", t("Serve editors: LuaLS with luna's lints and style"), {
    stdio = cli.flag("--stdio", t("talk over stdin and stdout (the default; editors' clients add it)")),
  }, function()
    serve()
  end):example("luna lsp", t("started by the editor, which talks to it over stdin and stdout"))
  :epilog(t("Diagnostics are luna lint's (codes, levels, Luna.toml's [lint]) and formatting is luna fmt's. "
    .. "See docs/start/editors.md for each editor's configuration."))
