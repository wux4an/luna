-- LUNA_REACH (internals/specs/test-selection.md): a luna process appends what it used (the files it
-- loaded from disk, the embedded Lua modules and the native ones it opened) to <dir>/reach at exit,
-- and the programs it starts record into the same directory, even from an empty environment.
-- Also here: how many cores `luna test` may use by default.
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")

local LUNA = os.getenv("LUNA") or assert(env.executable())

local function with_dir(fn)
  local dir = assert(fs.temp_dir({ prefix = "luna-reach-" }))
  local ok, err = pcall(fn, assert(fs.realpath(dir)))
  fs.remove(dir, { recursive = true })
  if not ok then error(err, 0) end
end

-- The set a directory's `reach` file holds, as { ["f/abs/path"] = true, ["m@std.json"] = true, ... }.
local function reach_of(dir)
  local set = {}
  for line in (fs.read(dir .. "/reach") or ""):gmatch("[^\n]+") do set[line] = true end
  return set
end

local function run(dir, args, extra)
  local opts = {
    clear_env = true,
    env = { LUNA_REACH = dir .. "/reach.d", LUNA_CACHE_DIR = dir .. "/cache" },
    cwd = dir,
    timeout = 120,
  }
  for name, value in pairs(extra or {}) do opts.env[name] = value end
  local cmd = { LUNA }
  for _, arg in ipairs(args) do cmd[#cmd + 1] = arg end
  return assert(process.run(cmd, opts))
end

test("a script records its file, the embedded modules it required and the native ones it opened", function()
  with_dir(function(dir)
    assert(fs.write(dir .. "/main.lua", 'require("@std.json").encode({})\nrequire("std.tablex")\n'))
    local r = run(dir, { "run", dir .. "/main.lua" })
    test.eq(r.code, 0, r.stderr)
    local reach = reach_of(dir .. "/reach.d")
    test.ok(reach["f" .. dir .. "/main.lua"], "the script from disk")
    test.ok(reach["m@std.json"], "an embedded Lua module")
    test.ok(reach["m@std.tablex"], "through the std.x alias too")
    test.ok(reach["n@std.json.native"], "a native module")
    test.ok(reach["m@std.json.native"], "what a module requires, too")
    test.ok(reach["e@std.json @std.json.native"], "and by whom")
  end)
end)

test("a relative script and a module found on package.path are recorded by absolute path", function()
  with_dir(function(dir)
    assert(fs.write(dir .. "/main.lua", 'require("helper")\n'))
    assert(fs.write(dir .. "/helper.lua", "return {}\n"))
    local r = run(dir, { "run", "main.lua" })
    test.eq(r.code, 0, r.stderr)
    local reach = reach_of(dir .. "/reach.d")
    test.ok(reach["f" .. dir .. "/main.lua"] and reach["f" .. dir .. "/helper.lua"], "both files")
  end)
end)

test("a failing script and os.exit record too", function()
  with_dir(function(dir)
    assert(fs.write(dir .. "/boom.lua", 'require("@std.fs")\nerror("boom")\n'))
    assert(fs.write(dir .. "/exit.lua", 'require("@std.time")\nos.exit(3)\n'))
    test.eq(run(dir, { "run", dir .. "/boom.lua" }).code, 1)
    test.eq(run(dir, { "run", dir .. "/exit.lua" }).code, 3)
    local reach = reach_of(dir .. "/reach.d")
    test.ok(reach["m@std.fs"] and reach["m@std.time"])
  end)
end)

test("what a program started by a program uses goes to the same record", function()
  with_dir(function(dir)
    assert(fs.write(dir .. "/child.lua", 'require("@std.yaml")\n'))
    assert(fs.write(dir .. "/parent.lua", ([[
      local process = require("@std.process")
      local r = assert(process.run({ %q, "run", %q }, { clear_env = true }))
      assert(r.code == 0, r.stderr)
    ]]):format(LUNA, dir .. "/child.lua")))
    local r = run(dir, { "run", dir .. "/parent.lua" })
    test.eq(r.code, 0, r.stderr)
    local reach = reach_of(dir .. "/reach.d")
    test.ok(reach["f" .. dir .. "/child.lua"], "the child's script")
    test.ok(reach["n@std.yaml.native"], "the child's native module")
  end)
end)

test("luna test gives each test file a directory of its own, named by the file", function()
  with_dir(function(dir)
    assert(fs.write(dir .. "/a_test.lua",
      'local test = require("@std.test")\nrequire("@std.csv")\ntest("a", function() end)\n'))
    assert(fs.write(dir .. "/b_test.lua",
      'local test = require("@std.test")\nrequire("@std.ini")\ntest("b", function() end)\n'))
    local r = run(dir, { "test", "a_test.lua", "b_test.lua" })
    test.eq(r.code, 0, r.stdout .. r.stderr)
    local shared = reach_of(dir .. "/reach.d")
    test.ok(shared["mluna.cmd.test"], "the command that runs")
    test.ok(shared["eluna.cmd.test luna.cmd.test.discover"], "what it needs, known from the start")
    test.ok(not shared["mluna.cmd.fmt"], "not every command the command line loads to start")
    local a, b = reach_of(dir .. "/reach.d/a_test.lua"), reach_of(dir .. "/reach.d/b_test.lua")
    test.ok(a["m@std.csv"] and not a["m@std.ini"], "a_test.lua's modules only")
    test.ok(b["m@std.ini"] and not b["m@std.csv"], "b_test.lua's modules only")
    test.ok(a["f" .. dir .. "/a_test.lua"], "its own file")
  end)
end)

test("a flag that is a command in disguise, and the commands that are not modules, start from their own root", function()
  with_dir(function(dir)
    for _, case in ipairs({
      { { "--llms" }, "mluna.cmd.llms" },
      { { "--explain", "E0101" }, "mluna.cmd.explain" },
      { { "--explain=E0101" }, "mluna.cmd.explain" },
      { { "version" }, "mluna.cmd" },
    }) do
      assert(fs.remove(dir .. "/reach.d", { recursive = true }))
      local r = run(dir, case[1])
      test.eq(r.code, 0, r.stderr)
      test.ok(reach_of(dir .. "/reach.d")[case[2]], case[2] .. " for " .. table.concat(case[1], " "))
    end
  end)
end)

test("without LUNA_REACH nothing is written, and an empty value is the same", function()
  with_dir(function(dir)
    assert(fs.write(dir .. "/main.lua", 'require("@std.fs")\n'))
    local r = assert(process.run({ LUNA, "run", dir .. "/main.lua" }, { clear_env = true, cwd = dir }))
    test.eq(r.code, 0, r.stderr)
    r = assert(process.run({ LUNA, "run", dir .. "/main.lua" },
      { clear_env = true, cwd = dir, env = { LUNA_REACH = "" } }))
    test.eq(r.code, 0, r.stderr)
    test.eq(#fs.list(dir), 1, "only main.lua is there")
  end)
end)

-- The cores luna may use are the ones its affinity mask allows (taskset, a container's cpuset).
local function allowed_cores()
  local status = fs.read("/proc/self/status") or ""
  local list = status:match("Cpus_allowed_list:%s*([%d,%-]+)")
  if not list then return nil end
  local count = 0
  for from, to in list:gmatch("(%d+)%-?(%d*)") do
    count = count + (tonumber(to) or tonumber(from)) - tonumber(from) + 1
  end
  return count
end

test("env.cpus() counts the cores the process may run on", function()
  local allowed = allowed_cores()
  if allowed then test.eq(env.cpus(), allowed) end
  test.ok(env.cpus() >= 1)
end)

-- Two test files that take a while: their intervals (a system-wide clock) cross only when they run together.
local function overlap(dir, extra)
  for _, name in ipairs({ "a", "b" }) do
    assert(fs.write(dir .. "/" .. name .. "_test.lua", ([[
      local test = require("@std.test")
      local fs = require("@std.fs")
      local time = require("@std.time")
      test("%s", function()
        local start = time.monotonic()
        time.sleep(0.6)
        fs.write(%q, ("%%.6f %%.6f"):format(start, time.monotonic()))
      end)
    ]]):format(name, dir .. "/" .. name .. ".result")))
  end
  local r = run(dir, { "test", "a_test.lua", "b_test.lua" }, extra)
  test.eq(r.code, 0, r.stdout .. r.stderr)
  local a1, a2 = fs.read(dir .. "/a.result"):match("(%S+) (%S+)")
  local b1, b2 = fs.read(dir .. "/b.result"):match("(%S+) (%S+)")
  return tonumber(a1) < tonumber(b2) and tonumber(b1) < tonumber(a2)
end

test("luna test runs the allowed cores less one files at once, and LUNA_TEST_JOBS caps it", function()
  with_dir(function(dir)
    test.eq(overlap(dir, { LUNA_TEST_JOBS = "1" }), false, "capped to one: never together")
  end)
  if env.cpus() >= 3 then
    with_dir(function(dir) test.eq(overlap(dir), true, "cores less one is at least two here") end)
  end
end)
