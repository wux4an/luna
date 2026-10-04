-- @std.shlex (docs/specs/std-shlex.md): POSIX shell word splitting and
-- quoting. CPYTHON lists CPython's test_shlex.py POSIX cases (the one that
-- treats `#` inside a word as a comment, unlike a POSIX shell, is left out).
local shlex = require("@std.shlex")
local test = require("@std.test")

local CPYTHON = {
    {"x", {"x"}},
    {"foo bar", {"foo", "bar"}},
    {" foo bar", {"foo", "bar"}},
    {" foo bar ", {"foo", "bar"}},
    {"foo   bar    bla     fasel", {"foo", "bar", "bla", "fasel"}},
    {"x y  z              xxxx", {"x", "y", "z", "xxxx"}},
    {"\\x bar", {"x", "bar"}},
    {"\\ x bar", {" x", "bar"}},
    {"\\ bar", {" bar"}},
    {"foo \\x bar", {"foo", "x", "bar"}},
    {"foo \\ x bar", {"foo", " x", "bar"}},
    {"foo \\ bar", {"foo", " bar"}},
    {"foo \"bar\" bla", {"foo", "bar", "bla"}},
    {"\"foo\" \"bar\" \"bla\"", {"foo", "bar", "bla"}},
    {"\"foo\" bar \"bla\"", {"foo", "bar", "bla"}},
    {"\"foo\" bar bla", {"foo", "bar", "bla"}},
    {"foo 'bar' bla", {"foo", "bar", "bla"}},
    {"'foo' 'bar' 'bla'", {"foo", "bar", "bla"}},
    {"'foo' bar 'bla'", {"foo", "bar", "bla"}},
    {"'foo' bar bla", {"foo", "bar", "bla"}},
    {"blurb foo\"bar\"bar\"fasel\" baz", {"blurb", "foobarbarfasel", "baz"}},
    {"blurb foo'bar'bar'fasel' baz", {"blurb", "foobarbarfasel", "baz"}},
    {"\"\"", {""}},
    {"''", {""}},
    {"foo \"\" bar", {"foo", "", "bar"}},
    {"foo '' bar", {"foo", "", "bar"}},
    {"foo \"\" \"\" \"\" bar", {"foo", "", "", "", "bar"}},
    {"foo '' '' '' bar", {"foo", "", "", "", "bar"}},
    {"\\\"", {"\""}},
    {"\"\\\"\"", {"\""}},
    {"\"foo\\ bar\"", {"foo\\ bar"}},
    {"\"foo\\\\ bar\"", {"foo\\ bar"}},
    {"\"foo\\\\ bar\\\"\"", {"foo\\ bar\""}},
    {"\"foo\\\\\" bar\\\"", {"foo\\", "bar\""}},
    {"\"foo\\\\ bar\\\" dfadf\"", {"foo\\ bar\" dfadf"}},
    {"\"foo\\\\\\ bar\\\" dfadf\"", {"foo\\\\ bar\" dfadf"}},
    {"\"foo\\\\\\x bar\\\" dfadf\"", {"foo\\\\x bar\" dfadf"}},
    {"\"foo\\x bar\\\" dfadf\"", {"foo\\x bar\" dfadf"}},
    {"\\'", {"'"}},
    {"'foo\\ bar'", {"foo\\ bar"}},
    {"'foo\\\\ bar'", {"foo\\\\ bar"}},
    {"\"foo\\\\\\x bar\\\" df'a\\ 'df\"", {"foo\\\\x bar\" df'a\\ 'df"}},
    {"\\\"foo", {"\"foo"}},
    {"\\\"foo\\x", {"\"foox"}},
    {"\"foo\\x\"", {"foo\\x"}},
    {"\"foo\\ \"", {"foo\\ "}},
    {"foo\\ xx", {"foo xx"}},
    {"foo\\ x\\x", {"foo xx"}},
    {"foo\\ x\\x\\\"", {"foo xx\""}},
    {"\"foo\\ x\\x\"", {"foo\\ x\\x"}},
    {"\"foo\\ x\\x\\\\\"", {"foo\\ x\\x\\"}},
    {"\"foo\\ x\\x\\\\\"\"foobar\"", {"foo\\ x\\x\\foobar"}},
    {"\"foo\\ x\\x\\\\\"\\'\"foobar\"", {"foo\\ x\\x\\'foobar"}},
    {"\"foo\\ x\\x\\\\\"\\'\"fo'obar\"", {"foo\\ x\\x\\'fo'obar"}},
    {"\"foo\\ x\\x\\\\\"\\'\"fo'obar\" 'don'\\''t'", {"foo\\ x\\x\\'fo'obar", "don't"}},
    {"\"foo\\ x\\x\\\\\"\\'\"fo'obar\" 'don'\\''t' \\\\", {"foo\\ x\\x\\'fo'obar", "don't", "\\"}},
    {"'foo\\ bar'", {"foo\\ bar"}},
    {"'foo\\\\ bar'", {"foo\\\\ bar"}},
    {"foo\\ bar", {"foo bar"}},
    {":-) ;-)", {":-)", ";-)"}},
    {"áéíóú", {"áéíóú"}},
}

