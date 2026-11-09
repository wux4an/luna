-- luna.cmd.build.inputs and the reuse rule of luna.cmd.build.script
-- (internals/specs/build-script.md): what each kind of input digests, and
-- when the results of an earlier run are current.
local fs = require("@std.fs")
local test = require("@std.test")
local inputs = require("luna.cmd.build.inputs")
local script = require("luna.cmd.build.script")

local function tree(files)
  local dir = assert(fs.realpath(assert(fs.temp_dir({ prefix = "luna-inputs-" }))))
  for path, text in pairs(files) do
    assert(fs.write(dir .. "/" .. path, text, { parents = true }))
  end
  return dir
end

test("file: the content's digest, or - when it cannot be read", function()
  local dir = tree({ ["a.txt"] = "one" })
  local one = inputs.digest("file", dir .. "/a.txt", dir)
  test.ok(one ~= "-")
  test.eq(inputs.digest("file", dir .. "/a.txt", dir), one)
  assert(fs.write(dir .. "/a.txt", "two"))
  test.ok(inputs.digest("file", dir .. "/a.txt", dir) ~= one)
  test.eq(inputs.digest("file", dir .. "/missing", dir), "-")
  test.eq(inputs.digest("file", dir, dir), "-") -- a directory is not a file
end)

test("kind: what the path is", function()
  local dir = tree({ ["a.txt"] = "x", ["sub/b"] = "y" })
  test.eq(inputs.digest("kind", dir .. "/a.txt", dir), "file")
  test.eq(inputs.digest("kind", dir .. "/sub", dir), "dir")
  test.eq(inputs.digest("kind", dir .. "/none", dir), "-")
end)

test("list: the names in a directory, not their content", function()
  local dir = tree({ ["d/a"] = "1" })
  local before = inputs.digest("list", dir .. "/d", dir)
  assert(fs.write(dir .. "/d/a", "2"))
  test.eq(inputs.digest("list", dir .. "/d", dir), before)
  assert(fs.write(dir .. "/d/b", ""))
  test.ok(inputs.digest("list", dir .. "/d", dir) ~= before)
  test.eq(inputs.digest("list", dir .. "/none", dir), "-")
end)

test("glob: the listing of a pattern relative to the root", function()
  local dir = tree({ ["d/a.txt"] = "1", ["d/b.lua"] = "" })
  local before = inputs.digest("glob", "d/*.txt", dir)
  assert(fs.write(dir .. "/d/a.txt", "2"))
  assert(fs.write(dir .. "/d/c.lua", ""))
  test.eq(inputs.digest("glob", "d/*.txt", dir), before)
  assert(fs.write(dir .. "/d/z.txt", ""))
  test.ok(inputs.digest("glob", "d/*.txt", dir) ~= before)
end)

test("env: the value, and unset is not empty", function()
  local env = { A = "1", EMPTY = "" }
  test.eq(inputs.digest("env", "A", "/", env), inputs.digest("env", "A", "/", { A = "1" }))
  test.ok(inputs.digest("env", "A", "/", env) ~= inputs.digest("env", "A", "/", { A = "2" }))
  test.ok(inputs.digest("env", "EMPTY", "/", env) ~= inputs.digest("env", "NONE", "/", env))
  test.eq(inputs.digest("env", "NONE", "/", env), "-")
end)

local function results(dir)
  return {
    version = 1,
    ok = true,
    luna = "100:5",
    target = "x86_64-unknown-linux-musl",
    mode = "debug",
    config = "abc",
    modules = {},
    inputs = { { "file", dir .. "/a.txt", inputs.digest("file", dir .. "/a.txt", dir) } },
  }
end

local function context(dir)
  return { luna = "100:5", target = "x86_64-unknown-linux-musl", mode = "debug", config = "abc", root = dir, env = {} }
end

test("current: the same inputs, luna, target, mode and config", function()
  local dir = tree({ ["a.txt"] = "1" })
  test.eq(script.current(results(dir), context(dir)), true)
end)

test("current: each change is a reason to rerun", function()
  local dir = tree({ ["a.txt"] = "1" })
  local cases = {
    { "luna", function(r) r.luna = "100:6" end },
    { "target", function(r) r.target = "aarch64-unknown-linux-musl" end },
    { "mode", function(r) r.mode = "size" end },
    { "config", function(r) r.config = "xyz" end },
    { "failed", function(r) r.ok = false end },
    { "version", function(r) r.version = 2 end },
    { "input", function(r) r.inputs[1][3] = "other" end },
  }
  for _, c in ipairs(cases) do
    local r = results(dir)
    c[2](r)
    local ok, reason = script.current(r, context(dir))
    test.eq(ok, false, c[1])
    test.ok(reason, c[1])
  end
  test.eq(script.current(nil, context(dir)), false)
end)

test("current: a generated file that is gone", function()
  local dir = tree({ ["a.txt"] = "1" })
  local r = results(dir)
  r.modules = { { name = "m", file = dir .. "/out/modules/m.lua" } }
  test.eq(script.current(r, context(dir)), false)
  assert(fs.write(dir .. "/out/modules/m.lua", "", { parents = true }))
  test.eq(script.current(r, context(dir)), true)
end)

test("perm: whether the grants allow an access, as the script decided it", function()
  local grants = { net = false, run = {}, env = { "A" }, read = {} }
  test.eq(inputs.digest("perm", "env:A", "/", {}, grants), "allowed")
  test.eq(inputs.digest("perm", "env:B", "/", {}, grants), "denied")
  test.eq(inputs.digest("perm", "net", "/", {}, grants), "denied")
  test.eq(inputs.digest("perm", "net", "/", {}, { all = true }), "allowed")
end)
