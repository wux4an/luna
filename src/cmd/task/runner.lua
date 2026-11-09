-- Runs one task as a child of luna (internals/specs/luna-task.md): a script
-- as `luna run <file> args`, a `luna` task as `luna args`, from the project's
-- root, in a process group of its own so Ctrl-C reaches what the task
-- started. Never a shell, never a host program.
local color = require("@std.color")
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local tty = require("@std.tty")
local t = require("luna.cmd.lib.i18n")
local ui = require("luna.cmd.lib.ui")
local internal = require("luna.internal")

local runner = {}

local HEADER = color.style({ bold = true })

---The exit status of a finished child: its code, or 128 + n for a signal.
---@param result {code: integer?, signal_number: integer?}
---@return integer
function runner.exit_code(result)
  if result.code then return result.code end
  return 128 + (result.signal_number or 0)
end

---The identity of a project in `LUNA_TASK_STACK`: its root, as the system names it.
---@param project table
---@return string
local function identity(project)
  return fs.realpath(project.root) or project.root
end

---The running tasks, outermost first, as `LUNA_TASK_STACK` carries them: one
---`<root><TAB><name>` per line (task names have neither, so the last tab splits).
---@return {root: string, name: string}[]
function runner.stack()
  local entries = {}
  for line in (os.getenv("LUNA_TASK_STACK") or ""):gmatch("[^\n]+") do
    local root, name = line:match("^(.*)\t([^\t]+)$")
    if root then entries[#entries + 1] = { root = root, name = name } end
  end
  return entries
end

-- The depends from `from` down to `target`: { from, …, target }, or nil.
local function chain(tasks, from, target, seen)
  if from == target then return { from } end
  if seen[from] then return nil end
  seen[from] = true
  for _, dep in ipairs(tasks[from].depends) do
    local steps = chain(tasks, dep, target, seen)
    if steps then
      table.insert(steps, 1, from)
      return steps
    end
  end
end

---The first of `order` that is already running in this project (a `luna task`
---started by a task), with the path to it: the running tasks from there, then
---the requested one and its depends down to the repeat (`a → b → a`); nil when
---none is. A task of another project with the same name is not a repeat.
---@param project table the loaded Luna.toml (with .root and .tasks)
---@param names string[] the tasks that were asked for
---@param order string[] what they would run
---@return string[]?
function runner.recursion(project, names, order)
  local stack, here = runner.stack(), identity(project)
  for _, name in ipairs(order) do
    for i, entry in ipairs(stack) do
      if entry.root == here and entry.name == name then
        local path = {}
        for j = i, #stack do path[#path + 1] = stack[j].name end
        for _, asked in ipairs(names) do
          local steps = chain(project.tasks, asked, name, {})
          if steps then
            for _, step in ipairs(steps) do path[#path + 1] = step end
            return path
          end
        end
        path[#path + 1] = name
        return path
      end
    end
  end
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
  local vars = {}
  for key, value in pairs(task.env) do vars[key] = value end
  -- luna's own, whatever `env` says
  local lines = {}
  for _, entry in ipairs(runner.stack()) do lines[#lines + 1] = entry.root .. "\t" .. entry.name end
  lines[#lines + 1] = identity(project) .. "\t" .. name
  vars.LUNA_TASK, vars.LUNA_TASK_STACK = name, table.concat(lines, "\n")
  -- The task's group owns the terminal while it runs (a task may read the
  -- keyboard or change the terminal's mode).
  local child, err = process.spawn(cmd, {
    cwd = project.root,
    env = vars,
    stdin = "inherit",
    stdout = "inherit",
    stderr = "inherit",
    group = true,
    foreground = true,
  })
  if not child then ui.fail("task", err, "E0002") end
  -- Whatever happens, the child is reaped, which gives the terminal back to luna.
  local ok, result, why = pcall(child.wait, child)
  if not ok or not result then
    process.kill(-child.pid, "KILL")
    pcall(child.wait, child)
    error(ok and why or result, 0)
  end
  process.kill(-child.pid, "KILL") -- anything the task left in its group goes too
  -- The terminal's Ctrl-C and Ctrl-\ reach the task's group alone: like a
  -- shell, luna ends by the signal that ended its child, and says nothing.
  if result.signal == "INT" or result.signal == "QUIT" then process.kill(env.pid(), result.signal) end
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
