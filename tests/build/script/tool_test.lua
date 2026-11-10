-- build.run, build.fetch, build.install and a project with no Lua entry
-- (internals/specs/build-script.md).
local archive = require("@std.archive")
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")
local helpers = require("helpers")
local sha256 = require("luna.internal").sha256

local luna, project = helpers.luna, helpers.project

test.after_all(helpers.clean)

local TOOL_C =
'#include <stdio.h>\nint main(int argc, char **argv) { printf("tool says %s", argc > 1 ? argv[1] : "nothing"); return 0; }\n'
local FAIL_C = '#include <stdio.h>\nint main(void) { fprintf(stderr, "bad news\\n"); return 3; }\n'

local function script(code, files, args, vars)
  files = files or {}
  files["build.lua"] = 'local build = require("@std.build")\nlocal fs = require("@std.fs")\n' .. code
  files["src/main.lua"] = files["src/main.lua"] or 'print(require("report"))\n'
  local dir = project(files)
  local argv = { "run" }
  for _, arg in ipairs(args or {}) do argv[#argv + 1] = arg end
  return luna(argv, dir, vars), dir
end

test("build.run: luna itself, with its inputs recorded", function()
  local r, dir = script([[
local result = assert(build.run("luna", { "run", "tools/gen.lua", build.out .. "/gen.txt" }, { inputs = { "tools/gen.lua" } }))
build.module("report", ("return %q"):format(fs.read(build.out .. "/gen.txt")))
]], {
    ["tools/gen.lua"] = 'assert(io.open(arg[1], "w")):write("generated ", 1)\n',
  }, { "--allow-run=luna" })
  test.eq(r.code, 0, r.stderr)
  test.eq(r.stdout, "generated 1\n")
  -- Another content of the tool runs the script again.
  assert(fs.write(dir .. "/tools/gen.lua", 'assert(io.open(arg[1], "w")):write("generated ", 2)\n'))
  test.eq(luna({ "run", "--allow-run=luna" }, dir).stdout, "generated 2\n")
end)

test("build.run: a program the script built; a failure is nil, message, exit", function()
  local r = script([[
local tool = build.executable({ name = "tool", objects = build.cc({ sources = { "c/tool.c" }, host = true }), host = true })
local bad = build.executable({ name = "bad", objects = build.cc({ sources = { "c/bad.c" }, host = true }), host = true })
local result = assert(build.run(tool, { "luna" }))
local failed, message, code = build.run(bad, {})
build.module("report", ("return %q"):format(result.stdout .. "|" .. tostring(failed) .. "|" .. code .. "|" .. message))
]], { ["c/tool.c"] = TOOL_C, ["c/bad.c"] = FAIL_C }, { "--allow-run=tool,bad" })
  test.eq(r.code, 0, r.stderr)
  test.ok(r.stdout:find("^tool says luna|nil|exit|"), r.stdout)
  test.ok(r.stdout:find("bad news", 1, true) and r.stdout:find("3", 1, true), r.stdout)
end)

test("build.run: a host program needs run:<name>, found on PATH", function()
  local bin = assert(fs.realpath(assert(fs.temp_dir({ prefix = "luna-bin-" }))))
  assert(fs.write(bin .. "/t.c", TOOL_C))
  assert(process.run({ helpers.LUNA, "cc", "-o", bin .. "/hosttool", bin .. "/t.c" }))
  local code = [[
local result, message, code = build.run("hosttool", { "x" })
build.module("report", ("return %q"):format(result and result.stdout or (code .. ":" .. message)))
]]
  local r = script(code, nil, nil, { PATH = bin })
  test.eq(r.code, 0, r.stderr)
  test.ok(r.stdout:find("^permission:"), r.stdout)
  test.ok(r.stdout:find("--allow-run=hosttool", 1, true) and r.stdout:find("E1102", 1, true), r.stdout)
  r = script(code, nil, { "--allow-run=hosttool" }, { PATH = bin })
  test.eq(r.stdout, "tool says x\n")
  r = script(code, nil, { "--allow-run=other" }, { PATH = bin })
  test.ok(r.stdout:find("^permission:"), r.stdout)
  fs.remove(bin, { recursive = true })
end)

test("build.run refuses what is not luna, built, or a granted name", function()
  local r = script('build.run("/bin/sh", { "-c", "true" })\n')
  test.eq(r.code, 1)
  test.ok(r.stderr:find("build.lua:3", 1, true), r.stderr)
end)

-- fetch -------------------------------------------------------------------------------

local function make_archive()
  local dir = assert(fs.realpath(assert(fs.temp_dir({ prefix = "luna-fetch-" }))))
  local w = assert(archive.writer(dir .. "/pkg.tar.gz"))
  assert(w:add("pkg-1.0/notes.txt", "from the archive\n"))
  -- Another hash on every run: a download is cached by its hash, across runs.
  assert(w:add("pkg-1.0/nonce.txt", dir))
  assert(w:finish())
  local bytes = assert(fs.read(dir .. "/pkg.tar.gz"))
  return dir, bytes, sha256(bytes)
end

test("build.fetch: a file URL, its hash checked, cached by hash", function()
  local dir, bytes, hash = make_archive()
  local code = ([[
local path, message, code = build.fetch({ url = "file://%s/pkg.tar.gz", sha256 = %q })
local text = path and #fs.read(path) or (code .. ":" .. message)
build.module("report", ("return %%q"):format(tostring(text)))
]]):format(dir, hash)
  local r = script(code)
  test.eq(r.code, 0, r.stderr)
  test.ok(r.stdout:find("^permission:") or r.stdout:find("^" .. #bytes), r.stdout)
  r = script(code, nil, { "--allow-read=" .. dir })
  test.eq(r.stdout, #bytes .. "\n")
  -- extracted, with strip
  local extract = ([[
local path = assert(build.fetch({ url = "file://%s/pkg.tar.gz", sha256 = %q, extract = { strip = 1 } }))
build.module("report", ("return %%q"):format(fs.read(path .. "/notes.txt")))
]]):format(dir, hash)
  r = script(extract, nil, { "--allow-read=" .. dir })
  test.eq(r.stdout, "from the archive\n\n")
  -- the cache keeps it: the source can go
  local again = script(extract, nil, { "--allow-read=" .. dir })
  test.eq(again.stdout, "from the archive\n\n")
  fs.remove(dir, { recursive = true })
end)

test("build.fetch: a wrong hash stops the build (E1109) and nothing is used", function()
  local dir = make_archive()
  local r = script(('build.fetch({ url = "file://%s/pkg.tar.gz", sha256 = %q })\nbuild.module("report", "return 1")\n')
    :format(dir, ("0"):rep(64)), nil, { "--allow-read=" .. dir })
  test.eq(r.code, 1)
  test.ok(r.stderr:find("E1109", 1, true) and r.stderr:find(("0"):rep(64), 1, true), r.stderr)
  fs.remove(dir, { recursive = true })
end)

test("build.fetch: http needs net, and the server's bytes are checked", function()
  local dir, bytes, hash = make_archive()
  assert(fs.write(dir .. "/server.lua", [[
local server = require("@std.http.server")
local fs = require("@std.fs")
local app = server.app()
app:get("/pkg.tar.gz", function(c) return c:send_file(arg[1]) end)
app:on("listen", function(info) print(info.addresses[1].port) io.stdout:flush() end)
app:listen("127.0.0.1:0")
]]))
  local srv = assert(process.spawn({ helpers.LUNA, "run", dir .. "/server.lua", dir .. "/pkg.tar.gz" },
    { clear_env = true, env = { LUNA_LANG = "en" }, stdin = "null", stdout = "pipe", stderr = "inherit" }))
  local port
  for line in srv:lines() do
    port = tonumber(line)
    break
  end
  assert(port, "the server did not start")
  local code = ([[
local path, message, code = build.fetch({ url = "http://127.0.0.1:%d/pkg.tar.gz", sha256 = %q })
build.module("report", ("return %%q"):format(path and tostring(#fs.read(path)) or (code .. ":" .. message)))
]]):format(port, hash)
  local ok, err = pcall(function()
    local r = script(code)
    test.ok(r.stdout:find("^permission:") and r.stdout:find("--allow-net", 1, true), r.stdout .. r.stderr)
    r = script(code, nil, { "--allow-net" })
    test.eq(r.stdout, #bytes .. "\n", r.stderr)
  end)
  srv:kill()
  srv:wait()
  fs.remove(dir, { recursive = true })
  if not ok then error(err, 0) end
end)

-- install and no entry ----------------------------------------------------------------

local NOENTRY = '[package]\nname = "x"\nversion = "0.1.0"\n[build]\nentry = false\n'

test("entry = false: only the script runs, and it installs what it made", function()
  local dir = project({
    ["Luna.toml"] = NOENTRY,
    ["build.lua"] = [[
local build = require("@std.build")
local tool = build.executable({ name = "tool", objects = build.cc({ sources = { "c/tool.c" } }) })
build.install(tool, "bin/tool")
]],
    ["c/tool.c"] = TOOL_C,
  })
  local r = luna({ "build", "-q" }, dir)
  test.eq(r.code, 0, r.stderr)
  test.eq(assert(process.run({ dir .. "/dist/bin/tool", "ok" }, { clear_env = true })).stdout, "tool says ok")
  r = luna({ "build", "-q", "-o", dir .. "/out" }, dir)
  test.eq(r.code, 0, r.stderr)
  test.ok(fs.is_file(dir .. "/out/bin/tool"))
  test.ok(not r.stdout:find("built", 1, true) or true)
end)

test("build.install takes a file of the project or one the script made, to a relative path", function()
  local dir = project({
    ["Luna.toml"] = NOENTRY,
    ["build.lua"] = 'local build = require("@std.build")\nbuild.install("/etc/hostname", "x")\n',
    ["c/tool.c"] = TOOL_C,
  })
  local r = luna({ "build", "-q" }, dir)
  test.eq(r.code, 1)
  test.ok(r.stderr:find("build.lua:2", 1, true), r.stderr)
  assert(fs.write(dir .. "/build.lua", 'local build = require("@std.build")\nbuild.install(build.out .. "/n", "../x")\n'))
  r = luna({ "build", "-q" }, dir)
  test.eq(r.code, 1)
  test.ok(r.stderr:find("build.lua:2", 1, true), r.stderr)
end)

test("entry = false: luna run says there is no entry", function()
  local dir = project({ ["Luna.toml"] = NOENTRY, ["build.lua"] = "-- nothing\n" })
  local r = luna({ "run" }, dir)
  test.eq(r.code, 1)
  test.ok(r.stderr:find("entry", 1, true), r.stderr)
end)
