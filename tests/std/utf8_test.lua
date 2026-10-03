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

-- NormalizationTest.txt of the UCD that generated the tables
-- (scripts/deps.lock); the tests run from the repository root.
local NORMALIZATION_TEST = "build/unicode/ucd/NormalizationTest.txt"

local function chars(field)
    local list = {}
    for h in field:gmatch("%x+") do list[#list + 1] = tonumber(h, 16) end
    return utf8.char(unpack(list))
end

test.describe("Unicode", function()
    test("width in terminal columns", function()
        test.eq({utf8.width(""), utf8.width("abc"), utf8.width("日本"), utf8.width("한국")}, {0, 3, 4, 4})
        test.eq(utf8.width("e\204\129"), 1, "a combining mark has no width")
        test.eq(utf8.width("\226\128\139"), 0, "zero-width space")
        test.eq(utf8.width("\240\159\152\128"), 2, "emoji presentation")
        test.eq(utf8.width("\239\188\161"), 2, "fullwidth A")
        test.eq(utf8.width("a\tb"), 2, "controls have no width")
        test.eq(utf8.width("\225\132\146\225\133\161\225\134\171"), 2, "conjoining jamo: one syllable")
    end)

    test("truncate to a width", function()
        test.eq(utf8.truncate("hello world", 8, "…"), "hello w…")
        test.eq(utf8.truncate("hello", 8, "…"), "hello")
        test.eq(utf8.truncate("日本語", 5, "…"), "日本…")
        test.eq(utf8.truncate("日本語", 4), "日本")
        test.eq(utf8.truncate("日本語", 3), "日", "never half a character")
        test.eq(utf8.truncate("e\204\129e\204\129", 1), "e\204\129", "marks stay with their base")
        test.eq(utf8.truncate("abc", 0, "…"), "")
        test.eq(utf8.truncate("abcdef", 2, "..."), "..", "a tail wider than the width is cut too")
        test.raises(function() utf8.truncate("abc", -1) end, "columns")
    end)

    test("full case mapping", function()
        test.eq(utf8.upper("straße"), "STRASSE")
        test.eq(utf8.upper("ﬁ"), "FI")
        test.eq(utf8.lower("ÀÉÎ ABC"), "àéî abc")
        test.eq(utf8.upper("àéî abc"), "ÀÉÎ ABC")
        test.eq(utf8.lower("İ"), "i\204\135", "locale-independent: i + combining dot")
        test.eq(utf8.upper("ǆ"), "Ǆ")
        test.eq(utf8.lower("ΣΑΣ"), "σασ", "no final sigma: locale and context free")
        test.eq(utf8.upper("ŉ"), "ʼN")
        test.eq(utf8.upper("日本"), "日本")
    end)

    test("case folding", function()
        test.eq(utf8.fold("Straße"), "strasse")
        test.eq(utf8.fold("STRASSE"), utf8.fold("straße"))
        test.eq(utf8.fold("ΣΑΣ"), utf8.fold("σας"))
        test.eq(utf8.fold("ﬁ"), "fi")
        test.eq(utf8.fold("ǅ"), "ǆ")
    end)

    test("normalization", function()
        test.eq(utf8.nfc("e\204\129"), "\195\169")
        test.eq(utf8.nfd("\195\169"), "e\204\129")
        test.eq(utf8.nfd("한"), "\225\132\146\225\133\161\225\134\171")
        test.eq(utf8.nfc("\225\132\146\225\133\161\225\134\171"), "한")
        test.eq(utf8.nfd("a\204\129\204\163"), "a\204\163\204\129", "canonical order: dot below (220) first")
        test.eq(utf8.nfc("a\204\129\204\163"), "\225\186\161\204\129")
        test.eq(utf8.nfc("\226\132\171"), "\195\133", "U+212B ANGSTROM SIGN is a singleton: never recomposed")
        test.eq(utf8.nfc(""), "")
    end)

    test("NormalizationTest.txt: every line", function()
        local fs = require("@std.fs")
        local text = fs.read(NORMALIZATION_TEST)
        test.ok(text, NORMALIZATION_TEST .. " is missing: build with xmake and run from the repository root")
        local failures, lines, part1 = {}, 0, {}
        local part
        for line in text:gmatch("[^\n]+") do
            local name = line:match("^@(Part%d)")
            if name then
                part = name
            elseif not line:find("^#") then
                local c = {}
                for field in line:gmatch("([^;]*);") do
                    c[#c + 1] = field
                    if #c == 5 then break end
                end
                if part == "Part1" then part1[tonumber(c[1], 16)] = true end
                for i = 1, 5 do c[i] = chars(c[i]) end
                lines = lines + 1
                local ok = utf8.nfc(c[1]) == c[2] and utf8.nfc(c[2]) == c[2] and utf8.nfc(c[3]) == c[2]
                    and utf8.nfc(c[4]) == c[4] and utf8.nfc(c[5]) == c[4]
                    and utf8.nfd(c[1]) == c[3] and utf8.nfd(c[2]) == c[3] and utf8.nfd(c[3]) == c[3]
                    and utf8.nfd(c[4]) == c[5] and utf8.nfd(c[5]) == c[5]
                if not ok and #failures < 5 then failures[#failures + 1] = line end
            end
        end
        test.ok(lines > 19000, "lines read: " .. lines)
        test.eq(failures, {})
        -- Every other character is its own NFC and NFD. Checked in chunks
        -- separated by NUL, which composes with nothing.
        local bad = {}
        local chunk = {}
        local function flush()
            local s = utf8.char(unpack(chunk))
            if utf8.nfc(s) ~= s or utf8.nfd(s) ~= s then bad[#bad + 1] = ("U+%04X"):format(chunk[1]) end
            chunk = {}
        end
        for cp = 0, 0x10FFFF do
            if not part1[cp] and (cp < 0xD800 or cp > 0xDFFF) then
                chunk[#chunk + 1] = cp
                chunk[#chunk + 1] = 0
                if #chunk >= 4000 then flush() end
            end
        end
        flush()
        test.eq(bad, {}, "chunks with a character that is not invariant")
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
        for _, f in ipairs({utf8.sub, utf8.reverse, utf8.width, utf8.upper, utf8.lower, utf8.fold, utf8.nfc, utf8.nfd,
            utf8.truncate}) do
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
