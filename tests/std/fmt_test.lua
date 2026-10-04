-- @std.fmt (docs/specs/std-fmt.md): format with any value and columns,
-- inspect, and the small formatters.
local fmt = require("@std.fmt")
local int64 = require("@std.int64")
local test = require("@std.test")

test.describe("format", function()
    test("string.format's directives keep working", function()
        test.eq(fmt.format("%d items, %5.2f%%, %x %X %o %c %e", 3, 9.5, 255, 255, 8, 65, 1000),
            string.format("%d items, %5.2f%%, %x %X %o %c %e", 3, 9.5, 255, 255, 8, 65, 1000))
        test.eq(fmt.format("%q", 'a"b\nc'), string.format("%q", 'a"b\nc'))
        test.eq(fmt.format("no directives"), "no directives")
    end)

    test("%s takes any value; %v inspects; %q any value", function()
        test.eq(fmt.format("%s|%s|%s", nil, true, 1.5), "nil|true|1.5")
        test.ok(fmt.format("%s", {}):match("^table: "), "tostring")
        test.eq(fmt.format("%v", {"a", "b", n = 1}), '{"a", "b", n = 1}')
        test.eq(fmt.format("%v", "x"), '"x"')
        test.eq(fmt.format("%q", {1, "two"}), '{1, "two"}')
        test.eq(fmt.format("%q|%q", 12, true), "12|true")
    end)

    test("widths count terminal columns", function()
        test.eq(fmt.format("[%6s]", "日本"), "[  日本]")
        test.eq(fmt.format("[%-6s]", "日本"), "[日本  ]")
        test.eq(fmt.format("[%.3s]", "日本語"), "[日]", "precision in columns, never half a character")
        test.eq(fmt.format("[%-8v]", {1}), "[{1}     ]")
    end)

    test("int64 with %d, %x and %X", function()
        local big = int64("9007199254740993")
        test.eq(fmt.format("%d", big), "9007199254740993")
        test.eq(fmt.format("%20d|%-20d|%020d", big, big, big),
            "    9007199254740993|9007199254740993    |00009007199254740993")
        test.eq(fmt.format("%x %X %#x", int64(255), int64(-1), int64(255)), "ff FFFFFFFFFFFFFFFF 0xff")
        test.eq(fmt.format("%d", int64.umax), "18446744073709551615")
    end)

    test("errors", function()
        test.raises(function() fmt.format("%d %d", 1) end, "bad argument #3 to 'format'")
        test.raises(function() fmt.format("%z", 1) end, "invalid option")
        test.raises(function() fmt.format("%d", "x") end, "number expected")
        test.raises(function() fmt.format(1) end, "string expected")
    end)
end)

test.describe("inspect", function()
    test("values", function()
        test.eq(fmt.inspect(nil), "nil")
        test.eq(fmt.inspect("a\n\"b\"\0"), '"a\\n\\"b\\"\\0"')
        test.eq({fmt.inspect(42), fmt.inspect(1.5), fmt.inspect(0 / 0), fmt.inspect(1 / 0), fmt.inspect(-1 / 0)},
            {"42", "1.5", "nan", "inf", "-inf"})
        test.eq(fmt.inspect(2 ^ 60), "1.152921504606847e+18")
        test.eq(fmt.inspect(int64("-5")), "int64(-5)")
        test.eq(fmt.inspect(int64.unsigned(5)), "int64.unsigned(5)")
        test.eq(fmt.inspect(print), "<function>")
        test.eq(fmt.inspect(coroutine.create(function() end)), "<thread>")
    end)

    test("tables: lists, sorted keys, identifiers", function()
        test.eq(fmt.inspect({}), "{}")
        test.eq(fmt.inspect({1, 2, 3}), "{1, 2, 3}")
        test.eq(fmt.inspect({b = 1, a = 2, [3] = "x", [1] = "y", ["a b"] = true, [true] = 0}),
            '{"y", [3] = "x", a = 2, ["a b"] = true, b = 1, [true] = 0}')
        test.eq(fmt.inspect({["end"] = 1, _ok = 2}), '{_ok = 2, ["end"] = 1}', "keywords are not identifiers")
    end)

    test("multi-line when it does not fit", function()
        local t = {name = "luna", tags = {"lua", "c", "llvm"}, description = ("x"):rep(60)}
        test.eq(fmt.inspect(t), '{\n  description = "' .. ("x"):rep(60) .. '",\n  name = "luna",\n  tags = {"lua", "c", "llvm"}\n}')
        test.eq(fmt.inspect(t, {indent = false}),
            '{description = "' .. ("x"):rep(60) .. '", name = "luna", tags = {"lua", "c", "llvm"}}')
        test.eq(fmt.inspect({{1}}, {indent = "\t"}), "{{1}}")
    end)

    test("cycles, depth, max_items, __tostring", function()
        local a = {name = "a"}
        a.self = a
        test.eq(fmt.inspect(a), '{name = "a", self = <cycle>}')
        local shared = {1}
        test.eq(fmt.inspect({shared, shared}), "{{1}, {1}}", "shared is not a cycle")
        test.eq(fmt.inspect({{{{1}}}}, {depth = 2}), "{{{…}}}")
        test.eq(fmt.inspect({1, 2, 3, 4}, {max_items = 2}), "{1, 2, …}")
        test.eq(fmt.inspect(setmetatable({}, {__tostring = function() return "Point(1, 2)" end})), "Point(1, 2)")
        test.eq(fmt.inspect(setmetatable({}, {__tostring = function() error("boom") end})), "<error in __tostring>")
    end)

    test("colors", function()
        test.eq(fmt.inspect({"s", 1, true}, {color = true}),
            '{\27[32m"s"\27[0m, \27[33m1\27[0m, \27[35mtrue\27[0m}')
    end)
end)

