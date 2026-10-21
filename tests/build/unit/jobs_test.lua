-- luna.cmd.build.jobs: luna jobs in parallel (the build's compile and link steps).
local test = require("@std.test")
local jobs = require("luna.cmd.build.jobs")

test("runs luna jobs in parallel", function()
  test.eq(jobs.run({ { "--version" }, { "--version" }, { "--version" } }, 2), true)
end)

test("reports the first failing job and its code; starts no more after it", function()
  local ok, index, code = jobs.run({ { "--version" }, { "cc", "-c", "/nonexistent.c" }, { "--version" } }, 1)
  test.eq({ ok, index }, { nil, 2 })
  test.ok(code ~= 0, tostring(code))
end)

test("no jobs is fine", function()
  test.eq(jobs.run({}), true)
end)
