-- The REPL's loops (internals/specs/luna-repl.md): entries from a pipe, line by line, and, on a terminal,
-- from the line editor.
local tty = require("@std.tty")
local t = require("luna.cmd.lib.i18n")
local ui = require("luna.cmd.lib.ui")
local commands = require("luna.cmd.repl.commands")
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
  local ctx = { session = box, out = io.stdout, terminal = false }
  local function prompt()
    if prompts then
      io.stdout:write(#buffer > 0 and "… " or "> ")
      io.stdout:flush()
    end
  end
  prompt()
  local first = true
  for line in input:lines() do
    local name, argument
    -- A `#!` first line is skipped, as `luna -` skips it (a script piped in keeps its shebang).
    local shebang = first and line:sub(1, 2) == "#!"
    first = false
    if #buffer == 0 and not shebang then name, argument = commands.parse(line) end
    if shebang then
      -- nothing
    elseif name then
      local result = commands.run(ctx, name, argument)
      if result == "quit" then break end
      status = result
      box:pump()
      io.stdout:flush()
    elseif #buffer > 0 or not line:find("^%s*$") then
      buffer[#buffer + 1] = line
      local text = table.concat(buffer, "\n")
      if complete.check(text) ~= "incomplete" then
        buffer = {}
        status = box:submit(text)
        box:pump()
        io.stdout:flush() -- what an entry printed is out before the next line is read (a pipe buffers)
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

-- Runs what the person asked for: an entry, or a command (`:load` runs code in the box, `:doc` is luna's own
-- code). Ctrl-C while it runs stops it: the terminal is in its normal mode here, so the key is a SIGINT, and
-- its handler runs on the box's ticks (`box:interrupt()`), or, for luna's own code (`host`), raises in the
-- main thread. A code stuck in one C function never reaches a tick: there a second Ctrl-C within a second,
-- while the first one's handler has not run, ends the REPL with 130 from the signal's C handler
-- (@std.signal's core, `escalate`).
local INTERRUPTED = {}

local function guarded(box, fn, host)
  local signal = require("@std.signal")
  local core = require("@std.signal.native")
  core.escalate("INT", 1, 130)
  local previous = signal.on("INT", function()
    core.settle()
    if host then error(INTERRUPTED, 0) end
    box.box:interrupt()
  end)
  local ok, status = pcall(fn)
  signal.restore("INT", previous)
  core.escalate("INT")
  if not ok then
    if status ~= INTERRUPTED then error(status, 0) end
    io.stderr:write(t("interrupted"), "\n")
    status = "interrupted"
  end
  return status
end

local function run_entry(box, text)
  local status = guarded(box, function() return box:submit(text) end)
  -- What the code wrote without ending its line: the prompt starts a new one.
  local seen = box.api.status()
  if seen.printed and seen.last ~= "\n" then io.stdout:write("\n") end
  box:pump()
  return status
end

---The REPL on a terminal: the line editor, one entry at a time. Returns the exit status.
---@param box table a session
---@param opts? {quiet?: boolean} no welcome and no goodbye
---@return integer status
function loop.terminal(box, opts)
  local editor = require("luna.cmd.repl.editor")
  local native = require("luna.cmd.native")
  local entries = loop.history()
  local banner = require("luna.cmd.repl.banner")
  local depth = tty.colors(io.stdout)
  opts = opts or {}
  if not opts.quiet then
    io.stdout:write(banner.welcome({ version = native.build.base, columns = tty.size(io.stdout) or 80, depth = depth }))
  end
  local failed = false
  local ctx = { session = box, out = io.stdout, terminal = true }
  while true do
    local text = editor.read({ session = box, history = entries:entries() })
    if text == nil then break end
    if text ~= "" then
      entries:add(text)
      local name, argument = commands.parse(text)
      if name then
        local result = guarded(box, function() return commands.run(ctx, name, argument) end, name == "doc")
        if result == "quit" then break end
        failed = result == "error"
        box:pump()
      else
        failed = run_entry(box, text) == "error"
      end
    end
  end
  if not opts.quiet then io.stdout:write(banner.goodbye({ depth = depth, failed = failed })) end
  return 0
end

---`luna repl`: the REPL. Returns the exit status.
---@return integer status
function loop.run(opts)
  opts = opts or {}
  local info = require("luna.cmd.repl.project").open()
  if #info.natives > 0 then
    ui.warn(t("the native modules of build.lua cannot be required in the REPL ({names}): luna loads no shared object",
      { names = table.concat(info.natives, ", ") }), "W1302")
  end
  local box, message = session.new({ info = info, modules = info.modules, timeout = opts.timeout })
  if not box then ui.fail("repl", message, "E0001") end
  local status
  if tty.is_terminal(io.stdin) and tty.is_terminal(io.stdout) then
    if info.root then box.docs:start("project") end
    status = loop.terminal(box, opts)
  else
    box.blocking = true
    status = loop.pipe(box, io.stdin, tty.is_terminal(io.stdout))
  end
  box:close()
  return status
end

return loop
