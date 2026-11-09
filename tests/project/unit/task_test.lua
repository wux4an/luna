-- `luna task`, end to end (internals/specs/luna-task.md): the real binary on
-- a fixture project, with the environment it is given (an empty one, plus
-- what a test adds).
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")
local time = require("@std.time")

local LUNA = os.getenv("LUNA") or assert(env.executable())
local FIXTURE = assert(fs.realpath("tests/project/fixtures/tasks"))

-- Runs `luna task …` in `dir` (the fixture by default), in English.
local function task(args, dir)
  local cmd = { LUNA, "task" }
  for _, a in ipairs(args) do cmd[#cmd + 1] = a end
  return assert(process.run(cmd, { cwd = dir or FIXTURE, env = { LUNA_LANG = "en" } }))
end

-- A project in a temporary directory: files = { path = text }.
local function project(files)
  local dir = assert(fs.temp_dir({ prefix = "luna-task-" }))
  for path, text in pairs(files) do
    assert(fs.mkdir(dir .. "/" .. (path:match("^(.*)/[^/]*$") or "."), { parents = true }))
    assert(fs.write(dir .. "/" .. path, text))
  end
  return dir
end

-- Waits until the process `pid` is gone, for up to 5 s.
local function gone(pid)
  local deadline = time.monotonic() + 5
  while process.kill(pid, 0) == true and time.monotonic() < deadline do
    time.sleep(0.01)
  end
  return process.kill(pid, 0) ~= true
end

local MINIMAL = '[package]\nname = "x"\nversion = "0.1.0"\n'

test("luna task lists the tasks, sorted, with their descriptions", function()
  local r = task({})
  test.eq(r.code, 0)
  test.eq(r.stdout, table.concat({
    "after",
    "all-boom",
    "all-slow",
    "boom",
    "check     A group",
    "gen       Print who runs, the chunkname and the arguments",
    "missing",
    "slow",
    "version   Luna itself",
    "",
  }, "\n"))
end)

test("a script task: LUNA_TASK, env, root-relative chunkname, modules next to the script", function()
  local r = task({ "gen" })
  test.eq(r.code, 0)
  test.eq(r.stdout, "gen task=gen greeting=hi source=@scripts/gen.lua arg=\nlib loaded\n")
  test.eq(r.stderr, "▸ gen\n")
end)

test("arguments after -- go to the one task, as luna run gives them", function()
  local r = task({ "gen", "--", "--flag", "two words" })
  test.eq(r.code, 0)
  test.ok(r.stdout:find("arg=--flag,two words\n", 1, true), r.stdout)
end)

test("a luna task runs luna itself; a group runs its depends first, each header on stderr", function()
  local r = task({ "check" })
  test.eq(r.code, 0)
  test.ok(r.stdout:find("^gen task=gen"), r.stdout)
  test.ok(r.stdout:find("luna %d+%.%d+%.%d+ %(backend API %d+%)\n$"), r.stdout)
  test.eq(r.stderr, "▸ gen\n▸ version\n▸ check\n")
end)

test("runs from the project's root, whatever the current directory is", function()
  local r = task({ "gen" }, FIXTURE .. "/scripts")
  test.eq(r.code, 0)
  test.ok(r.stdout:find("source=@scripts/gen.lua", 1, true), r.stdout)
end)

test("several names: in order, each task once", function()
  local r = task({ "version", "check" })
  test.eq(r.code, 0)
  test.eq(r.stderr, "▸ version\n▸ gen\n▸ check\n")
end)

test("--dry-run prints the order and runs nothing", function()
  local r = task({ "all-boom", "--dry-run" })
  test.eq(r.code, 0)
  test.eq(r.stdout, "boom\nafter\nall-boom\n")
  test.eq(r.stderr, "")
end)

test("the first failure stops the run and gives its code", function()
  local r = task({ "all-boom" })
  test.eq(r.code, 7)
  test.ok(not r.stdout:find("after ran", 1, true), r.stdout)
  test.ok(r.stderr:find("▸ boom\n", 1, true), r.stderr)
  test.ok(not r.stderr:find("▸ after", 1, true), r.stderr)
  test.ok(r.stderr:find("error[E1007]: task boom failed: exited with code 7", 1, true), r.stderr)
end)

test("an unknown name: E1001 with the closest, nothing runs", function()
  local r = task({ "gen", "chek" })
  test.eq(r.code, 1)
  test.ok(r.stderr:find("error[E1001]: no task named chek (did you mean check?)", 1, true), r.stderr)
  test.ok(not r.stderr:find("▸", 1, true), r.stderr)
end)

test("a missing script is found when its task is about to run", function()
  local r = task({ "missing" })
  test.eq(r.code, 1)
  test.ok(r.stderr:find("error[E1004]: task missing: the script scripts/nope.lua does not exist", 1, true), r.stderr)
end)

test("arguments after -- need exactly one name: a usage error", function()
  for _, args in ipairs({ { "gen", "check", "--", "x" }, { "--", "x" } }) do
    local r = task(args)
    test.eq(r.code, 2, table.concat(args, " "))
    test.ok(r.stderr:find("arguments after -- need exactly one task name", 1, true), r.stderr)
  end
end)

test("an unknown flag is a usage error", function()
  local r = task({ "--nope" })
  test.eq(r.code, 2)
  test.ok(r.stderr:find("unknown flag --nope", 1, true), r.stderr)
end)

test("outside a project: E0607 at once", function()
  local dir = assert(fs.temp_dir({ prefix = "luna-task-" }))
  local r = task({ "gen" }, dir)
  fs.remove(dir, { recursive = true })
  test.eq(r.code, 1)
  test.ok(r.stderr:find("error[E0607]: no Luna.toml in this directory or above", 1, true), r.stderr)
end)

test("a script may be made by an earlier task", function()
  local dir = project({
    ["Luna.toml"] = [[
[package]
name = "made"
version = "0.1.0"
[tasks.make]
script = "scripts/make.lua"
[tasks."made:it"]
script = "scripts/made.lua"
[tasks.chain]
depends = ["make", "made:it"]
]],
    ["scripts/make.lua"] = 'assert(require("@std.fs").write("scripts/made.lua", "print(\\"made ran\\")"))',
  })
  local r = task({ "chain" }, dir)
  fs.remove(dir, { recursive = true })
  test.eq(r.code, 0, r.stderr)
  test.eq(r.stdout, "made ran\n")
end)

test("a broken [tasks] is refused before anything runs, with its code", function()
  local dir = project({
    ["Luna.toml"] = '[package]\nname = "x"\nversion = "0.1.0"\n[tasks.a]\ndepends = ["b"]\n[tasks.b]\n'
      .. 'depends = ["a"]\n',
  })
  local r = task({ "a" }, dir)
  fs.remove(dir, { recursive = true })
  test.eq(r.code, 1)
  test.ok(r.stderr:find("error[E1002]", 1, true), r.stderr)
  test.ok(r.stderr:find("dependency cycle: a → b → a", 1, true), r.stderr)
end)

test("Ctrl-C reaches the running task and stops the run: luna ends by the signal, as the shell shows 130", function()
  local dir = assert(fs.temp_dir({ prefix = "luna-task-" }))
  local marker = dir .. "/started"
  local child = assert(process.spawn({ LUNA, "task", "all-slow" }, {
    cwd = FIXTURE,
    env = { LUNA_LANG = "en", MARKER = marker },
    stdin = "null",
    stdout = "pipe",
    stderr = "stdout",
    group = true,
  }))
  local deadline = time.monotonic() + 20
  while not fs.exists(marker) and time.monotonic() < deadline do
    time.sleep(0.05)
  end
  local started = fs.exists(marker)
  local pid = started and tonumber(fs.read(marker)) or nil
  child:kill("INT")
  local result = child:wait(20)
  local output = result and child:read(4096, 1) or ""
  if not result then process.kill(-child.pid, "KILL") end
  fs.remove(dir, { recursive = true })
  test.ok(started, "the task never started")
  test.ok(result, "luna task did not stop")
  test.eq(result.signal, "INT", output)
  test.ok(not output:find("after ran", 1, true), output)
  test.ok(not output:find("▸ after", 1, true), output)
  test.ok(not output:find("E1007", 1, true), output)
  test.ok(gone(pid), "the running task is still alive")
end)

test("a luna task gets the arguments after --", function()
  local dir = project({
    ["Luna.toml"] = MINIMAL .. '[tasks.show]\nluna = ["run", "show.lua", "first"]\n',
    ["show.lua"] = 'print(table.concat(arg, ","))',
  })
  local r = task({ "show", "--", "--second", "third" }, dir)
  fs.remove(dir, { recursive = true })
  test.eq(r.code, 0, r.stderr)
  test.eq(r.stdout, "first,--second,third\n")
end)

test("a script path that starts with - or has spaces runs", function()
  local dir = project({
    ["Luna.toml"] = MINIMAL .. '[tasks.dash]\nscript = "-odd.lua"\n[tasks.space]\nscript = "my scripts/a b.lua"\n',
    ["-odd.lua"] = 'print("dash", arg[1])',
    ["my scripts/a b.lua"] = 'print("space", arg[1])',
  })
  local a, b = task({ "dash", "--", "x" }, dir), task({ "space", "--", "y" }, dir)
  fs.remove(dir, { recursive = true })
  test.eq({ a.code, a.stdout }, { 0, "dash\tx\n" })
  test.eq({ b.code, b.stdout }, { 0, "space\ty\n" })
end)

test("a task that starts itself, or a circle through luna task, is refused with the path (E1002)", function()
  local dir = project({
    ["Luna.toml"] = MINIMAL .. '[tasks.self]\nluna = ["task", "self"]\n[tasks.a]\nluna = ["task", "b"]\n'
      .. '[tasks.b]\nscript = "again.lua"\n',
    ["again.lua"] = 'os.exit(assert(require("@std.process").run({require("@std.env").executable(), "task", "a"},'
      .. ' {stdout = "inherit", stderr = "inherit"})).code)',
  })
  local self, mutual = task({ "self" }, dir), task({ "a" }, dir)
  fs.remove(dir, { recursive = true })
  test.eq(self.code, 1)
  test.ok(self.stderr:find("error[E1002]: task self is already running: self → self", 1, true), self.stderr)
  test.eq(mutual.code, 1)
  test.ok(mutual.stderr:find("error[E1002]: task a is already running: a → b → a", 1, true), mutual.stderr)
end)

test("the path of a circle starts at the step that was asked for (a → b → a through depends)", function()
  local dir = project({
    ["Luna.toml"] = MINIMAL .. '[tasks.a]\nluna = ["task", "b"]\n[tasks.b]\ndepends = ["a"]\n'
      .. '[tasks.c]\ndepends = ["b"]\n',
  })
  local direct, deeper = task({ "b" }, dir), task({ "c" }, dir)
  fs.remove(dir, { recursive = true })
  test.eq(direct.code, 1)
  test.ok(direct.stderr:find("error[E1002]: task a is already running: a → b → a", 1, true), direct.stderr)
  test.ok(deeper.stderr:find("error[E1002]: task a is already running: a → b → a", 1, true), deeper.stderr)
end)

test("a task of another project with the same name is not a circle", function()
  local other = project({
    ["Luna.toml"] = MINIMAL .. '[tasks.cross]\nscript = "ok.lua"\n',
    ["ok.lua"] = 'print("other ran")',
  })
  local dir = project({
    ["Luna.toml"] = MINIMAL .. '[tasks.cross]\nscript = "cross.lua"\n',
    ["cross.lua"] = 'local r = assert(require("@std.process").run({require("@std.env").executable(), "task", "cross"},'
      ..
      " {cwd = " ..
      ("%q"):format(other) .. ', env = {LUNA_LANG = "en", LUNA_TASK_STACK = os.getenv("LUNA_TASK_STACK")}}))\n'
      .. "io.write(r.stdout, r.stderr) os.exit(r.code)",
  })
  local r = task({ "cross" }, dir)
  fs.remove(dir, { recursive = true })
  fs.remove(other, { recursive = true })
  test.eq(r.code, 0, r.stderr)
  test.ok(r.stderr:find("▸ cross", 1, true), r.stderr)
  test.ok(not r.stdout:find("E1002", 1, true), r.stdout)
  test.ok(r.stdout:find("other ran", 1, true), r.stdout)
end)

test("env cannot change LUNA_TASK or LUNA_TASK_STACK", function()
  local dir = project({
    ["Luna.toml"] = MINIMAL .. '[tasks.show]\nscript = "show.lua"\n'
      .. 'env = { LUNA_TASK = "x", LUNA_TASK_STACK = "y", OTHER = "z" }\n',
    ["show.lua"] = 'print(os.getenv("LUNA_TASK"), os.getenv("LUNA_TASK_STACK"), os.getenv("OTHER"))',
  })
  local r = task({ "show" }, dir)
  fs.remove(dir, { recursive = true })
  test.eq(r.code, 0)
  test.ok(r.stdout:find("^show\t.+\tshow\tz\n$"), r.stdout) -- the stack is the root and the name
end)

test("arguments after -- for a group are a usage error", function()
  local r = task({ "check", "--", "x" })
  test.eq(r.code, 2)
  test.ok(r.stderr:find("arguments after -- need a task that runs something, not a group", 1, true), r.stderr)
  test.ok(not r.stderr:find("▸", 1, true), r.stderr)
end)

test("a name given twice is one task, and takes the arguments after --", function()
  local r = task({ "gen", "gen", "--", "x" })
  test.eq(r.code, 0, r.stderr)
  test.eq(r.stderr, "▸ gen\n")
  test.ok(r.stdout:find("arg=x\n", 1, true), r.stdout)
end)

test("a task stopped by a signal exits 128 + its number, whichever it is", function()
  local dir = project({
    ["Luna.toml"] = MINIMAL .. '[tasks.sys]\nscript = "sys.lua"\n',
    ["sys.lua"] = 'local env = require("@std.env")\nrequire("@std.process").kill(env.pid(), "SYS")\n'
      .. 'require("@std.time").sleep(5)',
  })
  local r = task({ "sys" }, dir)
  fs.remove(dir, { recursive = true })
  test.eq(r.code, 128 + 31, r.stderr)
  test.ok(r.stderr:find("task sys failed: killed by signal SYS", 1, true), r.stderr)
end)

test.describe("on a pseudo-terminal", function()
  local dir = assert(fs.temp_dir({ prefix = "luna-task-pty-" }))
  local helper = dir .. "/pty_helper"
  assert(process.run({ LUNA, "cc", "-O2", "-o", helper, "tests/std/tty_data/pty_helper.c" }))
  local root = project({
    ["Luna.toml"] = MINIMAL .. '[tasks.ask]\nscript = "ask.lua"\n[tasks.raw]\nscript = "raw.lua"\n'
      .. '[tasks.wait]\nscript = "wait.lua"\n[tasks.stop]\nscript = "stop.lua"\n[tasks.tick]\nscript = "tick.lua"\n',
    ["ask.lua"] = 'io.write("\\1"); io.stdout:flush()\nprint("got:" .. tostring(io.read("*l")))',
    ["raw.lua"] = 'local tty = require("@std.tty")\nprint(tty.raw(function()\n'
      .. '  io.write("\\1"); io.stdout:flush()\n  return tty.read_key({ timeout = 10 })\nend))',
    ["wait.lua"] = 'assert(require("@std.fs").write("pid", tostring(require("@std.env").pid())))\n'
      .. 'io.write("\\1"); io.stdout:flush()\nrequire("@std.time").sleep(30)',
    ["stop.lua"] = 'io.write("\\1"); io.stdout:flush()\nprint("got:" .. tostring(io.read("*l")))',
    ["tick.lua"] = 'assert(require("@std.fs").write("pid", tostring(require("@std.env").pid())))\n'
      .. 'io.write("\\1"); io.stdout:flush()\nwhile true do\n  require("@std.time").sleep(0.1)\n'
      .. '  io.write("\\2"); io.stdout:flush()\nend',
  })

  -- luna task <name> on a 100x30 pty; input is written once the task writes "\1".
  -- -> output (CRLF as LF), status, termios
  local function on_pty(name, input, extra)
    local env = { LUNA_LANG = "en", TERM = "xterm" }
    for key, value in pairs(extra or {}) do env[key] = value end
    local result = assert(process.run({ helper, "100", "30", input, "0", LUNA, "task", name },
      { cwd = root, timeout = extra and 25 or 60, env = env }))
    local output, status, termios = result.stdout:match("^(.*)\n%-%-\nstatus=(%S+)\ntermios=(%S+)\n$")
    assert(output, result.stdout)
    return (output:gsub("\r\n", "\n")), status, termios
  end

  test("a task that reads the terminal gets the line and ends well", function()
    local output, status = on_pty("ask", "hello\n")
    test.eq(status, "exit:0", output)
    test.ok(output:find("got:hello", 1, true), output)
  end)

  test("a task may change the terminal's mode; it is restored", function()
    local output, status, termios = on_pty("raw", "q")
    test.eq({ status, termios }, { "exit:0", "same" }, output)
    test.ok(output:find("q\n", 1, true), output)
  end)

  test("Ctrl-C on the terminal stops the task and luna ends by the signal, without a failure message", function()
    local output, status = on_pty("wait", "\3")
    test.eq(status, "signal:2", output)
    test.ok(not output:find("E1007", 1, true), output)
    local pid = tonumber(fs.read(root .. "/pid"))
    test.ok(gone(pid), "the task is still alive")
  end)

  -- The helper plays a shell (PTY_JOB): the job is luna, in the foreground; ^Z stops the task's
  -- group, and luna must take the terminal back and stop itself so the shell sees it.
  test("Ctrl-Z stops the task; the shell sees luna stopped, gets the terminal, and fg resumes the task", function()
    local output, status = on_pty("stop", "\26", { PTY_JOB = "1", PTY_AFTER = "hello\n" })
    test.ok(output:find("[stopped]\n", 1, true), output)
    test.eq(status, "exit:0", output)
    test.ok(output:find("got:hello", 1, true), output)
  end)

  test("Ctrl-C after the task was resumed reaches the task and stops the run", function()
    local output, status = on_pty("tick", "\26", { PTY_JOB = "1", PTY_AFTER = "\3", PTY_AFTER_TICK = "1" })
    test.ok(output:find("[stopped]\n", 1, true), output)
    test.eq(status, "signal:2", output)
    test.ok(not output:find("E1007", 1, true), output)
    test.ok(gone(tonumber(fs.read(root .. "/pid"))), "the task is still alive")
  end)

  test("tidy", function()
    fs.remove(dir, { recursive = true })
    fs.remove(root, { recursive = true })
  end)
end)
