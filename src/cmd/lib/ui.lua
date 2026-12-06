-- What luna's commands print about themselves (internals/specs/luna-lint.md):
-- an error with its code in rustc's layout (`error[E0301]: …`, the place
-- and its source line when the message starts with "file:line: ", and
-- `luna --explain`), exit code 1; a warning the same way, going on. An
-- error without a code keeps the old "luna <command>: <message>" line. An
-- unexpected error (a bug) is raised instead, with its traceback.
local color = require("@std.color")
local tty = require("@std.tty")

local ui = {}

local ERROR = color.style({ fg = "red", bold = true })

-- The span on the source line: what a syntax error is near, or the
-- message's last word (the module), when the line has it once; else the
-- whole line.
local function span(file, line, text)
  local word = text:match("near '(.-)'") or text:match(": ([^%s]+)$")
  local source = word and line and require("@std.fs").read(file)
  if not source then return nil end
  local n = 0
  for code_line in (source .. "\n"):gmatch("([^\n]*)\n") do
    n = n + 1
    if n == line then
      local at = code_line:find(word, 1, true)
      if at and not code_line:find(word, at + 1, true) then return at, at + #word - 1 end
      return nil
    end
  end
end

-- A build's live line is wiped before anything else is printed (luna.cmd.build.progress).
local function interrupt()
  local progress = package.loaded["luna.cmd.build.progress"]
  if progress then progress.interrupt() end
end

local function report(level, message, code)
  interrupt()
  local render = require("luna.cmd.diagnostics.render")
  -- (a message may carry text of a dependency or of a program: no terminal control reaches the screen)
  message = require("luna.cmd.build.permissions").text(message)
  local file, line, text = message:match("^([^\n:]+):(%d+): (.*)$")
  text = text or message
  line = tonumber(line)
  -- A message of several lines: the first is the header, the rest a note.
  local header, rest = text:match("^([^\n]*)\n(.*)$")
  local notes = {}
  if rest then notes[#notes + 1] = (rest:gsub("^%s+", "")) end
  notes[#notes + 1] = ("`luna --explain %s`"):format(code)
  local column, end_column = span(file, line, header or text)
  io.stderr:write(render.pretty({
    level = level,
    code = code,
    message = header or text,
    file = file,
    line = line,
    column = column,
    end_column = end_column,
    notes = notes,
  }, { depth = tty.colors(io.stderr) }))
end

---Prints the error (with its code, in rustc's layout) on stderr and exits
---with 1.
---@param command string
---@param message string
---@param code? string E0301…; without one, "luna <command>: <message>"
function ui.fail(command, message, code)
  interrupt()
  if code then
    report("error", message, code)
  else
    message = require("luna.cmd.build.permissions").text(message)
    io.stderr:write(ERROR:render("luna " .. command .. ":", tty.colors(io.stderr)), " ", message, "\n")
  end
  os.exit(1)
end

-- @std.cli's usage errors -> their codes (internals/specs/luna-lint.md).
local USAGE_CODES = {
  unknown_flag = "E0701",
  unknown_command = "E0702",
  missing_argument = "E0703",
  missing_value = "E0704",
  invalid = "E0705",
  conflict = "E0706",
  check = "E0706",
  missing_flag = "E0707",
  unexpected_argument = "E0708",
  config = "E0709",
  missing_command = "E0710",
}

---luna's `report` for @std.cli (cli.app's option): a usage error with its
---code in rustc's layout, where to read the usage as help, and a
---group's help after a missing command.
---@param err std.cli.UsageReport
---@return boolean
function ui.usage(err)
  local render = require("luna.cmd.diagnostics.render")
  local code = USAGE_CODES[err.kind] or "E0705"
  io.stderr:write(render.pretty({
    level = "error",
    code = code,
    message = ("%s: %s"):format(err.command, err.message),
    help = { err.usage },
    notes = { ("`luna --explain %s`"):format(code) },
  }, { depth = tty.colors(io.stderr) }))
  if err.help then io.stderr:write("\n", err.help) end
  return true
end

---Prints a warning (with its code) on stderr and goes on.
---@param message string
---@param code string W0301…
function ui.warn(message, code)
  report("warning", message, code)
end

---Prints an error (with its code) on stderr and goes on: the command ends
---with a failure later (luna fmt's files that do not parse).
---@param message string
---@param code string E0901…
function ui.error(message, code)
  report("error", message, code)
end

return ui
