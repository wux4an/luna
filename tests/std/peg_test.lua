-- @std.peg (docs/specs/std-peg.md): LPeg's own test suite (test.lua from
-- the release, fetched into build/testdata/ through scripts/deps.lock and
-- run from the repository root with `require "lpeg"` and `require "re"`
-- answered by @std.peg), and grammars written with the API.
local fs = require("@std.fs")
local peg = require("@std.peg")
local test = require("@std.test")

test("LPeg's own test suite", function()
    local source = assert(fs.read("build/testdata/lpeg/test.lua"), "LPeg's tests missing: build with xmake, run from the root")
    -- Its first line is a shebang, which Lua's loadstring does not accept.
    local chunk = assert(loadstring(source:gsub("^#[^\n]*", ""), "@lpeg/test.lua"))
    local printed = {}
    -- A copy of the globals (the suite looks some up with rawget).
    local sandbox = {}
    for k, v in pairs(_G) do sandbox[k] = v end
    local overrides = {
        require = function(name)
            if name == "lpeg" then return peg end
            if name == "re" then return peg.re end
            return require(name)
        end,
        print = function(...)
            local parts = {}
            for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
            printed[#printed + 1] = table.concat(parts, "\t")
        end,
    }
    for k, v in pairs(overrides) do sandbox[k] = v end
    sandbox._G = sandbox
    setfenv(chunk, sandbox)
    chunk()
    test.eq(printed[#printed], "OK", "the suite reaches its end")
end)

test("grammars and captures", function()
    local P, R, S, C, Ct, V = peg.P, peg.R, peg.S, peg.C, peg.Ct, peg.V
    local number = C(R("09") ^ 1) / tonumber
    local list = Ct(number * ("," * number) ^ 0)
    test.eq(list:match("1,2,3"), {1, 2, 3})
    local space = S(" \t") ^ 0
    local arith = P({
        "exp",
        exp = V("term") * (space * C(S("+-")) * space * V("term")) ^ 0 / function(a, ...)
            local args = {...}
            for i = 1, #args, 2 do a = args[i] == "+" and a + args[i + 1] or a - args[i + 1] end
            return a
        end,
        term = number + "(" * space * V("exp") * space * ")",
    })
    test.eq(arith:match("10 - (2 + 3) + 1"), 6)
    test.eq(peg.re.match("hello world", "{%a+} ' ' {%a+}"), "hello")
    test.eq({peg.re.match("hello world", "{%a+} ' ' {%a+}")}, {"hello", "world"})
    test.eq(peg.re.gsub("a-b-c", "'-'", "+"), "a+b+c")
    local date = peg.re.compile("{:y: %d^4 :} '-' {:m: %d^2 :}", nil)
    test.eq(peg.Ct(date):match("2026-10"), {y = "2026", m = "10"})
    test.ok(peg.version:match("^LPeg 1%.1"), peg.version)
end)

test("no globals, and the alias", function()
    test.eq({rawget(_G, "lpeg"), rawget(_G, "re"), rawget(_G, "_ENV")}, {nil, nil, nil})
    test.eq(package.loaded.lpeg, nil)
    test.ok(require("std.peg") == peg)
end)