test.describe("split", function()
    test("CPython's POSIX cases", function()
        for _, c in ipairs(CPYTHON) do
            test.eq(shlex.split(c[1]), c[2], c[1])
        end
    end)

    test("POSIX details", function()
        test.eq(shlex.split([[cc -o "my app" main.c 'a b' c\ d]]), {"cc", "-o", "my app", "main.c", "a b", "c d"})
        test.eq(shlex.split([["a\$b\`c\\d\e"]]), {"a$b`c\\d\\e"})
        test.eq(shlex.split("a\\\nb"), {"ab"}, "backslash-newline joins")
        test.eq(shlex.split('"a\\\nb"'), {"ab"})
        test.eq(shlex.split("echo $HOME *.c ~"), {"echo", "$HOME", "*.c", "~"}, "no expansion")
        test.eq(shlex.split("a\tb\nc"), {"a", "b", "c"})
        test.eq(shlex.split(""), {})
    end)

    test("comments", function()
        test.eq(shlex.split("a # b c", {comments = true}), {"a"})
        test.eq(shlex.split("a#b c", {comments = true}), {"a#b", "c"}, "only at the start of a word")
        test.eq(shlex.split("a # b\nc", {comments = true}), {"a", "c"})
        test.eq(shlex.split("a # b"), {"a", "#", "b"}, "off by default")
        test.eq(shlex.split("'#a'", {comments = true}), {"#a"})
    end)

    test("errors with the position", function()
        for _, c in ipairs({{[[a "b]], 3}, {[[a 'b]], 3}, {"a\\", 2}}) do
            local v, message, code = shlex.split(c[1])
            test.eq({v, code}, {nil, "invalid"}, c[1])
            test.ok(message:find("position " .. c[2], 1, true), message)
        end
    end)
end)

test.describe("quote and join", function()
    test("quote", function()
        test.eq(shlex.quote("plain-word_1.0/x:y@z+%=,"), "plain-word_1.0/x:y@z+%=,")
        test.eq(shlex.quote(""), "''")
        test.eq(shlex.quote("a b"), "'a b'")
        test.eq(shlex.quote("it's"), [['it'"'"'s']])
        test.eq(shlex.join({"echo", "a b", "$HOME"}), [[echo 'a b' '$HOME']])
    end)

    test("split(join(words)) == words", function()
        math.randomseed(7)
        local alphabet = " \t\n\\'\"$`*?#~;&|<>(){}[]!a1é"
        local chars = {}
        for c in alphabet:gmatch("[%z\1-\127\194-\244][\128-\191]*") do chars[#chars + 1] = c end
        for _ = 1, 500 do
            local words = {}
            for i = 1, math.random(0, 5) do
                local w = {}
                for j = 1, math.random(0, 8) do w[j] = chars[math.random(#chars)] end
                words[i] = table.concat(w)
            end
            test.eq(shlex.split(shlex.join(words)), words)
        end
    end)

    test("arguments and the alias", function()
        test.raises(function() shlex.split(1) end, "string expected")
        test.raises(function() shlex.join({1}) end, "string expected")
        test.ok(require("std.shlex") == shlex)
    end)
end)
