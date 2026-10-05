-- @std.toml (docs/specs/std-toml.md).
local test = require("@std.test")
local fs = require("@std.fs")
local int64 = require("@std.int64")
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

test("integers beyond 2^53 are int64, exact", function()
    local int64 = require("@std.int64")
    local value = assert(toml.decode("big = 9007199254740993\nmin = -9223372036854775808\nmax = 9223372036854775807\nok = 9007199254740992\n"))
    test.ok(value.big == int64("9007199254740993"))
    test.ok(value.min == int64("-9223372036854775808") and value.max == int64("9223372036854775807"))
    test.eq({type(value.ok), value.ok}, {"number", 2 ^ 53})
end)

test("syntax errors carry the line", function()
    local value, err = toml.decode(lines("a = 1", "b = ", "c = 3"))
    test.eq(value, nil)
    test.ok(err:find("^toml.decode: line 2: "), err)
end)

test("errors carry the code \"invalid\"", function()
    test.eq(select(3, toml.decode("a = ")), "invalid")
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

-- Deep equality ignoring metatables, with NaN equal to NaN.
local function same(a, b)
    if a == b then return true end
    if type(a) == "number" and type(b) == "number" then return a ~= a and b ~= b end
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    for k, v in pairs(a) do
        if not same(v, b[k]) then return false end
    end
    for k in pairs(b) do
        if a[k] == nil then return false end
    end
    return true
end

test.describe("encode", function()
    test("sections, lists of tables, sorted keys", function()
        test.eq(toml.encode({
            package = {name = "app", version = "0.1.0"},
            dependencies = {json = "^1.2"},
            servers = {{name = "a", port = 80, tls = {cert = "c"}}, {name = "b", port = 81}},
            title = "Demo",
        }), table.concat({
            'title = "Demo"', "",
            "[dependencies]", 'json = "^1.2"', "",
            "[package]", 'name = "app"', 'version = "0.1.0"', "",
            "[[servers]]", 'name = "a"', "port = 80", "",
            "[servers.tls]", 'cert = "c"', "",
            "[[servers]]", 'name = "b"', "port = 81", ""}, "\n"))
        test.eq(toml.encode({}), "")
        test.eq(toml.encode({a = {b = {c = 1}}}, {indent = "  "}), "[a]\n\n  [a.b]\n  c = 1\n")
    end)

    test("values: strings, numbers, booleans, arrays, inline tables, dates", function()
        test.eq(toml.encode({s = 'a "q" \\ \t\1'}), 's = "a \\"q\\" \\\\ \\t\\u0001"\n')
        test.eq(toml.encode({s = "two\nlines"}), 's = """\ntwo\nlines"""\n')
        test.eq(toml.encode({["a b"] = 1, ["é"] = 2, ok_1 = 3}), '"a b" = 1\nok_1 = 3\n"é" = 2\n', "keys sorted by their bytes")
        test.eq(toml.encode({i = 42, f = 0.5, e = 1e300, n = -0.25, inf = math.huge, ninf = -math.huge}),
            "e = 1e+300\nf = 0.5\ni = 42\ninf = inf\nn = -0.25\nninf = -inf\n")
        test.eq(toml.encode({nan = 0 / 0}), "nan = nan\n")
        test.eq(toml.encode({b = true, list = {1, 2}, empty = toml.array(), nested = {{1}, {"x"}},
            mixed = {1, {x = 1}}}), 'b = true\nempty = []\nlist = [1, 2]\nmixed = [1, { x = 1 }]\nnested = [[1], ["x"]]\n')
        test.eq(toml.encode({big = int64("9007199254740993"), min = int64("-9223372036854775808")}),
            "big = 9007199254740993\nmin = -9223372036854775808\n")
        test.eq(toml.encode({d = toml.date("2026-10-04"), t = toml.date("07:32:00"),
            dt = toml.date("1979-05-27T07:32:00.5-07:00")}),
            "d = 2026-10-04\ndt = 1979-05-27T07:32:00.5-07:00\nt = 07:32:00\n")
        test.eq(toml.encode({e = {}}), "[e]\n", "an unmarked empty table is a table")
    end)

    test("dates", function()
        for _, ok in ipairs({"2024-02-29", "1979-05-27 07:32:00", "1979-05-27T07:32:00Z", "23:59:60.123"}) do
            test.ok(toml.date(ok), ok)
        end
        for _, bad in ipairs({"2023-02-29", "2026-13-01", "2026-1-01", "25:00:00", "07:32", "1979-05-27T07:32:00+25:00",
            "07:32:00.", "x"}) do
            test.eq(select(3, toml.date(bad)), "invalid", bad)
        end
        test.eq(tostring(toml.date("2026-10-04")), "2026-10-04")
    end)

    test("values TOML cannot hold raise with their path", function()
        test.raises(function() toml.encode({f = print}) end, "toml.encode: a function (TOML cannot hold it) at f")
        test.raises(function() toml.encode({a = {1, nil, 3}}) end, "a list with a nil hole at a")
        test.raises(function() toml.encode({a = {1, x = 2}}) end, "a table with both list items and other keys at a")
        test.raises(function() toml.encode({a = {[1.5] = 1}}) end, "a number key (TOML keys are strings) at a")
        test.raises(function() toml.encode({a = {b = "\255"}}) end, "a string that is not UTF-8 at a.b")
        test.raises(function() toml.encode({n = int64.unsigned("18446744073709551615")}) end, "beyond TOML's 64-bit range at n")
        local cycle = {}
        cycle.self = cycle
        test.raises(function() toml.encode(cycle) end, "a cycle")
        local list = {}
        list[1] = {list}
        test.raises(function() toml.encode({l = list}) end, "a cycle")
        test.raises(function() toml.encode({1, 2}) end, "an array (the document is a table)")
        test.raises(function() toml.encode("x") end, "table expected")
    end)

    test("toml.array marks; decoded arrays keep the mark", function()
        local t = toml.array({1})
        test.ok(getmetatable(t) == toml.array)
        test.ok(getmetatable(toml.decode("a = []").a) == toml.array)
        test.eq(toml.encode(assert(toml.decode("a = []\nb = {}\n"))), "a = []\n\n[b]\n")
        test.raises(function() toml.array(setmetatable({}, {})) end, "already has a metatable")
    end)

    test("toml-test's valid documents decode, encode and decode to the same value", function()
        local root = "build/testdata/toml-test/tests/valid"
        local function files(dir, out)
            for _, name in ipairs(assert(fs.list(dir), "toml-test missing: build with xmake, run from the root")) do
                local path = dir .. "/" .. name
                if fs.is_dir(path) then files(path, out) elseif name:match("%.toml$") then out[#out + 1] = path end
            end
            return out
        end
        local ran, failures = 0, {}
        for _, path in ipairs(files(root, {})) do
            local value = toml.decode(assert(fs.read(path)))
            if value then -- what tomlc17 decodes
                ran = ran + 1
                local ok, text = pcall(toml.encode, value)
                local back = ok and toml.decode(text)
                if not back or not same(back, value) then
                    failures[#failures + 1] = path:sub(#root + 2) .. ": " .. (ok and (text or "") or text)
                end
            end
        end
        test.ok(ran > 200, "documents: " .. ran)
        test.eq(failures, {})
    end)
end)
