-- `luna lsp` (docs/specs/luna-lsp.md): a language server on stdin and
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

-- Bytes read from a stream at a time.
local CHUNK = 64 * 1024

-- Writes a message to the editor.
local function to_editor(body)
  fs.stdout:write(rpc.frame(body))
  fs.stdout:flush()
end

local function serve()
  local async = require("@std.async")
  local native = require("luna.cmd.native")
  local home, home_err = luals.home()
  if not home then ui.fail("lsp", home_err, "E0002") end
  local server, err = luals.serve(luals.settings(home))
  if not server then ui.fail("lsp", err, "E0002") end
  local child = server.child
  -- The editor's shutdown, then its exit: the only clean end.
  local shutdown, exited = false, false

  -- The editor's messages to LuaLS.
  local function up()
    local reader = rpc.reader()
    while true do
      async.readable(0)
      local bytes = native.read(0, CHUNK)
      if not bytes or bytes == "" then return end
      local messages = reader:feed(bytes)
      if not messages then return end
      for _, body in ipairs(messages) do
        local message = json.decode(body)
        local method = type(message) == "table" and message.method
        if method == "shutdown" then shutdown = true end
        local ok = child:write(rpc.frame(body))
        if method == "exit" then
          exited = true
          return
        end
        if not ok then return end
      end
    end
  end

  -- LuaLS's messages to the editor.
  local function down()
    local reader = rpc.reader()
    while true do
      local bytes = child:read(CHUNK)
      if not bytes then return end
      local messages = reader:feed(bytes)
      if not messages then return end
      for _, body in ipairs(messages) do to_editor(body) end
    end
  end

  async.race(up, down)
  if not exited then
    -- LuaLS ended first: the editor is told, so it can start the server again.
    if not child:running() then
      to_editor(json.encode({
        jsonrpc = "2.0",
        method = "window/showMessage",
        params = {
          type = 1, message = t("luna lsp: LuaLS stopped; restart the language server") },
      }))
    end
  end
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
    .. "See docs/editors.md for each editor's configuration."))
