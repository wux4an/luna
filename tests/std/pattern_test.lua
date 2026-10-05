-- @std.pattern (docs/specs/std-pattern.md): the syntax, options, errors,
-- linear time, and agreement with fs.glob on tests/std/pattern_data/
-- (run from the repository root).
local fs = require("@std.fs")
local pattern = require("@std.pattern")
local test = require("@std.test")

local DATA = "tests/std/pattern_data"
local CASES = dofile("tests/std/pattern_cases.lua")

test("the syntax", function()
    local cases = {
        {"*.c", "a.c", true}, {"*.c", "src/a.c", false}, {"*", "", true}, {"a*", "a", true},
        {"?.c", "ñ.c", true}, {"?", "🌙", true}, {"??", "🌙", false},
        {"[a-c]x", "bx", true}, {"[!a-c]x", "bx", false}, {"[^a-c]x", "dx", true}, {"[]]", "]", true},
        {"[ñ-ó]", "ò", true}, {"[a\\-]", "-", true},
        {"**", "a/b/c", true}, {"a/**", "a", true}, {"a/**", "a/b/c", true}, {"**/x", "x", true},
        {"a/**/b", "a/b", true}, {"a/**/b", "a/x/y/b", true}, {"a/**/b", "a/x/y/c", false},
        {"{a,b/{c,d}}", "b/d", true}, {"{a,b/{c,d}}", "b", false}, {"x{,y}z", "xz", true}, {"x{,y}z", "xyz", true},
        {"\\*", "*", true}, {"\\*", "a", false}, {"\\{a\\}", "{a}", true},
        {"*", ".hidden", false}, {".*", ".hidden", true}, {"**/x", ".a/x", false}, {"a/*", "a/.b", false},
    }
    for _, c in ipairs(cases) do
        test.eq(pattern.match(c[1], c[2]), c[3], ("%s ~ %s"):format(c[1], c[2]))
    end
end)

test("options: hidden, case", function()
    test.ok(pattern.match("*", ".x", {hidden = true}) and pattern.match("**/x", ".a/x", {hidden = true}))
    test.ok(pattern.match("A*.TXT", "abc.txt", {case = false}) and not pattern.match("A*", "abc"))
    test.ok(pattern.match("[A-C]", "b", {case = false}))
end)

test("compile, filter, escape", function()
    local tests = assert(pattern.compile("tests/**/*_test.lua"))
    test.ok(tests:match("tests/std/fs_test.lua") and not tests:match("src/x.lua"))
    test.eq(tostring(tests), "pattern tests/**/*_test.lua")
    test.eq(pattern.filter({"a.md", "b.lua", "c.md"}, "*.md"), {"a.md", "c.md"})
    test.eq(pattern.escape("a*b?[c]{d}\\"), "a\\*b\\?\\[c\\]\\{d\\}\\\\")
    for _, s in ipairs({"a*b", "[x]", "{y,z}", "q\\r", "plain"}) do
        test.ok(pattern.match(pattern.escape(s), s), s)
    end
end)

test("invalid patterns", function()
    for _, c in ipairs({{"a[", "an unclosed ["}, {"{a", "an unclosed {"}, {"a}", "a } without {"},
        {"a**", "** that is not a whole component"}, {"a\\", "a trailing \\"}, {"[a/b]", "a / inside [...]"}}) do
        local m, err, code = pattern.compile(c[1])
        test.eq({m, code}, {nil, "invalid"}, c[1])
        test.ok(err:find(c[2], 1, true), err)
    end
    test.raises(function() pattern.match("a[", "a") end, "an unclosed [")
    test.eq(select(3, pattern.compile(("{a,b}"):rep(11))), "invalid", "more than 1024 alternatives")
end)

test("linear time on pathological patterns", function()
    local subject = ("a"):rep(500)
    local start = os.clock()
    test.eq(pattern.match(("*a"):rep(30) .. "*b", subject), false)
    test.ok(os.clock() - start < 1, "took " .. (os.clock() - start) .. " s")
end)

test("the same answers as fs.glob on a real tree", function()
    local files = {}
    for _, p in ipairs(assert(fs.glob(DATA .. "/**", {hidden = true}))) do
        if fs.is_file(p) then files[#files + 1] = p:sub(#DATA + 2) end
    end
    test.eq(#files, 10)
    for _, case in ipairs(CASES) do
        local glob, expected = case[1], case[2]
        test.eq(pattern.filter(files, glob), expected, "pattern " .. glob)
        local found = {}
        for _, p in ipairs(assert(fs.glob(DATA .. "/" .. glob))) do
            if fs.is_file(p) then found[#found + 1] = p:sub(#DATA + 2) end
        end
        test.eq(found, expected, "fs.glob " .. glob)
    end
end)

test("the alias", function()
    test.ok(require("std.pattern") == pattern)
end)
