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
end)
