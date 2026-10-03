-- @std.utf8 (docs/specs/std-utf8.md): Lua 5.3's utf8 tests (utf8.lua)
-- adapted to Lua 5.1, Markus Kuhn's UTF-8 stress test, and the additions.
local utf8 = require("@std.utf8")
local test = require("@std.test")

local justone = "^" .. utf8.charpattern .. "$"

-- The number of characters, counting lead bytes.
local function len(s)
    return #string.gsub(s, "[\128-\191]", "")
end

-- Lua 5.3's check(s, t): `t` is the list of codepoints of `s`.
local function check(s, t)
    local l = utf8.len(s)
    test.ok(#t == l and len(s) == l, "len")
    test.eq(utf8.char(unpack(t)), s)
    test.eq(utf8.offset(s, 0), 1)
    test.eq({utf8.codepoint(s, 1, -1)}, t)
    for i = 1, l do
        local pi = utf8.offset(s, i)
        local pi1 = utf8.offset(s, 2, pi)
        test.ok(string.find(string.sub(s, pi, pi1 - 1), justone), "charpattern")
        test.eq(utf8.offset(s, -1, pi1), pi)
        test.eq(utf8.offset(s, i - l - 1), pi)
        test.eq(pi1 - pi, #utf8.char(utf8.codepoint(s, pi)))
        for j = pi, pi1 - 1 do
            test.eq(utf8.offset(s, 0, j), pi)
        end
        for j = pi + 1, pi1 - 1 do
            test.ok(not utf8.len(s, j))
        end
        test.eq({utf8.len(s, pi, pi), utf8.len(s, pi, pi1 - 1), utf8.len(s, pi), utf8.len(s, pi1), utf8.len(s, 1, pi)},
            {1, 1, l - i + 1, l - i, i})
    end
    local i = 0
    for p, c in utf8.codes(s) do
        i = i + 1
        test.ok(c == t[i] and p == utf8.offset(s, i))
        test.eq(utf8.codepoint(s, p), c)
    end
    test.eq(i, #t)
    i = 0
    for c in string.gmatch(s, utf8.charpattern) do
        i = i + 1
        test.eq(c, utf8.char(t[i]))
    end
    test.eq(i, #t)
    for k = 1, l do
        test.eq(utf8.offset(s, k), utf8.offset(s, k - l - 1, #s + 1))
    end
end

local function invalid(s)
    test.raises(function() utf8.codepoint(s) end, "invalid UTF-8 code")
    test.ok(not utf8.len(s), "len of an invalid sequence")
    test.eq(utf8.valid(s), false)
end

test.describe("Lua 5.3's functions", function()
    test("offset out of the string", function()
        test.eq(utf8.offset("alo", 5), nil)
        test.eq(utf8.offset("alo", -4), nil)
    end)

    test("error position in len", function()
        test.eq({utf8.len("abc\227def")}, {nil, 4})
        test.eq({utf8.len("汉字\128")}, {nil, #"汉字" + 1})
        test.eq({utf8.len("\244\159\191")}, {nil, 1})
        test.eq({utf8.len("\244\159\191\191")}, {nil, 1})
    end)

    test("errors", function()
        test.raises(function() for c in utf8.codes("ab\255") do assert(c) end end, "invalid UTF-8 code")
        test.raises(function() utf8.offset("abc", 1, 5) end, "position out of range")
        test.raises(function() utf8.offset("abc", 1, -4) end, "position out of range")
        test.raises(function() utf8.offset("", 1, 2) end, "position out of range")
        test.raises(function() utf8.offset("", 1, -1) end, "position out of range")
        test.raises(function() utf8.offset("𦧺", 1, 2) end, "continuation byte")
        test.raises(function() utf8.offset("\128", 1) end, "continuation byte")
        test.raises(function() utf8.char(0x10FFFF + 1) end, "value out of range")
        test.raises(function() utf8.char(-1) end, "value out of range")
    end)

    test("ASCII and CJK", function()
        local s = "hello World"
        check(s, {string.byte(s, 1, -1)})
        check("汉字/漢字", {27721, 23383, 47, 28450, 23383})
        check("", {})
        check("日本語a-4\0éó", {26085, 26412, 35486, 97, 45, 52, 0, 233, 243})
    end)

    test("codepoint ranges", function()
        local s = "áéí\128"
        test.eq({utf8.codepoint(s, 1, #s - 1)}, {225, 233, 237})
        test.raises(function() utf8.codepoint(s, 1, #s) end, "invalid UTF-8 code")
        test.raises(function() utf8.codepoint(s, #s + 1) end, "out of range")
        test.eq({utf8.codepoint(s, 4, 3)}, {})
        test.raises(function() utf8.codepoint(s, -(#s + 1), 1) end, "out of range")
        test.raises(function() utf8.codepoint(s, 1, #s + 1) end, "out of range")
        test.eq(utf8.char(), "")
        test.eq(utf8.char(97, 98, 99), "abc")
        test.eq(utf8.codepoint(utf8.char(0x10FFFF)), 0x10FFFF)
    end)

    test("limits of every sequence size", function()
        local s = "\0\127\194\128\223\191\224\160\128\239\191\191\240\144\128\128\244\143\191\191"
        check(s, {0, 0x7F, 0x80, 0x7FF, 0x800, 0xFFFF, 0x10000, 0x10FFFF})
    end)

    test("supplementary characters", function()
        check("𣲷𠜎𠱓𡁻𠵼ab𠺢", {0x23CB7, 0x2070E, 0x20C53, 0x2107B, 0x20D7C, 0x61, 0x62, 0x20EA2})
        check("𨳊𩶘𦧺𨳒𥄫𤓓\244\143\191\191", {0x28CCA, 0x29D98, 0x269FA, 0x28CD2, 0x2512B, 0x244D3, 0x10ffff})
    end)

    test("positions with charpattern", function()
        local x = "日本語a-4\0éó"
        local i = 0
        for p, c in string.gmatch(x, "()(" .. utf8.charpattern .. ")") do
            i = i + 1
            test.eq(utf8.offset(x, i), p)
            test.eq(utf8.len(x, p), utf8.len(x) - i + 1)
            test.eq(utf8.len(c), 1)
            for j = 1, #c - 1 do
                test.eq(utf8.offset(x, 0, p + j - 1), p)
            end
        end
        test.eq(i, 9)
    end)
end)

test.describe("Markus Kuhn's stress test", function()
    test("boundaries are valid", function()
        for _, s in ipairs({"\0", "\194\128", "\224\160\128", "\240\144\128\128", "\127", "\223\191", "\239\191\191",
            "\237\159\191", "\238\128\128", "\239\191\189", "\244\143\191\191"}) do
            test.eq(utf8.valid(s), true)
            test.eq(utf8.len(s), 1)
        end
    end)

    test("out of range, 5 and 6 bytes", function()
        invalid("\244\144\128\128") -- U+110000
        invalid("\247\191\191\191") -- U+1FFFFF
        invalid("\248\136\128\128\128")
        invalid("\252\132\128\128\128\128")
    end)

    test("unexpected continuation bytes, lonely starts, missing last bytes, impossible bytes", function()
        invalid("\128")
        invalid("\191")
        invalid("\128\191\128")
        invalid("\192 ")
        invalid("\224 ")
        invalid("\240 ")
        invalid("\224\128")
        invalid("\240\128\128")
        invalid("\223")
        invalid("\239\191")
        invalid("\254")
        invalid("\255")
        invalid("\254\254\255\255")
    end)

    test("overlong sequences", function()
        for _, s in ipairs({"\192\175", "\224\128\175", "\240\128\128\175", "\193\191", "\224\159\191",
            "\240\143\191\191", "\192\128", "\224\128\128", "\240\128\128\128"}) do
            invalid(s)
        end
    end)

    test("surrogates (UTF-16 halves) are invalid", function()
        invalid("\237\160\128") -- U+D800
        invalid("\237\191\191") -- U+DFFF
        invalid("\237\160\128\237\176\128") -- a surrogate pair
    end)
end)

test.describe("additions", function()
    test("valid", function()
        test.eq({utf8.valid("año")}, {true})
        test.eq({utf8.valid("ab\255c")}, {false, 3})
        test.eq({utf8.valid("é\237\160\128")}, {false, 3})
        test.eq({utf8.valid("")}, {true})
    end)

    test("sub by characters", function()
        test.eq(utf8.sub("añoñ", 2, 3), "ño")
        test.eq(utf8.sub("añoñ", 2), "ñoñ")
        test.eq(utf8.sub("añoñ", -2), "oñ")
        test.eq(utf8.sub("añoñ", -3, -2), "ño")
        test.eq(utf8.sub("añoñ", 0, 100), "añoñ")
        test.eq(utf8.sub("añoñ", 3, 2), "")
        test.eq(utf8.sub("añoñ", -100, 1), "a")
        test.eq(utf8.sub("", 1, 2), "")
        test.eq(utf8.sub("日本語", 2, 2), "本")
    end)

    test("reverse", function()
        test.eq(utf8.reverse("añoñ"), "ñoña")
        test.eq(utf8.reverse("日本語"), "語本日")
        test.eq(utf8.reverse(""), "")
    end)

    test("sanitize: maximal subparts (Unicode table 3-8)", function()
        local R = "\239\191\189"
        test.eq(utf8.sanitize("a\241\128\128\225\128\194b\128c\128\191d"), "a" .. R .. R .. R .. "b" .. R .. "c" .. R .. R ..
            "d")
        test.eq(utf8.sanitize("año"), "año")
        test.eq(utf8.sanitize("a\255b", "?"), "a?b")
        test.eq(utf8.sanitize("\237\160\128", ""), "")
        test.eq(utf8.sanitize("\224\128\175"), R .. R .. R, "overlongs are not a valid prefix")
    end)

    test("invalid input returns nil, message, invalid", function()
        for _, f in ipairs({utf8.sub, utf8.reverse}) do
            local v, message, code = f("ab\255", 1)
            test.eq({v, code}, {nil, "invalid"})
            test.ok(message:find("position 3", 1, true), message)
        end
    end)

    test("non-strings raise", function()
        test.raises(function() utf8.len(12) end, "string expected")
        test.raises(function() utf8.valid(nil) end, "string expected")
        test.raises(function() utf8.sub({}, 1) end, "string expected")
        test.raises(function() utf8.sanitize("x", 1) end, "string expected")
    end)

    test("the alias", function()
        test.ok(require("std.utf8") == utf8)
    end)
end)
