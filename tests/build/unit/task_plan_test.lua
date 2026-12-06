-- luna.cmd.task.plan: the order tasks run in (internals/specs/luna-task.md).
dofile("tests/lib/english.lua") -- the messages compared here are English, whatever the shell's language
local test = require("@std.test")
local plan = require("luna.cmd.task.plan")

-- name -> list of dependencies, as config.validate gives tasks
local function tasks(spec)
  local out = {}
  for name, depends in pairs(spec) do out[name] = { depends = depends, env = {} } end
  return out
end

local CHECK = tasks({ gen = {}, fmt = {}, lint = {}, test = {}, check = { "gen", "fmt", "lint", "test" } })

test("depends first, in the written order, then the task", function()
  test.eq(assert(plan.order(CHECK, { "check" })), { "gen", "fmt", "lint", "test", "check" })
end)

test("a task without depends is alone", function()
  test.eq(assert(plan.order(CHECK, { "lint" })), { "lint" })
end)

test("depends of depends, depth first", function()
  local t = tasks({ a = { "b", "c" }, b = { "d" }, c = {}, d = {} })
  test.eq(assert(plan.order(t, { "a" })), { "d", "b", "c", "a" })
end)

test("a diamond runs the shared task once", function()
  local t = tasks({ top = { "left", "right" }, left = { "base" }, right = { "base" }, base = {} })
  test.eq(assert(plan.order(t, { "top" })), { "base", "left", "right", "top" })
end)

test("several names: in the order given, each task once across them", function()
  test.eq(assert(plan.order(CHECK, { "gen", "check" })), { "gen", "fmt", "lint", "test", "check" })
  test.eq(assert(plan.order(CHECK, { "test", "gen" })), { "test", "gen" })
  test.eq(assert(plan.order(CHECK, { "lint", "lint" })), { "lint" })
end)

test("an unknown name: E1001, with the closest name", function()
  local order, err, code = plan.order(CHECK, { "tset" })
  test.eq(order, nil)
  test.eq(code, "E1001")
  test.ok(err:find("tset", 1, true), err)
  test.ok(err:find("did you mean test?", 1, true), err)
  _, err = plan.order(CHECK, { "zzzzzz" })
  test.ok(not err:find("did you mean", 1, true), err)
end)

test("the first unknown name is reported before anything is planned", function()
  local _, err = plan.order(CHECK, { "gen", "nope", "zip" })
  test.ok(err:find("nope", 1, true), err)
end)

test("a cycle that got past the schema raises instead of looping", function()
  local t = tasks({ a = { "b" }, b = { "a" } })
  test.raises(function() plan.order(t, { "a" }) end, "cycle")
end)

test("suggest: the closest task within two edits, else nil", function()
  test.eq(plan.suggest(CHECK, "chek"), "check")
  test.eq(plan.suggest(CHECK, "ft"), "fmt")
  test.eq(plan.suggest(CHECK, "completely different"), nil)
end)
