-- `luna lint` (docs/specs/luna-lint.md): LuaLS's checks with luna's codes
-- and levels, Luna.toml's [lint], the flags, the output formats.
local codes = require("luna.cmd.diagnostics.codes")
local fs = require("@std.fs")
local json = require("@std.json")
local process = require("@std.process")
local test = require("@std.test")

local LUNA = os.getenv("LUNA") or assert(require("@std.env").executable())
local FIXTURES = assert(fs.absolute("tests/lint/fixtures"))

local function lint(dir, args)
    local cmd = {LUNA, "lint"}
    for _, a in ipairs(args or {}) do cmd[#cmd + 1] = a end
    return assert(process.run(cmd, {cwd = FIXTURES .. "/" .. dir, timeout = 120}))
end

test("codes, levels and exit code; ---@diagnostic silences one line", function()
    local r = lint("basic", {"--format", "short"})
    test.eq(r.code, 1)
    test.eq(r.stdout, table.concat({
        "main.lua:2:7: warning[L3001]: Unused local `unused`.",
        "main.lua:3:10: error[L1002]: Undefined field `raed`.",
        "main.lua:4:1: error[L1001]: Undefined global `prnt`.",
        "luna lint: 2 error(s), 1 warning(s) in 1 file(s)",
        "",
    }, "\n"))
end)

test("rustc's layout with the lint's name, group and explain", function()
    local r = lint("basic")
    test.ok(r.stdout:find("error[L1002]: Undefined field `raed`.\n  --> main.lua:3:10\n", 1, true), r.stdout)
    test.ok(r.stdout:find("= note: `undefined-field` (correctness): `luna --explain L1002`", 1, true), r.stdout)
end)

test("JSON lines", function()
    local r = lint("basic", {"--format", "json"})
    local first = json.decode(r.stdout:match("^[^\n]+"))
    test.eq({first.file, first.line, first.code, first.name, first.level}, {"main.lua", 2, "L3001", "unused-local", "warning"})
end)

test("flags: -A by code, -D warnings", function()
    local r = lint("basic", {"--format", "short", "-A", "L3001", "-A", "undefined-field"})
    test.eq(r.stdout, "main.lua:4:1: error[L1001]: Undefined global `prnt`.\nluna lint: 1 error(s), 0 warning(s) in 1 file(s)\n")
    r = lint("basic", {"--format", "short", "-D", "warnings", "-A", "correctness"})
    test.eq({r.code, r.stdout}, {1, "main.lua:2:7: error[L3001]: Unused local `unused`.\n"
        .. "luna lint: 1 error(s), 0 warning(s) in 1 file(s)\n"})
    r = lint("basic", {"-W", "unused-locals"})
    test.eq(r.code, 1)
    test.ok(r.stderr:find("unused-local", 1, true), r.stderr)
end)

test("a project: [lint] levels, globals, exclude, modules from the entry's directory", function()
    local r = lint("project", {"--format", "short"})
    test.eq({r.code, r.stdout}, {0, "src/main.lua:4:1: warning[L1001]: Undefined global `missing`.\n"
        .. "luna lint: 0 error(s), 1 warning(s) in 1 file(s)\n"})
end)

test("a clean program", function()
    local r = lint("clean")
    test.eq({r.code, r.stdout}, {0, "luna lint: 0 error(s), 0 warning(s) in 0 file(s)\n"})
end)

test("--list: every lint with its group and level", function()
    local r = lint("clean", {"--list"})
    local count = 0
    for _, entry in ipairs(codes.all()) do
        if entry.kind == "lint" then
            count = count + 1
            test.ok(r.stdout:find(entry.code .. "  " .. entry.name, 1, true), entry.code)
        end
    end
    test.ok(count >= 63, count)
end)
