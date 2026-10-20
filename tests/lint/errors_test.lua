-- A running program's errors with their codes (docs/specs/luna-lint.md):
-- one program per code of E01 (syntax) and E02 (runtime), run with
-- `luna run`; luna prints `error[<code>]` and the source line.
local codes = require("luna.cmd.diagnostics.codes")
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")

local LUNA = os.getenv("LUNA") or assert(require("@std.env").executable())
local DIR = assert(fs.temp_dir())

local many_locals = {}
for i = 1, 201 do many_locals[i] = "a" .. i end
local many_upvalues = {}
for i = 1, 61 do many_upvalues[i] = "local u" .. i .. " = " .. i end

local CASES = {
    E0101 = "local x = 1 +* 2\n",
    E0102 = "if true then\n  print(1)\n",
    E0103 = 'print("hello)\n',
    E0104 = "--[[ a comment\nlocal x = 1\n",
    E0105 = "local size = 3x\n",
    E0106 = 'local s = "\\300"\n',
    E0107 = "local f = print\n(f)(1)\n",
    E0108 = "local function f(a) return ... end\n",
    E0109 = "if true then break end\n",
    E0110 = "local " .. table.concat(many_locals, ", ") .. "\n",
    E0111 = table.concat(many_upvalues, "\n") .. "\nlocal function f() return u1"
        .. ("+u%d"):rep(60):format(unpack((function() local t = {} for i = 2, 61 do t[#t + 1] = i end return t end)()))
        .. " end\n",
    E0112 = "local x = " .. ("("):rep(300) .. "1" .. (")"):rep(300) .. "\n",
    E0201 = 'prnit("hello")\n',
    E0202 = 'local n = 1\nn("x")\n',
    E0203 = "local config = {}\nprint(config.server.port)\n",
    E0204 = 'local fs = require("@std.fs")\nfs.raed("x")\n',
    E0205 = "local t = {}\nt.n = t.n + 1\n",
    E0206 = 'local n = "ten" + 1\n',
    E0207 = 'local name\nprint("hello " .. name)\n',
    E0208 = 'if "12" > 10 then end\n',
    E0209 = "local t = {}\nt[nil] = 1\n",
    E0210 = "table.insert(nil, 1)\n",
    E0211 = "local function f() return 1 + f() end\nf()\n",
    E0212 = "local co = coroutine.wrap(function()\n  table.sort({3, 1, 2}, function(a, b) coroutine.yield() return a < b end)\nend)\nco()\n",
    E0213 = "assert(false)\n",
    E0214 = '("a.b"):find("[.")\n',
    E0215 = 'print(string.format("%y", 1))\n',
    E0216 = 'local f = io.open("/dev/null")\nf:close()\nf:read("*a")\n',
    E0218 = "local co = coroutine.create(function() end)\ncoroutine.resume(co)\nassert(coroutine.resume(co))\n",
    E0219 = "for i = 1, {} do end\n",
    E0220 = 'local async = require("@std.async")\nlocal ch = async.channel()\n'
        .. "local function iter() return ch:receive() end\n"
        .. "async.spawn(function() for x in iter do end end):wait()\n",
    E0221 = 'local int64 = require("@std.int64")\nif int64(1) < 10 then end\n',
    E0222 = "local count = 3\nprint(count.value)\n",
    E0299 = 'error("boom")\n',
}

-- Codes without a program here, and why.
local WITHOUT = {
    E0199 = "no Lua 5.1 syntax message falls outside the known ones (classify's unit test covers it)",
    E0217 = "running out of memory takes too long for a test",
    E0113 = "newer syntax is found by luna lint (LuaLS with Lua 5.1), not by the parser's message",
}

local function run(code, source)
    local path = DIR .. "/" .. code .. ".lua"
    assert(fs.write(path, source))
    return assert(process.run({LUNA, "run", path}, {clear_env = true, timeout = 60}))
end

for code, source in pairs(CASES) do
    test(code .. " " .. codes.get(code).name, function()
        local r = run(code, source)
        test.eq(r.code, 1)
        test.ok(r.stderr:find("^error%[" .. code .. "%]: "), r.stderr)
        test.ok(r.stderr:find("--> " .. code .. ".lua:", 1, true), r.stderr)
        test.ok(r.stderr:find("`luna --explain " .. code .. "`", 1, true), r.stderr)
    end)
end

test("every E01 and E02 code has a program, or a reason", function()
    local missing = {}
    for _, entry in ipairs(codes.all()) do
        if entry.code:match("^E0[12]") and not CASES[entry.code] and not WITHOUT[entry.code] then
            missing[#missing + 1] = entry.code
        end
    end
    test.eq(missing, {})
end)

test("the whole error: code, location, the line with the span, the note, the traceback", function()
    local r = run("whole", 'local fs = require("@std.fs")\n\nlocal function load(path)\n    return fs.raed(path)\nend\n\nload("x")\n')
    test.eq(r.stderr, table.concat({
        "error[E0204]: attempt to call field 'raed' (a nil value)",
        "  --> whole.lua:4:15",
        "   |",
        " 4 |     return fs.raed(path)",
        "   |               ^^^^",
        "   |",
        "   = note: `luna --explain E0204`",
        "stack traceback:",
        "\twhole.lua:4: in function 'load'",
        "\twhole.lua:7: in main chunk",
        "",
    }, "\n"))
end)

test("a script that cannot be opened keeps its plain message", function()
    local r = assert(process.run({LUNA, "run", DIR .. "/nope.lua"}, {clear_env = true}))
    test.ok(r.stderr:find("^luna: cannot open "), r.stderr)
end)

fs.remove(DIR, {recursive = true})
