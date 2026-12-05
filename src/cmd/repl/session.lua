-- A REPL session (internals/specs/luna-repl.md): a box of @std.sandbox with the agent loaded, and what an
-- entry does from the outside: is it complete, which code runs, what it shows. It knows nothing of terminals
-- or editing; `luna.cmd.repl.loop` feeds it entries, and the tests drive it through a pipe.
local sandbox = require("@std.sandbox")
local tty = require("@std.tty")
local agent = require("luna.cmd.repl.agent")
local complete = require("luna.cmd.repl.complete")
local names = require("luna.cmd.repl.names")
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
  local self = setmetatable({
    box = box,
    api = api,
    out = opts.out or io.stdout,
    err = opts.err or io.stderr,
    docs = names.docs(),
    -- Modules the build script generated (names), for `require` strings.
    generated = {},
    -- A pipe waits for the documentation it needs; a terminal never does.
    blocking = false,
  }, session)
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
  local code, declared = payload, {}
  if kind == "statement" then
    code, declared = complete.locals(payload)
  else
    code = text -- an expression: the agent wraps it, so its calls keep their frames
  end
  local result, message, failure = self.api.run(code, declared,
    { color = tty.colors(self.out) > 0, expression = kind == "expression" })
  if result == nil then return self:report(message, failure, text) end
  if result.syntax then return self:report(result.syntax, "syntax", text) end
  self:document(result)
  local shown = show.values(result, { width = self:width(), docs = self.docs })
  if shown ~= "" then
    self.out:write(shown, "\n")
    self.out:flush()
  end
  return "ok"
end

-- The documentation a function result needs: asked for, and waited for only when `blocking` (a pipe).
function session:document(result)
  for _, value in ipairs(result.values) do
    if value.name and not self.docs:get(value.name) then
      local kind = value.name:sub(1, 5) == "@std." and "std" or "project"
      if kind == "std" or self.project then
        if self.blocking then self.docs:wait(kind) else self.docs:start(kind) end
      end
    end
  end
end

-- What the completion reads: the agent, the documentation, the generated modules.
function session:env()
  return { api = self.api, docs = self.docs, extra = self.generated }
end

---The candidates for the cursor in `text` (`names.complete`). The first completion starts building @std's
---documentation in the background.
---@param text string
---@param pos integer
---@return table? result
function session:complete(text, pos)
  self.docs:start("std")
  return names.complete(text, pos, self:env())
end

---The signature hint of the function the cursor is inside of (`names.hint`).
---@param text string
---@param pos integer
---@return table? hint
function session:hint(text, pos)
  local call = names.call(text, pos)
  if not call then return nil end
  local key = self.api.qualify(call.path)
  if not key then return nil end
  if key:sub(1, 5) == "@std." then
    self.docs:start("std")
  elseif self.project then
    self.docs:start("project")
  end
  return names.hint(text, pos, self:env())
end

---Lets the box's tasks that are ready run.
function session:pump()
  self.box:pump(0)
end

function session:close()
  self.docs:close()
  self.box:close()
end

return session
