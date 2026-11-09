-- Runs one task as a child of luna (internals/specs/luna-task.md): a script
-- as `luna run <file> args`, a `luna` task as `luna args`, from the project's
-- root, in a process group of its own so Ctrl-C reaches what the task
-- started. Never a shell, never a host program.
local color = require("@std.color")
local fs = require("@std.fs")
local process = require("@std.process")
local tty = require("@std.tty")
local t = require("luna.cmd.lib.i18n")
local ui = require("luna.cmd.lib.ui")
local internal = require("luna.internal")

local runner = {}

-- Linux's signal numbers: a task stopped by one exits with 128 + n.
local SIGNALS = {
  HUP = 1,
  INT = 2,
  QUIT = 3,
  ILL = 4,
  TRAP = 5,
  ABRT = 6,
  BUS = 7,
  FPE = 8,
  KILL = 9,
  USR1 = 10,
  SEGV = 11,
  USR2 = 12,
  PIPE = 13,
  ALRM = 14,
  TERM = 15,
}

local HEADER = color.style({ bold = true })

---The exit status of a finished child: its code, or 128 + n for a signal.
---@param result {code: integer?, signal: string?}
---@return integer
function runner.exit_code(result)
  if result.code then return result.code end
  return 128 + (SIGNALS[result.signal] or 0)
end

---The command line of a task, as luna's own argv (without luna): what
---`luna run` or `luna <args>` would be given.
---@param task table
---@param args string[] the arguments after `--`
---@return string[]
function runner.argv(task, args)
  local argv = {}
  if task.script then
    -- A path that starts with "-" would be taken for a flag.
    argv[1], argv[2] = "run", task.script:sub(1, 1) == "-" and "./" .. task.script or task.script
  else
    for i, word in ipairs(task.luna) do argv[i] = word end
  end
  for _, arg in ipairs(args) do argv[#argv + 1] = arg end
  return argv
end

---Runs the task `name` of `project` and waits: the header on stderr, then
---the child with the terminal's streams. Ends luna with an error when the
---script is missing or the child cannot start.
---@param project table the loaded Luna.toml (with .root and .tasks)
---@param name string
---@param args string[]
---@return integer status the child's exit status (0 = it worked)
function runner.run(project, name, args)
  local task = project.tasks[name]
  if task.script and not fs.is_file(project.root .. "/" .. task.script) then
    ui.fail("task", t("task {name}: the script {path} does not exist", { name = name, path = task.script }), "E1004")
  end
  io.stdout:flush()
  io.stderr:write(HEADER:render("▸ " .. name, tty.colors(io.stderr)), "\n")
  io.stderr:flush()
  if not task.script and not task.luna then return 0 end -- a group: its depends already ran
  local cmd = { internal.self_exe() }
  for _, word in ipairs(runner.argv(task, args)) do cmd[#cmd + 1] = word end
  local env = { LUNA_TASK = name }
  for key, value in pairs(task.env) do env[key] = value end
  local child, err = process.spawn(cmd, {
    cwd = project.root,
    env = env,
    stdin = "inherit",
    stdout = "inherit",
    stderr = "inherit",
    group = true,
  })
  if not child then ui.fail("task", err, "E0002") end
  local result = assert(child:wait())
  process.kill(-child.pid, "KILL") -- anything the task left in its group goes too
  return runner.exit_code(result), result
end

---The message of E1007 for a task whose child ended with `result`.
---@param name string
---@param result {code: integer?, signal: string?}
---@return string
function runner.failure(name, result)
  local how = result.code and t("exited with code {code}", { code = result.code })
    or t("killed by signal {signal}", { signal = result.signal })
  return t("task {name} failed: {how}", { name = name, how = how })
end

return runner
