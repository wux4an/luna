-- `luna task` (internals/specs/luna-task.md): lists the project's tasks, or
-- runs some after their depends, one at a time, from the project's root.
local cli = require("@std.cli")
local config = require("luna.cmd.lib.config")
local t = require("luna.cmd.lib.i18n")
local ui = require("luna.cmd.lib.ui")
local plan = require("luna.cmd.task.plan")
local runner = require("luna.cmd.task.runner")

-- The project of the current directory, or a user error.
local function load_project()
  local root = config.find(".")
  if not root then
    ui.fail("task", t("no Luna.toml in this directory or above: run `luna task` inside a project "
      .. "(luna init creates one)"), "E0607")
  end
  local project, err, code = config.load(root)
  if not project then ui.fail("task", err, code) end
  return project
end

-- The names, one per line with their description.
local function list(project)
  local names, width = {}, 0
  for name in pairs(project.tasks) do
    names[#names + 1] = name
    width = math.max(width, #name)
  end
  table.sort(names)
  if #names == 0 then
    io.stdout:write(t("no tasks: add a [tasks.<name>] table to Luna.toml"), "\n")
    return
  end
  for _, name in ipairs(names) do
    local desc = project.tasks[name].desc
    io.stdout:write(desc and ("%-" .. width .. "s  %s\n"):format(name, desc) or name .. "\n")
  end
end

-- Like `luna run`, the command takes its arguments as given: what follows
-- `--` is the task's and may look like flags.
return cli.command("task [names]...", t("Run the project's tasks (the [tasks] of Luna.toml)"), {
    dry_run = cli.flag("--dry-run", t("print the tasks in the order they would run, and run none")),
  }, function(ctx)
    local rest, names, args, dry_run = ctx.rest, {}, {}, false
    local dashes = false
    for i, word in ipairs(rest) do
      if dashes then
        args[#args + 1] = word
      elseif word == "--" then
        dashes = true
      elseif word == "--dry-run" then
        dry_run = true
      elseif word == "-h" or word == "--help" then
        ctx:write(ctx:help())
        return 0
      elseif word:sub(1, 1) == "-" and word ~= "-" then
        ctx:usage_error({ kind = "unknown_flag" }, t("unknown flag {flag}", { flag = word }))
      else
        names[#names + 1] = word
      end
    end
    -- A name given twice is one task.
    local seen, unique = {}, {}
    for _, name in ipairs(names) do
      if not seen[name] then seen[name], unique[#unique + 1] = true, name end
    end
    names = unique
    if dashes and #names ~= 1 then
      ctx:usage_error({ kind = "conflict" }, t("arguments after -- need exactly one task name"))
    end
    local project = load_project()
    if #names == 0 then
      list(project)
      return 0
    end
    local order, err, code = plan.order(project.tasks, names)
    if not order then ui.fail("task", err, code) end
    if dry_run then
      for _, name in ipairs(order) do io.stdout:write(name, "\n") end
      return 0
    end
    -- A task that starts `luna task` again must not come back to a running one.
    local path = runner.recursion(project, names, order)
    if path then
      ui.fail("task",
        t("task {name} is already running: {path}", { name = path[#path], path = table.concat(path, " → ") }),
        "E1002")
    end
    local task = project.tasks[names[1]]
    if #args > 0 and not task.script and not task.luna then
      ctx:usage_error({ kind = "conflict" }, t("arguments after -- need a task that runs something, not a group"))
    end
    for _, name in ipairs(order) do
      -- The arguments are the named task's, never its depends'.
      local status, result = runner.run(project, name, name == names[1] and args or {})
      if status ~= 0 then
        io.stderr:flush()
        ui.error(runner.failure(name, result), "E1007")
        return status
      end
    end
    return 0
  end):passthrough()
  :arg("names", t("the tasks to run (default: list them)"))
  :example("luna task check", t("a task, after its depends"))
  :example("luna task gen -- --verbose", t("a task, with arguments for it"))
