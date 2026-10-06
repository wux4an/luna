-- @std.regex (docs/specs/std-regex.md): the API, and PCRE2's own Perl-
-- compatible test file (build/testdata/pcre2/testoutput1, fetched through
-- scripts/deps.lock; run from the repository root) with and without the JIT.
local fs = require("@std.fs")
local regex = require("@std.regex")
local test = require("@std.test")

local function compile(pattern, opts)
    return assert(regex.compile(pattern, opts))
end

test.describe("compile", function()
    test("named groups, positions and the JIT", function()
        local re = compile([[(?<user>\w+)@(?<host>[\w.]+)]])
        local m = re:match("mail: ana@example.org")
        test.eq({m[0], m[1], m[2], m.user, m.host, m.start, m.stop},
                {"ana@example.org", "ana", "example.org", "ana", "example.org", 7, 21})
        test.eq(re.groups, 2)
        test.eq(re.names, {"user", "host"})
        test.ok(re:jit())
        test.eq(compile("a", {jit = false}):jit(), false)
    end)

    test("an invalid pattern is invalid, with its position", function()
        local re, message, code = regex.compile("ab(c")
        test.eq({re, message, code}, {nil, "regex.compile: missing closing parenthesis at position 5", "invalid"})
        re, message, code = regex.compile("a{2,1}")
        test.eq({re, code}, {nil, "invalid"})
        assert(message:find("out of order"), message)
    end)

    test("options", function()
        test.ok(compile("abc", {caseless = true}):test("xABC"))
        test.eq(compile("^b$"):test("a\nb\nc"), false)
        test.ok(compile("^b$", {multiline = true}):test("a\nb\nc"))
        test.eq(compile("a.c"):test("a\nc"), false)
        test.ok(compile("a.c", {dotall = true}):test("a\nc"))
        test.ok(compile(" a b # comment", {extended = true}):test("ab"))
        test.eq(compile("b", {anchored = true}):test("ab"), false)
        test.ok(compile("b", {anchored = true}):test("ab", 2))
    end)

    test("unknown options and bad arguments raise", function()
        test.raises(function() regex.compile("a", {ignorecase = true}) end, "unknown option 'ignorecase'")
        test.raises(function() regex.compile("a", {match_limit = 0}) end, "match_limit")
        test.raises(function() regex.compile(1) end, "string expected")
        test.raises(function() compile("a").match({}, "a") end, "regex expected")
    end)
end)

test.describe("match", function()
    test("groups that do not take part are false, the others keep their place", function()
        local m = compile("(a)|(b)(c)?"):match("b")
        test.eq({m[0], m[1], m[2], m[3]}, {"b", false, "b", false})
    end)

    test("init: from a position, negative from the end, past the end", function()
        local re = compile("\\d")
        test.eq(re:match("a1b2", 3)[0], "2")
        test.eq(re:match("a1b2", -1).start, 4)
        test.eq(re:match("a1b2", 10), nil)
        test.eq(compile("$"):match("ab", 3).start, 3)
    end)

    test("an empty match has stop = start - 1", function()
        local m = compile("x*"):match("abc", 2)
        test.eq({m[0], m.start, m.stop}, {"", 2, 1})
    end)

    test("duplicate names give the group that matched", function()
        local re = compile("(?J)(?<n>a)|(?<n>b)")
        test.eq(re:match("b").n, "b")
        test.eq(re:match("a").n, "a")
    end)

    test("UTF-8: characters, Unicode properties, ucp", function()
        test.eq(compile("^.$"):test("é"), true)
        test.eq(compile("\\p{Greek}+"):match("abc αβγ")[0], "αβγ")
        test.eq(compile("^\\w+$"):test("año"), false)
        test.eq(compile("^\\w+$", {ucp = true}):test("año"), true)
        test.eq(compile("(?i)ñ"):test("Ñ"), true)
    end)

    test("invalid UTF-8 in a subject is invalid; a start inside a character too", function()
        local m, message, code = compile("a"):match("\255a")
        test.eq({m, code}, {nil, "invalid"})
        assert(message:find("position 1", 1, true), message)
        m, message, code = compile("a"):match("éa", 2)
        test.eq({m, code}, {nil, "invalid"})
        test.eq(select(3, compile("a"):test("\255")), "invalid")
    end)

    test("catastrophic backtracking stops at the limit, with and without the JIT", function()
        local subject = ("a"):rep(40) .. "b"
        for _, jit in ipairs({true, false}) do
            local m, message, code = compile("(a+)+$", {jit = jit, match_limit = 100000}):match(subject)
            test.eq({m, message, code}, {nil, "regex: match limit exceeded", "limit"})
        end
    end)
end)

