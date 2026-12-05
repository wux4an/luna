-- The REPL's loops (internals/specs/luna-repl.md): entries from a pipe, line by line, and, on a terminal,
-- from the line editor.
local tty = require("@std.tty")
local t = require("luna.cmd.lib.i18n")
local ui = require("luna.cmd.lib.ui")
local complete = require("luna.cmd.repl.complete")
local history = require("luna.cmd.repl.history")
local session = require("luna.cmd.repl.session")

local loop = {}

---Runs the entries of `input` (a file with `lines`) in `box`: an entry ends as soon as it is complete.
---Blank lines inside an open entry are part of it (nobody is typing to end it). Prompts are written only when
---`prompts` is true. Returns the status: 0, or 1 when the last entry failed.
---@param box table a session
---@param input file*
---@param prompts boolean
---@return integer status
function loop.pipe(box, input, prompts)
  local buffer, status = {}, "ok"
  local function prompt()
    if prompts then
      io.stdout:write(#buffer > 0 and "… " or "> ")
      io.stdout:flush()
    end
  end
  prompt()
  for line in input:lines() do
    if #buffer > 0 or not line:find("^%s*$") then
      buffer[#buffer + 1] = line
      local text = table.concat(buffer, "\n")
      if complete.check(text) ~= "incomplete" then
        buffer = {}
        status = box:submit(text)
        box:pump()
      end
    end
    prompt()
  end
  if #buffer > 0 then status = box:submit(table.concat(buffer, "\n")) end
  box:pump()
  return status == "ok" and 0 or 1
end

---The history of this user: its file, and a warning (W1301, once) when it cannot be written.
---@return table history
function loop.history()
  return history.open({
    path = history.path(),
    warn = function(message)
      ui.warn(t("cannot write the history: this session's entries are lost ({error})", { error = message }),
        "W1301")
    end,
  })
end

-- Runs an entry that the person asked for. Ctrl-C while it runs stops it (`box:interrupt()`: the terminal is
-- in its normal mode here, so the key is a SIGINT); a second one within a second, when the first did not
-- stop it, ends the REPL (130, as an interrupted program).
local function run_entry(box, text)
  local signal = require("@std.signal")
  local time = require("@std.time")
  local first
  local previous = signal.on("INT", function()
    local now = time.monotonic()
    if first and now - first < 1 then
      io.stderr:write("\n")
      os.exit(130)
    end
    first = now
    box.box:interrupt()
  end)
  local status = box:submit(text)
  signal.restore("INT", previous)
  -- What the code wrote without ending its line: the prompt starts a new one.
  local seen = box.api.status()
  if seen.printed and seen.last ~= "\n" then io.stdout:write("\n") end
  box:pump()
  return status
end

-- The commands of the terminal: `:quit`, `:help`, `:clear`. Returns "quit" to end the REPL.
local function command(name)
  if name == "quit" then return "quit" end
  if name == "clear" then
    io.stdout:write("\27[H\27[2J")
  elseif name == "help" then
    io.stdout:write(t("keys: arrows, Ctrl-A/E and Alt-B/F move; Ctrl-W/U/K cut, Ctrl-Y pastes\n"
      .. "      Alt-Enter adds a line; Ctrl-L clears the screen\n"
      .. "      Up/Down walk the history by what is typed; Ctrl-R searches it\n"
      .. "      Ctrl-C clears the input or stops what runs; Ctrl-D on an empty input quits\n"
      .. "commands: :help  :clear  :quit"), "\n")
  else
    return nil
  end
  return "done"
end

---The REPL on a terminal: the line editor, one entry at a time. Returns the exit status.
---@param box table a session
---@return integer status
function loop.terminal(box)
  local editor = require("luna.cmd.repl.editor")
  local native = require("luna.cmd.native")
  local entries = loop.history()
  io.stdout:write(t("luna {version} · Lua 5.1 · :help for help", { version = native.version }), "\n")
  while true do
    local text = editor.read({ session = box, history = entries:entries() })
    if text == nil then break end
    if text ~= "" then
      entries:add(text)
      local named = command(text:match("^:(%a+)%s*$") or "")
      if named == "quit" then break end
      if not named then run_entry(box, text) end
    end
  end
  return 0
end

---`luna repl`: the REPL. Returns the exit status.
---@return integer status
function loop.run()
  local box, message = session.new()
  if not box then ui.fail("repl", message, "E0001") end
  local status
  if tty.is_terminal(io.stdin) and tty.is_terminal(io.stdout) then
    status = loop.terminal(box)
  else
    status = loop.pipe(box, io.stdin, tty.is_terminal(io.stdout))
  end
  box:close()
  return status
end

return loop
