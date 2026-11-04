-- What `luna doc` accepts (internals/specs/luna-doc.md, decisions 40-43): @std's names written
-- @std.x, @std (the reference alone) and @luna (the guides and the
-- reference), Lua files as arguments, and a project that names need.
-- Empty environment; the places outside a project are temporary directories.
local env = require("@std.env")
local fs = require("@std.fs")
local client = require("@std.http.client")
local process = require("@std.process")
local test = require("@std.test")
local time = require("@std.time")

local LUNA = os.getenv("LUNA") or assert(env.executable())
local PROJECT = "tests/doc/fixtures/project"

local function luna(cwd, ...)
  return assert(process.run({ LUNA, "doc", ... }, {
    cwd = cwd, clear_env = true, env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") }, timeout = 300,
  }))
end

-- A directory (outside any project) with `files`, given to `fn`.
local function with_dir(files, fn)
  local dir = assert(fs.realpath(assert(fs.temp_dir())))
  for name, text in pairs(files) do assert(fs.write(dir .. "/" .. name, text, { parents = true })) end
  local ok, err = pcall(fn, dir)
  fs.remove(dir, { recursive = true })
  if not ok then error(err, 0) end
end

local HELLO = [[
--- Greets people.
local hello = {}

--- Says hello.
---
--- ```lua
--- hello.greet("Ann") --> "hello Ann"
--- ```
---@param name string who
---@return string
function hello.greet(name) return "hello " .. name end

return hello
]]

local BYE = [[
--- Says goodbye, and greets through [`hello.greet`].
local bye = {}

--- Waves.
---@return string
function bye.wave() return "bye" end

return bye
]]