test.describe("gmatch", function()
    test("every match, empty ones as Perl finds them", function()
        local found = {}
        for m in compile("\\d+"):gmatch("1, 22, 333") do found[#found + 1] = m[0] end
        test.eq(found, {"1", "22", "333"})
        local positions = {}
        for m in compile("x*"):gmatch("aé") do positions[#positions + 1] = m.start end
        test.eq(positions, {1, 2, 4})
    end)

    test("an error is yielded as false, message, code", function()
        local items = {}
        for m, _, code in compile("a"):gmatch("a\255") do
            items[#items + 1] = {m and m[0] or m, code}
            if not m then break end
        end
        test.eq(items, {{false, "invalid"}})
    end)
end)

test.describe("gsub", function()
    test("templates: $n, ${n}, ${name}, $$", function()
        local re = compile("(?<k>\\w+)=(?<v>\\w+)")
        test.eq({re:gsub("a=1 b=2", "${v}=${k}")}, {"1=a 2=b", 2})
        test.eq({re:gsub("a=1", "$2$1 ${1}0 $$")}, {"1a a0 $", 1})
        test.eq({compile("(a)|b"):gsub("ab", "[$1]")}, {"[a][]", 2})
    end)

    test("a bad template raises, even without matches", function()
        test.raises(function() compile("a"):gsub("x", "$2") end, "no group 2")
        test.raises(function() compile("a"):gsub("x", "${n}") end, "no group named 'n'")
        test.raises(function() compile("a"):gsub("x", "$x") end, "must be followed")
        test.raises(function() compile("a"):gsub("x", "${1") end, "unclosed")
    end)

    test("tables and functions; false or nil keeps the match", function()
        test.eq({compile("\\w+"):gsub("a b c", {a = "1", b = false})}, {"1 b c", 3})
        test.eq({compile("\\d+"):gsub("1 2 3", function(m) return tonumber(m[0]) * 2 end)}, {"2 4 6", 3})
        test.eq({compile("\\d"):gsub("1 2", function() end)}, {"1 2", 2})
        test.raises(function() compile("\\d"):gsub("1", function() return {} end) end, "invalid replacement")
    end)

    test("n limits the replacements; empty matches as Lua's gsub", function()
        test.eq({compile("a"):gsub("aaa", "b", 2)}, {"bba", 2})
        test.eq({compile("x*"):gsub("abc", "-")}, {("abc"):gsub("x*", "-")})
    end)
end)

test.describe("split", function()
    test("pieces between matches", function()
        test.eq(compile("\\s*,\\s*"):split("a , b,c"), {"a", "b", "c"})
        test.eq(compile(","):split(",a,,b,"), {"", "a", "", "b", ""})
        test.eq(compile(","):split(""), {""})
    end)

    test("empty matches at the start, the end or after a match do not split", function()
        test.eq(compile(""):split("abc"), {"a", "b", "c"})
        test.eq(compile(",*"):split("a,b"), {"a", "b"})
    end)

    test("at most n pieces", function()
        test.eq(compile(","):split("a,b,c", 2), {"a", "b,c"})
        test.eq(compile(","):split("a,b,c", 1), {"a,b,c"})
        test.raises(function() compile(","):split("a", 0) end, "positive")
    end)
end)

test.describe("one-shot forms and escape", function()
    test("match, test, gsub, split and gmatch with a cached pattern", function()
        test.eq(regex.match("(\\d+)-(\\d+)", "pages 10-12")[2], "12")
        test.ok(regex.test("^\\d+$", "2026"))
        test.eq({regex.gsub("o", "foo", "0")}, {"f00", 2})
        test.eq(regex.split(";", "a;b"), {"a", "b"})
        local n = 0
        for _ in regex.gmatch("o", "foo") do n = n + 1 end
        test.eq(n, 2)
        test.raises(function() regex.match("(", "x") end, "missing closing parenthesis")
    end)

    test("escape matches the string literally", function()
        local s = "1+1=2 (a|b) [x] {3} ^$ .*? \\ / é"
        test.eq(regex.escape("1+1=2"), "1\\+1\\=2")
        local m = compile(regex.escape(s)):match("<" .. s .. ">")
        test.eq({m[0], m.start}, {s, 2})
    end)
end)

-- PCRE2's testoutput1: patterns (/.../modifiers), subjects (indented
-- lines, in pcre2test's escape syntax) and the expected groups of each
-- match (" 0: ...", "<unset>", "No match"). Only what @std.regex can
-- express is checked: modifiers i, m, s, x and g (all matches, as gmatch),
-- and mark (whose MK: lines are not compared); a subject with \= modifiers
-- or a byte outside ASCII (the file is for non-UTF mode, @std.regex is
-- always UTF-8) is left out, and so is a pattern that names a byte above
-- 0x7f (\xhh, \x{...}, octal) or uses \C (one code unit).

local SUPPORTED = {i = "caseless", m = "multiline", s = "dotall", x = "extended", g = true, mark = true}
local ESCAPES = {a = "\a", b = "\b", e = "\27", f = "\f", n = "\n", r = "\r", t = "\t", v = "\v"}

-- A subject line in pcre2test's syntax -> its bytes | nil (left out).
local function decode_subject(line)
    local out, i = {}, 1
    while i <= #line do
        local c = line:sub(i, i)
        if c ~= "\\" then
            out[#out + 1], i = c, i + 1
        else
            local e = line:sub(i + 1, i + 1)
            local hex, braced = line:match("^x(%x%x?)", i + 1), line:match("^x{(%x+)}", i + 1)
            local octal = line:match("^[0-7][0-7]?[0-7]?", i + 1)
            if ESCAPES[e] then
                out[#out + 1], i = ESCAPES[e], i + 2
            elseif braced then
                out[#out + 1], i = tonumber(braced, 16), i + 4 + #braced
            elseif hex then
                out[#out + 1], i = tonumber(hex, 16), i + 2 + #hex
            elseif octal then
                out[#out + 1], i = tonumber(octal, 8), i + 1 + #octal
            elseif e ~= "" and not e:match("%w") and e ~= "=" and e ~= "[" then
                out[#out + 1], i = e, i + 2
            else
                return nil
            end
            if type(out[#out]) == "number" then
                if out[#out] > 0x7f then
                    return nil
                end
                out[#out] = string.char(out[#out])
            end
        end
    end
    local s = table.concat(out)
    return not s:find("[\128-\255]") and s or nil
end

-- How pcre2test prints a captured string in non-UTF mode.
local function printable(s)
    return (s:gsub("[^\32-\126]", function(c) return ("\\x%02x"):format(c:byte()) end))
end

local function pattern_supported(pattern)
    if pattern:find("[\128-\255]") or pattern:find("\\C") then
        return false
    end
    for escape in pattern:gmatch("\\+x{?(%x%x?%x?%x?)") do
        if tonumber(escape, 16) > 0x7f then
            return false
        end
    end
    for octal in pattern:gmatch("\\([0-3][0-7][0-7])") do
        if tonumber(octal, 8) > 0x7f then
            return false
        end
    end
    return true
end

-- -> {{line, pattern, opts, global, subjects = {{line, subject, matches}}}}
-- where matches is a list of {[0] = s, [1] = s|false, ...}.
local function parse_cases(text)
    local lines = {}
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do lines[#lines + 1] = line end
    local cases, i = {}, 1
    while i <= #lines do
        local line = lines[i]
        if line:sub(1, 1) ~= "/" then
            i = i + 1
        else
            -- The pattern runs to an unescaped "/", maybe over several lines.
            local start, body, modifiers = i, {}, nil
            local text_lines, j = {line:sub(2)}, i
            while not modifiers do
                local current = text_lines[#text_lines]
                local k, closed = 1, nil
                while k <= #current do
                    local c = current:sub(k, k)
                    if c == "\\" then
                        k = k + 2
                    elseif c == "/" then
                        closed = k
                        break
                    else
                        k = k + 1
                    end
                end
                if closed then
                    body[#body + 1] = current:sub(1, closed - 1)
                    modifiers = current:sub(closed + 1):match("^%s*(.-)%s*$")
                else
                    body[#body + 1] = current
                    j = j + 1
                    text_lines[#text_lines + 1] = lines[j]
                end
            end
            local case = {line = start, pattern = table.concat(body, "\n"), opts = {}, subjects = {}}
            local supported = pattern_supported(case.pattern)
            for modifier in modifiers:gmatch("[^,]+") do
                -- Single-letter options can be run together ("xi"); a
                -- repeated one is another option ("xx": extended_more).
                local letters = SUPPORTED[modifier] and {modifier} or {}
                if not SUPPORTED[modifier] then
                    local seen = {}
                    for letter in modifier:gmatch(".") do
                        letters[#letters + 1] = seen[letter] and "?" or letter
                        seen[letter] = true
                    end
                end
                for _, name in ipairs(letters) do
                    if not SUPPORTED[name] then
                        supported = false
                    elseif name == "g" then
                        case.global = true
                    elseif name ~= "mark" then
                        case.opts[SUPPORTED[name]] = true
                    end
                end
            end
            -- Subjects (indented lines) and their results, up to a blank line.
            i = j + 1
            local subject
            while i <= #lines and lines[i]:match("%S") do
                local current = lines[i]
                if current:match("^    ") then
                    local decoded = decode_subject(current:match("^%s*(.-)%s*$"))
                    subject = decoded and {line = i, subject = decoded, matches = {}, ok = true} or nil
                    if subject then case.subjects[#case.subjects + 1] = subject end
                elseif subject then
                    local number, value = current:match("^%s*(%d+): (.*)$")
                    if number then
                        number = tonumber(number)
                        if number == 0 then subject.matches[#subject.matches + 1] = {} end
                        subject.matches[#subject.matches][number] = value
                    elseif current:match("^%s*(%d+): <unset>$") then
                        subject.matches[#subject.matches][tonumber(current:match("%d+"))] = false
                    elseif current ~= "No match" and not current:match("^MK: ") then
                        subject.ok = false
                    end
                end
                i = i + 1
            end
            if supported then cases[#cases + 1] = case end
        end
    end
    return cases
end

-- A match's groups as one string, without the trailing unset ones
-- (pcre2test does not print them).
local function groups_text(m, count, show)
    local groups = {}
    for n = 0, count do
        local value = m[n]
        groups[n + 1] = value and (show and show(value) or value) or "<unset>"
    end
    while #groups > 1 and groups[#groups] == "<unset>" do groups[#groups] = nil end
    return table.concat(groups, "|")
end

local function run_cases(jit)
    local text = assert(fs.read("build/testdata/pcre2/testoutput1"))
    local cases = parse_cases(text)
    local failures, checked = {}, 0
    for _, case in ipairs(cases) do
        do
            local opts = {jit = jit}
            for key in pairs(case.opts) do opts[key] = true end
            local re, message = regex.compile(case.pattern, opts)
            if not re then
                failures[#failures + 1] = ("line %d: %s"):format(case.line, message)
            else
                for _, subject in ipairs(case.subjects) do
                    if subject.ok then
                        local got = {}
                        if case.global then
                            for m in re:gmatch(subject.subject) do got[#got + 1] = m end
                        else
                            got[1] = re:match(subject.subject)
                        end
                        local expected, actual = {}, {}
                        for _, m in ipairs(subject.matches) do expected[#expected + 1] = groups_text(m, re.groups) end
                        for _, m in ipairs(got) do actual[#actual + 1] = groups_text(m, re.groups, printable) end
                        expected, actual = table.concat(expected, " ; "), table.concat(actual, " ; ")
                        if expected ~= actual then
                            failures[#failures + 1] = ("line %d (subject line %d): expected %s, got %s"):format(
                                case.line, subject.line, expected, actual)
                        end
                        checked = checked + 1
                    end
                end
            end
        end
    end
    return failures, checked, #cases
end

test.describe("PCRE2's testoutput1", function()
    for _, jit in ipairs({true, false}) do
        test(jit and "with the JIT" or "without the JIT", function()
            local failures, checked = run_cases(jit)
            -- About 2100 of its subjects can be expressed (the rest use
            -- other modifiers, or bytes that are not UTF-8).
            assert(checked > 2000, "too few subjects checked: " .. checked)
            test.eq(failures, {})
        end)
    end
end)
