-- @std.text (docs/specs/std-text.md): splitting, layout by terminal
-- columns, case styles, slugs, edit distance and unified diffs (expected
-- output from GNU diff 3.12, `diff -u --label a --label b`).
local text = require("@std.text")
local test = require("@std.test")

local function collect(iterator)
    local out = {}
    for item in iterator do out[#out + 1] = item end
    return out
end

local function invalid(...)
    local value, message, code = ...
    test.eq({value, code}, {nil, "invalid"})
    test.eq(type(message), "string")
end

test.describe("splitting and lines", function()
    test("split", function()
        test.eq(text.split("a,b,,c", ","), {"a", "b", "", "c"})
        test.eq(text.split("a, b,,c", ",", {trim = true, skip_empty = true}), {"a", "b", "c"})
        test.eq(text.split("a.b.c", "."), {"a", "b", "c"}, "plain, not a pattern")
        test.eq(text.split("k=v=w", "=", {max = 2}), {"k", "v=w"})
        test.eq(text.split("", ","), {""})
        test.eq(text.split("año", ""), {"a", "ñ", "o"}, "characters")
        test.eq(text.split(" ", ",", {trim = true, skip_empty = true}), {})
    end)

    test("lines", function()
        test.eq(collect(text.lines("a\nb\r\nc\rd")), {"a", "b", "c", "d"})
        test.eq(collect(text.lines("a\n\nb\n")), {"a", "", "b"})
        test.eq(collect(text.lines("")), {})
        test.eq(collect(text.lines("\n")), {""})
    end)

    test("replace and escape_pattern", function()
        test.eq({text.replace("a.b.c", ".", "-")}, {"a-b-c", 2})
        test.eq({text.replace("aaa", "a", "b", 2)}, {"bba", 2})
        test.eq({text.replace("x", "y", "z")}, {"x", 0})
        test.raises(function() text.replace("x", "", "z") end, "empty")
        test.eq(text.escape_pattern("1+1=2 (50%)"), "1%+1=2 %(50%%%)")
        test.ok(("a.b"):find(text.escape_pattern(".")) == 2)
    end)
end)

test.describe("whitespace and layout", function()
    test("trim", function()
        test.eq(text.trim("  \t hi \n"), "hi")
        test.eq(text.trim("\194\160\227\128\128hi\226\128\131"), "hi", "no-break, ideographic and em spaces")
        test.eq({text.ltrim("  a  "), text.rtrim("  a  ")}, {"a  ", "  a"})
        test.eq(text.trim("xxhixx", "x"), "hi")
        test.eq(text.trim("¡¿hola?!", "¡¿?!"), "hola")
        invalid(text.trim("\255 "))
    end)

    test("pad by terminal columns", function()
        test.eq(text.pad_left("日本", 6), "  日本")
        test.eq(text.pad_right("ab", 5, "."), "ab...")
        test.eq(text.pad_center("ab", 7), "  ab   ")
        test.eq(text.pad_left("long text", 3), "long text")
        test.raises(function() text.pad_left("a", 3, "日") end, "one column")
    end)

    test("wrap", function()
        test.eq(text.wrap("the quick brown fox jumps over the lazy dog", 10),
            "the quick\nbrown fox\njumps over\nthe lazy\ndog")
        test.eq(text.wrap("日本語の文 です", 6), "日本語\nの文\nです")
        test.eq(text.wrap("a b c d", 5, {indent = "* ", hanging = "  "}), "* a b\n  c d")
        test.eq(text.wrap("abcdefghij", 4), "abcd\nefgh\nij")
        test.eq(text.wrap("abcdefghij", 4, {break_words = false}), "abcdefghij")
        test.eq(text.wrap("one\n\ntwo three", 5), "one\n\ntwo\nthree", "line breaks are kept")
    end)

    test("dedent and indent", function()
        test.eq(text.dedent("    a\n      b\n\n    c\n"), "a\n  b\n\nc\n")
        test.eq(text.dedent("\ta\n\tb"), "a\nb")
        test.eq(text.dedent("  a\n b"), " a\nb")
        test.eq(text.indent("a\n\nb", "> "), "> a\n\n> b")
    end)
end)

test.describe("case styles and slugs", function()
    test("words and boundaries", function()
        test.eq(text.snake("HTTPServerError"), "http_server_error")
        test.eq(text.snake("userID2fa"), "user_id2fa")
        test.eq(text.kebab("hello world-again_now"), "hello-world-again-now")
        test.eq(text.camel("hello world"), "helloWorld")
        test.eq(text.camel("XMLHttpRequest"), "xmlHttpRequest")
        test.eq(text.pascal("make_it_so"), "MakeItSo")
        test.eq(text.constant("maxRetryCount"), "MAX_RETRY_COUNT")
        test.eq(text.title("the lord of the rings"), "The Lord Of The Rings")
        test.eq(text.snake("ÉtéÀParis"), "été_à_paris")
        test.eq(text.pascal("straße ñu"), "StraßeÑu")
        test.eq(text.snake(""), "")
    end)

    test("slug", function()
        test.eq(text.slug("Ñandú: año 2026!"), "nandu-ano-2026")
        test.eq(text.slug("  Hello,   World  "), "hello-world")
        test.eq(text.slug("Crème Brûlée", {separator = "_"}), "creme_brulee")
        test.eq(text.slug("日本"), "")
    end)
end)

test.describe("comparison", function()
    test("levenshtein and similarity", function()
        test.eq(text.levenshtein("kitten", "sitting"), 3)
        test.eq(text.levenshtein("", "abc"), 3)
        test.eq(text.levenshtein("año", "ano"), 1, "characters, not bytes")
        test.eq(text.levenshtein("flaw", "lawn"), 2)
        test.eq({text.similarity("abc", "abc"), text.similarity("", ""), text.similarity("ab", "cd")}, {1, 1, 0})
        test.eq(text.similarity("kitten", "sitting"), 1 - 3 / 7)
        invalid(text.levenshtein("\255", "a"))
    end)

    test("unified diff (GNU diff -u)", function()
        test.eq(text.diff("a\nb\nc\nd\ne\nf\ng\nh\ni\nj\n", "a\nb\nc\nX\ne\nf\ng\nh\ni\nj\nk\n"),
            "--- a\n+++ b\n@@ -1,10 +1,11 @@\n a\n b\n c\n-d\n+X\n e\n f\n g\n h\n i\n j\n+k\n")
        test.eq(text.diff("one\ntwo\nthree\n", "one\ntwo\nthree"),
            "--- a\n+++ b\n@@ -1,3 +1,3 @@\n one\n two\n-three\n+three\n\\ No newline at end of file\n")
        test.eq(text.diff("", "new\n"), "--- a\n+++ b\n@@ -0,0 +1 @@\n+new\n")
        test.eq(text.diff("x\n1\n2\n3\n4\n5\n6\n7\n8\n9\ny\n", "X\n1\n2\n3\n4\n5\n6\n7\n8\n9\nY\n"),
            "--- a\n+++ b\n@@ -1,4 +1,4 @@\n-x\n+X\n 1\n 2\n 3\n@@ -8,4 +8,4 @@\n 7\n 8\n 9\n-y\n+Y\n")
        test.eq(text.diff("same\n", "same\n"), "")
        test.eq(text.diff("a\n", "b\n", {from = "old.txt", to = "new.txt", context = 0}),
            "--- old.txt\n+++ new.txt\n@@ -1 +1 @@\n-a\n+b\n")
    end)

    test("arguments", function()
        test.raises(function() text.split(1, ",") end, "string expected")
        test.raises(function() text.wrap("x", 0) end, "width")
        test.ok(require("std.text") == text)
    end)
end)
