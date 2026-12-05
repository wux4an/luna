-- The REPL's loops (internals/specs/luna-repl.md): entries from a pipe, line by line, and, on a terminal,
-- from the line editor.
local tty = require("@std.tty")
local ui = require("luna.cmd.lib.ui")
local complete = require("luna.cmd.repl.complete")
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

---`luna repl`: the REPL. Returns the exit status.
---@return integer status
function loop.run()
  local box, message, code = session.new()
  if not box then ui.fail("repl", message, "E0001") end
  local status = loop.pipe(box, io.stdin, tty.is_terminal(io.stdout))
  box:close()
  return status
end

return loop
