-- Drives `luna repl` on a pseudo-terminal for the tests (tests/repl/pty_test.lua): the program runs behind
-- tests/repl/pty_session.c, its output feeds a Screen, and every wait has a deadline, so a missing redraw fails
-- with the screen as it was instead of hanging.
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local time = require("@std.time")
local Screen = require("screen")

local pty = {}
pty.LUNA = os.getenv("LUNA") or assert(env.executable())

local helper_path
-- The helper, compiled once with luna's own compiler.
function pty.helper()
  if helper_path then return helper_path end
  local dir = assert(fs.temp_dir())
  helper_path = dir .. "/pty_session"
  assert(process.run({ pty.LUNA, "cc", "-O2", "-o", helper_path, "tests/repl/pty_session.c" }))
  return helper_path
end

local Session = {}
Session.__index = Session

---Starts `luna <args>` (default `repl`) on a terminal of `cols` x `rows`. `opts.vars` are more variables
---for it; the environment is otherwise empty but for TERM, a state directory and the test cache.
function pty.start(opts)
  opts = opts or {}
  local cols, rows = opts.cols or 80, opts.rows or 24
  local home = opts.home or assert(fs.temp_dir())
  local vars = {
    TERM = "xterm-256color",
    LUNA_LANG = "en",
    LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR"),
    HOME = home,
    XDG_STATE_HOME = home .. "/state",
    -- The one-line welcome keeps the screens of the tests where they are; `opts.plaque` asks for the real one.
    LUNA_REPL_BANNER = not opts.plaque and "line" or nil,
  }
  for key, value in pairs(opts.vars or {}) do vars[key] = value end
  local cmd = { pty.helper(), tostring(cols), tostring(rows), pty.LUNA }
  for _, arg in ipairs(opts.args or { "repl" }) do cmd[#cmd + 1] = arg end
  local child = assert(process.spawn(cmd, {
    cwd = opts.cwd,
    stdin = "pipe",
    stdout = "pipe",
    stderr = "stdout",
    clear_env = true,
    env = vars,
    group = true,
  }))
  return setmetatable({ child = child, screen = Screen.new(cols, rows), raw = "", home = home }, Session)
end

-- Reads what the program wrote until `fn(self.screen)` is true, for up to `timeout` seconds (10).
function Session:until_true(fn, what, timeout)
  local deadline = time.monotonic() + (timeout or 10)
  while true do
    if fn(self.screen) then return true end
    local left = deadline - time.monotonic()
    if left <= 0 then
      error(("waiting for %s; the screen is:\n%s"):format(what, self.screen:dump()), 3)
    end
    local chunk, _, code = self.child:read(nil, math.min(left, 0.2))
    if chunk then
      self.raw = self.raw .. chunk
      self.screen:feed(chunk)
    elseif code ~= "timeout" then
      if fn(self.screen) then return true end
      error(("the program ended while waiting for %s; the screen is:\n%s"):format(what, self.screen:dump()), 3)
    end
  end
end

---Types bytes.
function Session:send(bytes)
  assert(self.child:write(bytes))
end

---Waits until some visible row is exactly `text` (trailing spaces ignored).
function Session:expect_row(text, timeout)
  text = text:gsub("%s+$", "")
  return self:until_true(function(screen)
    for _, line in ipairs(screen:rows_text()) do
      if line == text then return true end
    end
  end, ("a row %q"):format(text), timeout)
end

---Waits until the row `r` is exactly `text`.
function Session:expect_at(r, text, timeout)
  text = text:gsub("%s+$", "")
  return self:until_true(function(screen) return screen:row_text(r) == text end, ("row %d to be %q"):format(r, text),
    timeout)
end

---Waits until the cursor is at row `r`, column `c`.
function Session:expect_cursor(r, c, timeout)
  return self:until_true(function(screen)
    local row, col = screen:cursor()
    return row == r and col == c
  end, ("the cursor at %d,%d"):format(r, c), timeout)
end

---Waits until the raw bytes written so far contain `text` (plain).
function Session:expect_raw(text, timeout)
  return self:until_true(function() return self.raw:find(text, 1, true) ~= nil end, ("the bytes %q"):format(text),
    timeout)
end

---Waits until the text (plain) is somewhere on the screen or in what scrolled off.
function Session:expect_text(text, timeout)
  return self:until_true(function(screen)
    return table.concat(screen:all(), "\n"):find(text, 1, true) ~= nil
  end, ("the text %q"):format(text), timeout)
end

---Waits until the program ends and returns its status.
function Session:finish(timeout)
  local deadline = time.monotonic() + (timeout or 10)
  while true do
    local left = deadline - time.monotonic()
    if left <= 0 then
      process.kill(-self.child.pid, "KILL")
      error("the program did not end; the screen is:\n" .. self.screen:dump(), 2)
    end
    local chunk, _, code = self.child:read(nil, math.min(left, 0.2))
    if chunk then
      self.raw = self.raw .. chunk
      self.screen:feed(chunk)
    elseif code ~= "timeout" then
      break
    end
  end
  local result = assert(self.child:wait(10))
  return result.code
end

---Ends what is left (so a failing test leaks no process).
function Session:kill()
  pcall(process.kill, -self.child.pid, "KILL")
end

return pty
