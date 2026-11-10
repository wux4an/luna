-- What the tasks share: the root, the luna to use and running a program with
-- the terminal's streams. A task is a script run by `luna task`; it may spawn
-- `docker`, `git`, `sh` and luna itself (internals/specs/repo-build.md).
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")

local run = {}

---The repository's root: the directory a task runs in.
---@return string
function run.root()
  return assert(fs.absolute("."))
end

---The luna to build and test with: $LUNA, else the one running the task.
---@return string
function run.luna()
  return env.get("LUNA") or assert(env.executable())
end

---Runs a program with the terminal's streams; true, or nil and a message.
---@param cmd string[]
---@param opts? table options of process.run
---@return boolean? ok
---@return string? message
function run.inherit(cmd, opts)
  local options = { stdin = "inherit", stdout = "inherit", stderr = "inherit" }
  for name, value in pairs(opts or {}) do options[name] = value end
  local result, err = process.run(cmd, options)
  if not result then return nil, err end
  if not result.ok then
    return nil, ("%s: %s"):format(cmd[1], result.code and ("exit code " .. result.code) or ("signal " .. result.signal))
  end
  return true
end

---Like run.inherit, and a failure ends the task with its message.
---@param cmd string[]
---@param opts? table
function run.must(cmd, opts)
  local ok, message = run.inherit(cmd, opts)
  if not ok then
    io.stderr:write("task failed: ", message, "\n")
    os.exit(1)
  end
end

---Ends the task with a message.
---@param message string
function run.die(message)
  io.stderr:write("task failed: ", message, "\n")
  os.exit(1)
end

---The text a program prints, or dies.
---@param cmd string[]
---@return string
function run.output(cmd)
  local result, err = process.run(cmd, { stderr = "inherit" })
  if not result or not result.ok then run.die(("%s: %s"):format(cmd[1], err or "failed")) end
  return (result.stdout:gsub("%s+$", ""))
end

return run
