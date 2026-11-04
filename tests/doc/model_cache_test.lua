-- The built model is cached beside LuaLS's report (internals/specs/luna-doc.md,
-- decision 45): a warm lookup builds nothing, and anything the model depends
-- on, or a damaged file, makes it again.
local env = require("@std.env")
local fs = require("@std.fs")
local test = require("@std.test")
local model = require("luna.cmd.doc.model")
local config = require("luna.cmd.lib.config")

-- A copy of the fixture project and an empty cache of its own, for `fn`;
-- `model.from_raw` is counted.
local function sandbox(fn)
  local base = assert(fs.temp_dir({ prefix = "luna-model-cache-" }))
  local project_dir = base .. "/project"
  assert(fs.copy("tests/doc/fixtures/project", project_dir, { recursive = true }))
  local previous = env.get("LUNA_CACHE_DIR")
  assert(env.set("LUNA_CACHE_DIR", base .. "/cache"))
  local original, calls = model.from_raw, { n = 0 }
  model.from_raw = function(...)
    calls.n = calls.n + 1
    return original(...)
  end
  local ok, err = pcall(fn, project_dir, base .. "/cache/luals", calls, function(opts)
    local project = assert(config.load(assert(config.find(project_dir))))
    opts = opts or {}
    opts.project = project
    return assert(model.build(opts))
  end)
  model.from_raw = original
  if previous then env.set("LUNA_CACHE_DIR", previous) else env.unset("LUNA_CACHE_DIR") end
  fs.remove(base, { recursive = true })
  if not ok then error(err, 0) end
end

local function model_files(dir)
  local list = {}
  for _, name in ipairs(fs.list(dir) or {}) do
    if name:match("^model%-%x+%.lua$") then list[#list + 1] = dir .. "/" .. name end
  end
  return list
end

test("a warm lookup does not build the model again, and gives the same one", function()
  sandbox(function(_, cache, calls, build)
    local cold = build()
    test.eq(calls.n, 1)
    test.eq(#model_files(cache), 1)
    local warm = build()
    test.eq(calls.n, 1)
    test.eq(warm.names, cold.names)
    test.eq(warm, cold)
    test.eq(model.lookup(warm, "greet.hello").path, "greet.hello")
  end)
end)

test("a changed source misses", function()
  sandbox(function(dir, _, calls, build)
    build()
    local path = dir .. "/src/greet.lua"
    assert(fs.write(path, assert(fs.read(path)) .. "\n---A new one.\nfunction M.added() end\n"))
    build()
    test.eq(calls.n, 2)
    build()
    test.eq(calls.n, 2)
  end)
end)

test("an option that changes the model misses", function()
  sandbox(function(dir, cache, calls, build)
    build()
    build({ files = { assert(fs.realpath(dir)) .. "/src/greet.lua" } })
    test.eq(calls.n, 2)
    test.eq(#model_files(cache), 2)
  end)
end)

test("a corrupt or foreign cache file is ignored and rewritten", function()
  sandbox(function(_, cache, calls, build)
    local cold = build()
    local file = model_files(cache)[1]
    for _, damaged in ipairs({ "", "return {", "\27Lua", "os.exit(3)", "return 42", "return {model=1,root='x'}" }) do
      assert(fs.write(file, damaged))
      local m = build()
      test.eq(m, cold, damaged)
      test.ok(#assert(fs.read(file)) > 1000, "rewritten after " .. damaged)
    end
    test.eq(calls.n, 7)
    build()
    test.eq(calls.n, 7)
  end)
end)

test("a cache file's code has no environment: it cannot reach the program", function()
  sandbox(function(_, cache, calls, build)
    build()
    local file = model_files(cache)[1]
    assert(fs.write(file, "LUNA_LEAK = true\nreturn nil"))
    build()
    test.eq(rawget(_G, "LUNA_LEAK"), nil)
    test.eq(calls.n, 2)
  end)
end)