local function tree(dir)
  local out = {}
  for entry in fs.walk(dir) do
    if entry.type == "file" then out[entry.path:sub(#dir + 2)] = assert(fs.read(entry.path)) end
  end
  return out
end

test("a name, or the project's docs, outside a project: E0715 at once, before LuaLS", function()
  with_dir({}, function(dir)
    for _, argv in ipairs({ { "greet.hello" }, {}, { "--serve" }, { "--format", "md" }, { "--coverage" },
      { "--annotate" }, { "fs.read" } }) do
      local started = time.monotonic()
      local r = luna(dir, unpack(argv))
      local label = table.concat(argv, " ")
      test.eq(r.code, 1, label)
      test.ok(r.stderr:find("E0715", 1, true), label .. ": " .. r.stderr)
      test.ok(time.monotonic() - started < 2, label .. " answers at once")
    end
    -- --check and --fix keep their own code.
    test.ok(luna(dir, "--check").stderr:find("E0712", 1, true))
    test.ok(luna(dir, "--fix").stderr:find("E0712", 1, true))
  end)
end)

test("E0715 has an explanation", function()
  local r = assert(process.run({ LUNA, "--explain", "E0715" }, { clear_env = true }))
  test.eq(r.code, 0, r.stderr)
  test.ok(r.stdout:find("luna doc @std.fs.read", 1, true), r.stdout)
end)

test("@std's names are written @std.x and work anywhere; fs.read is a convenience of a project", function()
  with_dir({}, function(dir)
    for _, name in ipairs({ "@std.fs.read", "@std.fs", "@std.json.decode" }) do
      local r = luna(dir, name)
      test.eq(r.code, 0, name .. ": " .. r.stderr)
      test.ok(r.stdout:find("# `" .. name .. "`", 1, true), r.stdout)
    end
  end)
  local r = luna(PROJECT, "fs.read")
  test.eq(r.code, 0, r.stderr)
  test.ok(r.stdout:find("# `@std.fs.read`", 1, true), r.stdout)
end)

test("@std is the reference alone; @luna adds luna's guides", function()
  with_dir({}, function(dir)
    local std = luna(dir, "@std", "-o", dir .. "/out")
    test.eq(std.code, 0, std.stderr)
    local reference = tree(dir .. "/out/std")
    test.ok(reference["std.fs.html"], "a page per module")
    test.ok(reference["index.html"]:find("std.fs", 1, true), "the home lists the modules")
    for name in pairs(reference) do
      test.ok(not name:match("^guide%."), "no guide in @std's site: " .. name)
    end
    local whole = luna(dir, "@luna", "-o", dir .. "/out")
    test.eq(whole.code, 0, whole.stderr)
    local all = tree(dir .. "/out/luna")
    test.ok(all["std.fs.html"], "@luna has the reference")
    local guides = 0
    for name in pairs(all) do
      if name:match("^guide%.") then guides = guides + 1 end
    end
    test.ok(guides > 20, "and the guides of docs/: " .. guides)
    test.ok(all["index.html"]:find("<title>luna", 1, true), "titled luna")
    -- A project's site finds the reference built beside it: @std's, else @luna's.
    assert(fs.write(dir .. "/p/Luna.toml", '[package]\nname = "p"\nversion = "0.1.0"\n', { parents = true }))
    assert(fs.write(dir .. "/p/src/m.lua", "local m = {}\nreturn m\n", { parents = true }))
    assert(fs.write(dir .. "/p/docs/names.md", "# Names\n\nSee [`fs.read`].\n", { parents = true }))
    test.eq(luna(dir .. "/p", "-o", dir .. "/out").code, 0)
    local page = assert(fs.read(dir .. "/out/guide.names.html"))
    test.ok(page:find('href="std/std.fs.html#', 1, true), "beside @std's")
    assert(fs.remove(dir .. "/out/std", { recursive = true }))
    test.eq(luna(dir .. "/p", "-o", dir .. "/out").code, 0)
    page = assert(fs.read(dir .. "/out/guide.names.html"))
    test.ok(page:find('href="luna/std.fs.html#', 1, true), "beside @luna's")
  end)
end)

test("@std and @luna work with --format, --coverage", function()
  with_dir({}, function(dir)
    local r = luna(dir, "@std", "--format", "json", "-o", "-")
    test.eq(r.code, 0, r.stderr)
    test.ok(r.stdout:find('"@std.fs"', 1, true))
    r = luna(dir, "@luna", "--format", "md", "-o", dir .. "/md")
    test.eq(r.code, 0, r.stderr)
    test.ok(fs.is_file(dir .. "/md/index.md"))
    local std, whole = luna(dir, "@std", "--coverage"), luna(dir, "@luna", "--coverage")
    test.eq(std.code, 0, std.stderr)
    test.eq(std.stdout, whole.stdout)
    test.ok(std.stdout:find("100%", 1, true), std.stdout)
  end)
end)

test("files: their modules in the terminal, in no project", function()
  with_dir({ ["hello.lua"] = HELLO, ["bye.lua"] = BYE }, function(dir)
    local r = luna(dir, "./hello.lua")
    test.eq(r.code, 0, r.stderr)
    test.ok(r.stdout:find("# `hello`", 1, true), r.stdout)
    test.ok(r.stdout:find("## `hello.greet`", 1, true), "every item, in full: " .. r.stdout)
    test.ok(r.stdout:find("- `name` `string` — who", 1, true), r.stdout)
    test.ok(not r.stdout:find("bye", 1, true), "only that file")
    -- Several.
    r = luna(dir, "hello.lua", "bye.lua")
    test.eq(r.code, 0, r.stderr)
    test.ok(r.stdout:find("# `hello`", 1, true) and r.stdout:find("# `bye`", 1, true), r.stdout)
    -- An existing file that is not named *.lua is a file, but LuaLS reads
    -- Lua files only: nothing to document, said with its name.
    assert(fs.write(dir .. "/script", HELLO))
    r = luna(dir, "script")
    test.eq(r.code, 1)
    test.ok(r.stderr:find("script: nothing to document", 1, true), r.stderr)
  end)
end)

test("files in a project: its settings, its other modules; a file outside the usual places", function()
  local r = luna(PROJECT .. "/src", "greet.lua")
  test.eq(r.code, 0, r.stderr)
  test.ok(r.stdout:find("# `greet`", 1, true), r.stdout)
  test.ok(not r.stdout:find("# `counter`", 1, true), r.stdout)
  -- From another directory, by path.
  r = luna(".", PROJECT .. "/src/user.lua")
  test.eq(r.code, 0, r.stderr)
  test.ok(r.stdout:find("# `User`", 1, true), r.stdout)
end)

test("a missing file is E0716 and names it; files with a name, or two names, are E0717", function()
  with_dir({ ["hello.lua"] = HELLO }, function(dir)
    local r = luna(dir, "helo.lua")
    test.eq(r.code, 1)
    test.ok(r.stderr:find("E0716", 1, true) and r.stderr:find("helo.lua", 1, true), r.stderr)
    r = luna(dir, "hello.lua", "greet.hello")
    test.ok(r.stderr:find("E0717", 1, true), r.stderr)
    r = luna(dir, "greet.hello", "fs.read")
    test.ok(r.stderr:find("E0717", 1, true), r.stderr)
  end)
  for _, code in ipairs({ "E0716", "E0717" }) do
    test.eq(assert(process.run({ LUNA, "--explain", code }, { clear_env = true })).code, 0, code)
  end
end)

test("files make a site of only them with -o", function()
  with_dir({ ["hello.lua"] = HELLO, ["bye.lua"] = BYE }, function(dir)
    local r = luna(dir, "hello.lua", "-o", dir .. "/site")
    test.eq(r.code, 0, r.stderr)
    local files = tree(dir .. "/site")
    test.ok(files["hello.html"], "the file's module")
    test.ok(files["hello.html"]:find('id="hello.greet"', 1, true))
    test.ok(not files["bye.html"], "not the other file's")
    test.ok(files["source/hello.lua.html"], "its source")
    -- A link to a module that is not in the site is text, never a dead link.
    r = luna(dir, "bye.lua", "-o", dir .. "/site2")
    test.eq(r.code, 0, r.stderr)
    local bye = tree(dir .. "/site2")["bye.html"]
    test.ok(bye and not bye:find('href="hello.html', 1, true), "no link to a page that is not there")
    -- Not a stale file of another build.
    r = luna(dir, "hello.lua", "bye.lua", "-o", dir .. "/site3")
    test.eq(r.code, 0, r.stderr)
    local both = tree(dir .. "/site3")
    test.ok(both["hello.html"] and both["bye.html"])
    test.ok(both["bye.html"]:find('href="hello.html', 1, true), "the link resolves when both are there")
  end)
end)

test("--check runs the examples of the files, and fails when one does not hold", function()
  with_dir({ ["hello.lua"] = HELLO }, function(dir)
    local r = luna(dir, "hello.lua", "--check")
    test.eq(r.code, 0, r.stdout .. r.stderr)
    test.ok(r.stdout:find("1 passed, 0 failed", 1, true), r.stdout)
    assert(fs.write(dir .. "/bad.lua", (HELLO:gsub('"hello Ann"', '"bye Ann"'):gsub("hello", "bad"))))
    r = luna(dir, "bad.lua", "--check")
    test.eq(r.code, 1, r.stdout .. r.stderr)
    test.ok(r.stdout:find("1 failed", 1, true), r.stdout)
  end)
end)

test("--serve of files: their pages, from memory", function()
  with_dir({ ["hello.lua"] = HELLO }, function(dir)
    local port = 20000 + (env.pid() + 37) % 20000
    local child = assert(process.spawn({ LUNA, "doc", "hello.lua", "--serve", "--port", tostring(port) }, {
      cwd = dir,
      clear_env = true,
      env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") },
      stdout = "pipe",
      stderr = "capture",
      group = true,
    }))
    local ok, err = pcall(function()
      local line = child:lines(300)()
      local served = assert(tonumber(line and line:match("localhost:(%d+)/")), tostring(line))
      local res = assert(client.fetch("http://127.0.0.1:" .. served .. "/hello.html", { timeout = 60 }))
      test.eq(res.status, 200)
      test.ok(res:text():find("hello.greet", 1, true))
    end)
    child:kill("TERM")
    if not child:wait(20) then
      process.kill(-child.pid, "KILL")
      child:wait()
    end
    if not ok then error(err, 0) end
  end)
end)

test("--annotate takes files anywhere", function()
  with_dir({ ["hello.lua"] = "local m = {}\n\n--- Doubles.\nfunction m.twice(x)\n  return x * 2\nend\n\nreturn m\n" },
    function(dir)
      local r = luna(dir, "--annotate", "hello.lua")
      test.eq(r.code, 0, r.stdout .. r.stderr)
      test.ok(r.stdout:find("annotation", 1, true), r.stdout)
    end)
end)
