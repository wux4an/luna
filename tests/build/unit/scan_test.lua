-- luna.cmd.test.scan: whether a test file calls test.only, found on its tokens.
local discover = require("luna.cmd.test.discover")
local scan = require("luna.cmd.test.scan")
local test = require("@std.test")

test.each({
    {name = "a call", source = 'local test = require("@std.test")\ntest.only("x", f)', only = true},
    {name = "the std. alias and another local name", source = 'local t = require "std.test"\nt.only("x", f)', only = true},
    {name = "no only", source = 'local test = require("@std.test")\ntest("x", f)', only = false},
    {name = "in a string", source = 'local test = require("@std.test")\nlocal s = "test.only(1)"', only = false},
    {name = "in comments", source = 'local test = require("@std.test")\n-- test.only(x)\n--[[ test.only ]]', only = false},
    {name = "in a long string", source = 'local test = require("@std.test")\nlocal s = [==[test.only]==]', only = false},
    {name = "another table's only", source = 'local test = require("@std.test")\nopts.only = true', only = false},
    {name = "a shebang line", source = '#!/usr/bin/env luna\nlocal test = require("@std.test")\ntest.only("x", f)',
     only = true},
}, function(case)
    test.eq(scan.uses_only(case.source), case.only)
end)

test("tokens skip strings with escapes and keep symbols", function()
    local kinds = {}
    for _, token in ipairs(scan.tokens('a.b("x\\"y", 1.5e3) ~= ...')) do kinds[#kinds + 1] = token[1] end
    test.eq(kinds, {"name", ".", "name", "(", "string", ",", "number", ")", "~=", "..."})
end)

test("bench files are not test files", function()
    test.eq({discover.is_bench("json_bench.lua"), discover.is_bench("bench_json.lua"),
             discover.is_bench("bench_test.lua"), discover.is_test("bench_test.lua")}, {true, true, false, true})
end)