test.describe("small formatters", function()
    test("bytes", function()
        test.eq({fmt.bytes(0), fmt.bytes(1023), fmt.bytes(1024), fmt.bytes(1536000), fmt.bytes(5 * 2 ^ 40)},
            {"0 B", "1023 B", "1 KiB", "1.5 MiB", "5 TiB"})
        test.eq({fmt.bytes(1500, {si = true}), fmt.bytes(1536000, {decimals = 2}), fmt.bytes(-2048)},
            {"1.5 kB", "1.46 MiB", "-2 KiB"})
    end)

    test("number", function()
        test.eq(fmt.number(1234567.891, {decimals = 2}), "1,234,567.89")
        test.eq({fmt.number(0), fmt.number(-1234), fmt.number(999), fmt.number(1000)}, {"0", "-1,234", "999", "1,000"})
        test.eq(fmt.number(1234567.5, {separator = ".", decimal = ","}), "1.234.567,5")
        test.eq(fmt.number(int64("9007199254740993")), "9,007,199,254,740,993")
    end)

    test("ordinal and plural", function()
        local got = {}
        for _, n in ipairs({1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 101, 111, 112, 0}) do got[#got + 1] = fmt.ordinal(n) end
        test.eq(got, {"1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st", "22nd", "23rd", "101st", "111th",
            "112th", "0th"})
        test.eq({fmt.plural(1, "file"), fmt.plural(0, "file"), fmt.plural(3, "child", "children")},
            {"1 file", "0 files", "3 children"})
        test.raises(function() fmt.ordinal(1.5) end, "integer")
    end)

    test("table", function()
        local rows = {{"name", "size"}, {"a.txt", "1 KiB"}, {"日本.md", "12 B"}}
        test.eq(fmt.table(rows, {header = true}), "name     size\n-------  -----\na.txt    1 KiB\n日本.md  12 B\n")
        test.eq(fmt.table(rows, {align = {"left", "right"}}), "name      size\na.txt    1 KiB\n日本.md   12 B\n")
        test.eq(fmt.table({{"a", "b"}, {"1", "22"}}, {header = true, border = "ascii"}),
            "+---+----+\n| a | b  |\n+---+----+\n| 1 | 22 |\n+---+----+\n")
        test.eq(fmt.table({{"a", "b"}, {"1", "22"}}, {header = true, border = "rounded"}),
            "╭───┬────╮\n│ a │ b  │\n├───┼────┤\n│ 1 │ 22 │\n╰───┴────╯\n")
        test.eq(fmt.table({{1, true}, {nil, "x"}}), "1  true\n   x\n", "cells through tostring; nil is empty")
        test.eq(fmt.table({}), "")
    end)

    test("the alias", function()
        test.ok(require("std.fmt") == fmt)
    end)
end)
