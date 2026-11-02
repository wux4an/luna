-- LuaLS compiled by luna (internals/specs/luals.md): installed next to luna in
-- lib/luna/tools/luals/, it runs with an empty environment, checks, and
-- runs luna's own scripts with its formatter.
-- binaries.sh: skip (drives the installed LuaLS, not a module)
local fs = require("@std.fs")
local json = require("@std.json")
local process = require("@std.process")
local test = require("@std.test")

-- The prefix luna finds for itself (it walks up from its directory): the
-- test runs in a child of the luna under test.
local PREFIX = require("luna.internal").prefix()
local HOME = PREFIX .. "/lib/luna/tools/luals"
local LUALS = HOME .. "/bin/lua-language-server"
local DIR = assert(fs.temp_dir())

local function run(argv)
  local cmd = { LUALS }
  for _, a in ipairs(argv) do cmd[#cmd + 1] = a end
  return assert(process.run(cmd, { clear_env = true }))
end

test("installed with its Lua, its locales and its meta", function()
  for _, path in ipairs({ "bin/lua-language-server", "bin/main.lua", "main.lua", "changelog.md", "LICENSE",
    "script/cli/check.lua", "locale/es-419/script.lua", "locale/zh-cn/script.lua",
    "meta/template/basic.lua" }) do
    test.ok(fs.is_file(HOME .. "/" .. path), path)
  end
  test.ok(not fs.exists(HOME .. "/meta/3rd"), "meta/3rd is left out")
end)

test("--version, with nothing from the environment", function()
  local r = run({ "--version" })
  test.eq({ r.code, r.stdout }, { 0, "3.19.2\n" })
end)

test("--check reports a planted type error", function()
  local logs = DIR .. "/log"
  local r = run({ "--check=" .. assert(fs.absolute("tests/luals/fixtures/typed")), "--check_format=json",
    "--logpath=" .. logs, "--metapath=" .. DIR .. "/meta" })
  test.eq(r.code, 1, r.stdout .. r.stderr)
  local report = assert(json.decode(assert(fs.read(logs .. "/check.json"))))
  local codes = {}
  for _, diagnostics in pairs(report) do
    for _, d in ipairs(diagnostics) do codes[#codes + 1] = d.code .. ":" .. (d.range.start.line + 1) end
  end
  test.eq(codes, { "param-type-mismatch:5" })
end)

-- --check with luna's settings (luna.cmd.lib.luals: the same as `luna lint`),
-- what luna's default levels keep (luna's own lints run whatever their
-- level, and luna lint drops the ones at allow, as the doc group's).
local function check(dir, paths)
  local codes = {}
  local levels = require("luna.cmd.lint.levels").resolve()
  for _, d in ipairs(assert(require("luna.cmd.lib.luals").check(dir, { paths = paths }))) do
    if levels[d.code] ~= "allow" then codes[#codes + 1] = d.code .. ":" .. d.line end
  end
  table.sort(codes)
  return codes
end

test("@std is known by both of its names", function()
  -- std-alias: luna's own lint, on the alias the fixture uses.
  test.eq(check("tests/luals/fixtures/std"), { "param-type-mismatch:5", "std-alias:4", "undefined-field:5" })
end)

test("std.x never reaches an internal part, nor outside the library", function()
  -- The plugin's ResolveRequire, called inside LuaLS with its own modules.
  local script = DIR .. "/resolve.lua"
  assert(fs.write(script, ([[
package.path = %q .. "/script/?.lua;" .. %q .. "/script/?/init.lua;" .. package.path
local env = setmetatable({}, {__index = _G})
assert(loadfile(%q, "t", env))()
for _, name in ipairs({"std.json", "std.compress.gzip", "std.http.internal.h2", "std.fs/../../luna/plugin",
                       "std.fs.", "json"}) do
    local found = env.ResolveRequire(nil, name)
    io.write(name, "=", found and found[1]:gsub("%%%%40", "@"):match("library/(.*)$") or "nil", "\n")
end
]]):format(HOME, HOME, HOME .. "/luna/plugin.lua")))
  local r = run({ script })
  test.eq({ r.code, r.stdout }, { 0, table.concat(
    { "std.json=@std/json.lua", "std.compress.gzip=@std/compress/gzip.lua",
      "std.http.internal.h2=nil", "std.fs/../../luna/plugin=nil", "std.fs.=nil", "json=nil", "" }, "\n") }, r.stderr)
end)

test("a project's modules resolve as luna run finds them", function()
  -- The entry is src/main.lua: modules are src/?.lua and src/lib/?.lua.
  test.eq(check("tests/luals/fixtures/project", { "src/?.lua", "src/lib/?.lua" }), { "param-type-mismatch:4" })
end)

test("the library holds every @std module and its parts", function()
  for _, path in ipairs({ "@std/fs.lua", "@std/json.lua", "@std/cli.lua", "@std/cli/internal/locales.lua",
    "@std/compress/gzip.lua", "@std/sql/internal/schema.lua", "@std/i18n/internal/plural.lua" }) do
    test.ok(fs.is_file(HOME .. "/luna/library/" .. path), path)
  end
end)

test("a script runs inside it, with its formatter", function()
  local script = DIR .. "/format.lua"
  assert(fs.write(script, 'local cf = require "code_format"\n'
    .. 'local ok, out = cf.format("x.lua", "local   a={1,2 ,3}\\n", {})\n'
    .. 'io.write(tostring(ok), "|", out)\n'))
  local r = run({ script })
  test.eq({ r.code, r.stdout }, { 0, "true|local a = { 1, 2, 3 }\n" })
end)

test("no path of this machine reaches the binary", function()
  local bytes = assert(fs.read(LUALS))
  test.ok(not bytes:find(PREFIX, 1, true), PREFIX)
end)

-- The other targets (`xmake luals <arch>`), under qemu: a script inside
-- the binary drives every native part (code_format, bee.lua, lpeglabel);
-- LuaLS's own Lua is the same on every target. Each binary runs in a copy
-- of the install's layout. `--check` is not used: it spawns itself, which
-- qemu without binfmt cannot follow.
local CROSS_SCRIPT = [[
local cf = require "code_format"
local fs = require "bee.filesystem"
local lpeg = require "lpeglabel"
local ok, out = cf.format("x.lua", "local   a={1,2 ,3}\n", {})
local names = 0
for _ in fs.pairs(fs.path(arg[1])) do names = names + 1 end
io.write(tostring(ok), "|", out, "|", tostring(names > 0), "|", tostring(lpeg.match(lpeg.R("az") ^ 1, "luna")))
]]
for _, triple in ipairs({ "aarch64-unknown-linux-musl", "riscv64-unknown-linux-musl" }) do
  local binary = "build/luals/" .. triple .. "/lua-language-server"
  local arch = triple:match("^[^-]+")
  -- tests/luals/run.sh passes where qemu is (the tests have no PATH).
  local found = os.getenv("QEMU_" .. arch:upper())
  local reason = not fs.is_file(binary) and ("no " .. binary .. ": xmake luals " .. arch)
    or not (found and found ~= "") and ("no qemu-" .. arch)
  if reason then
    test.skip(("%s under qemu (%s)"):format(triple, reason), function() end)
  else
    test(triple .. " under qemu", function()
      local root = DIR .. "/" .. triple
      assert(fs.mkdir(root .. "/bin", { parents = true }))
      assert(fs.copy(binary, root .. "/bin/lua-language-server"))
      assert(fs.copy(HOME .. "/bin/main.lua", root .. "/bin/main.lua"))
      assert(fs.write(root .. "/s.lua", CROSS_SCRIPT))
      local r = assert(process.run({ found, root .. "/bin/lua-language-server", root .. "/s.lua", root },
        { clear_env = true }))
      test.eq({ r.code, r.stdout }, { 0, "true|local a = { 1, 2, 3 }\n|true|5" }, r.stderr)
    end)
  end
end

fs.remove(DIR, { recursive = true })
