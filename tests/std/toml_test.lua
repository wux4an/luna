-- @std.toml (docs/specs/std-toml.md).
local test = require("@std.test")
local toml = require("@std.toml")

local function lines(...)
    return table.concat({...}, "\n") .. "\n"
end

test("scalars", function()
    test.eq(toml.decode(lines(
        's = "text"', "i = -42", "f = 1.5", "e = 1e3", "b = true", "h = 0xff", "u = 1_000")),
        {s = "text", i = -42, f = 1.5, e = 1000, b = true, h = 255, u = 1000})
end)

test("special floats", function()
    local value = toml.decode(lines("a = inf", "b = -inf", "c = nan"))
    test.eq(value.a, math.huge)
    test.eq(value.b, -math.huge)
    test.ok(value.c ~= value.c)
end)

test("strings: basic, literal, multi-line, escapes, UTF-8", function()
    test.eq(toml.decode(lines(
        [[a = "tab\there \u00ef"]],
        [[b = 'C:\path']],
        'c = """',
        'one',
        'two"""',
        "d = 'naïve ✓'")),
        {a = "tab\there ï", b = [[C:\path]], c = "one\ntwo", d = "naïve ✓"})
end)

test("tables, dotted keys, inline tables, arrays of tables", function()
    test.eq(toml.decode(lines(
        "[package]",
        'name = "hello"',
        "meta.tags.first = 1",
        "[build]",
        "point = {x = 1, y = 2}",
        "[[bin]]",
        'name = "a"',
        "[[bin]]",
        'name = "b"')),
        {
            package = {name = "hello", meta = {tags = {first = 1}}},
            build = {point = {x = 1, y = 2}},
            bin = {{name = "a"}, {name = "b"}},
        })
end)

test("arrays are marked, so an empty array is told apart from a table", function()
    local value = toml.decode(lines("a = []", "b = [1, [2, 3], 'x']", "t = {}"))
    test.eq(value.a, {})
    test.ok(getmetatable(value.a) == toml.array)
    test.ok(getmetatable(value.b[2]) == toml.array)
    test.ok(getmetatable(value.t) == nil)
    test.eq(value.b, {1, {2, 3}, "x"})
end)

test("dates and times as RFC 3339 strings", function()
    test.eq(toml.decode(lines(
        "odt = 1979-05-27T07:32:00Z",
        "off = 1979-05-27T00:32:00.999999-07:00",
        "ldt = 1979-05-27T07:32:00",
        "ld = 1979-05-27",
        "lt = 07:32:00.5")),
        {
            odt = "1979-05-27T07:32:00Z",
            off = "1979-05-27T00:32:00.999999-07:00",
            ldt = "1979-05-27T07:32:00",
            ld = "1979-05-27",
            lt = "07:32:00.500000",
        })
end)

test("integers beyond 2^53 are an error", function()
    local value, err = toml.decode("big = 9007199254740993\n")
    test.eq(value, nil)
    test.eq(err, "toml.decode: line 1: big: integer out of the range Lua numbers keep exactly")
end)

test("syntax errors carry the line", function()
    local value, err = toml.decode(lines("a = 1", "b = ", "c = 3"))
    test.eq(value, nil)
    test.ok(err:find("^toml.decode: line 2: "), err)
end)

test("errors carry the code \"invalid\"", function()
    test.eq(select(3, toml.decode("a = ")), "invalid")
    test.eq(select(3, toml.decode("big = 9007199254740993\n")), "invalid")
end)

test("duplicate keys are an error", function()
    local value, err = toml.decode(lines("a = 1", "a = 2"))
    test.eq(value, nil)
    test.ok(err:find("^toml.decode: line 2: "), err)
end)

test("an empty document is an empty table", function()
    test.eq(toml.decode(""), {})
end)

test("the argument must be a string", function()
    test.raises(function() toml.decode(nil) end, "bad argument #1")
end)
