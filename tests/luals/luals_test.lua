-- LuaLS compiled by luna (docs/specs/luals.md): installed next to luna in
-- lib/luna/tools/luals/, it runs with an empty environment, checks, and
-- runs luna's own scripts with its formatter.
-- binaries.sh: skip (drives the installed LuaLS, not a module)
local env = require("@std.env")
local fs = require("@std.fs")
local json = require("@std.json")
local process = require("@std.process")
local test = require("@std.test")

local LUNA = os.getenv("LUNA") or assert(env.executable())
local PREFIX = assert(fs.absolute(LUNA)):match("^(.*)/[^/]*$")
local HOME = PREFIX .. "/lib/luna/tools/luals"
local LUALS = HOME .. "/bin/lua-language-server"
local DIR = assert(fs.temp_dir())

local function run(argv)
    local cmd = {LUALS}
    for _, a in ipairs(argv) do cmd[#cmd + 1] = a end
    return assert(process.run(cmd, {clear_env = true}))
end

test("installed with its Lua, its locales and its meta", function()
    for _, path in ipairs({"bin/lua-language-server", "bin/main.lua", "main.lua", "changelog.md", "LICENSE",
                           "script/cli/check.lua", "locale/es-419/script.lua", "locale/zh-cn/script.lua",
                           "meta/template/basic.lua"}) do
        test.ok(fs.is_file(HOME .. "/" .. path), path)
    end
    test.ok(not fs.exists(HOME .. "/meta/3rd"), "meta/3rd is left out")
end)

test("--version, with nothing from the environment", function()
    local r = run({"--version"})
    test.eq({r.code, r.stdout}, {0, "3.19.2\n"})
end)

test("--check reports a planted type error", function()
    local logs = DIR .. "/log"
    local r = run({"--check=" .. assert(fs.absolute("tests/luals/fixtures/typed")), "--check_format=json",
        "--logpath=" .. logs, "--metapath=" .. DIR .. "/meta"})
    test.eq(r.code, 1, r.stdout .. r.stderr)
    local report = assert(json.decode(assert(fs.read(logs .. "/check.json"))))
    local codes = {}
    for _, diagnostics in pairs(report) do
        for _, d in ipairs(diagnostics) do codes[#codes + 1] = d.code .. ":" .. (d.range.start.line + 1) end
    end
    test.eq(codes, {"param-type-mismatch:5"})
end)

test("a script runs inside it, with its formatter", function()
    local script = DIR .. "/format.lua"
    assert(fs.write(script, 'local cf = require "code_format"\n'
        .. 'local ok, out = cf.format("x.lua", "local   a={1,2 ,3}\\n", {})\n'
        .. 'io.write(tostring(ok), "|", out)\n'))
    local r = run({script})
    test.eq({r.code, r.stdout}, {0, "true|local a = { 1, 2, 3 }\n"})
end)

test("no path of this machine reaches the binary", function()
    local bytes = assert(fs.read(LUALS))
    test.ok(not bytes:find(PREFIX, 1, true), PREFIX)
end)

fs.remove(DIR, {recursive = true})
