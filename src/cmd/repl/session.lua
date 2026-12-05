-- A REPL session (internals/specs/luna-repl.md): a box of @std.sandbox with the agent loaded, and what an
-- entry does from the outside: is it complete, which code runs, what it shows. It knows nothing of terminals
-- or editing; `luna.cmd.repl.loop` feeds it entries, and the tests drive it through a pipe.
local sandbox = require("@std.sandbox")
local tty = require("@std.tty")
local agent = require("luna.cmd.repl.agent")
local complete = require("luna.cmd.repl.complete")
local show = require("luna.cmd.repl.show")

local session = {}
session.__index = session

---A new session: the person's code runs in a box of its own.
---@param opts? {out?: file*, err?: file*} where results and errors go (default stdout and stderr)
---@return table? session
---@return string? message
---@return string? code
function session.new(opts)
  opts = opts or {}
  local box, message, code = sandbox.new({ path = true })
  if not box then return nil, message, code end
  local api, load_message, load_code = agent.load(box)
  if not api then
    box:close()
    return nil, load_message, load_code
  end
  local self = setmetatable({ box = box, api = api, out = opts.out or io.stdout, err = opts.err or io.stderr }, session)
  return self
end

-- The columns results may use, and the colors of each stream.
function session:width()
  local columns = tty.size(self.out)
  return columns or 80
end

---Shows a failed entry and returns `"error"` (or `"interrupted"`).
function session:report(message, code, entry)
  local text = show.failure(message, code, entry, { depth = tty.colors(self.err) })
  self.err:write(text)
  self.err:flush()
  return code == "interrupted" and "interrupted" or "error"
end

---Runs one entry and shows what it gave. Returns `"ok"`, `"error"` or `"interrupted"`.
---@param text string the entry, lines joined with line breaks
---@return string status
function session:submit(text)
  local kind, payload = complete.check(text)
  if kind == "empty" then return "ok" end
  if kind == "error" or kind == "incomplete" then return self:report(payload, "syntax", text) end
  local code, names = payload, {}
  if kind == "statement" then
    code, names = complete.locals(payload)
  else
    code = text -- an expression: the agent wraps it, so its calls keep their frames
  end
  local result, message, failure = self.api.run(code, names,
    { color = tty.colors(self.out) > 0, expression = kind == "expression" })
  if result == nil then return self:report(message, failure, text) end
  if result.syntax then return self:report(result.syntax, "syntax", text) end
  local shown = show.values(result, { width = self:width() })
  if shown ~= "" then
    self.out:write(shown, "\n")
    self.out:flush()
  end
  return "ok"
end

---Lets the box's tasks that are ready run.
function session:pump()
  self.box:pump(0)
end

function session:close()
  self.box:close()
end

return session
