-- @std.json (docs/specs/std-json.md, std-json-plus.md), with
-- JSONTestSuite's parsing cases (fetched into build/testdata/ through
-- scripts/deps.lock; tests run from the repository root).
local fs = require("@std.fs")
local int64 = require("@std.int64")
local json = require("@std.json")
local test = require("@std.test")

local SUITE = "build/testdata/JSONTestSuite/test_parsing"

test.describe("encode", function()
    test("scalars", function()
        test.eq(json.encode("hello"), '"hello"')
        test.eq(json.encode(42), "42")
        test.eq(json.encode(-1.5), "-1.5")
        test.eq(json.encode(1e20), "1e+20")
        test.eq(json.encode(true), "true")
        test.eq(json.encode(json.null), "null")
    end)

    test("escapes and UTF-8", function()
        test.eq(json.encode('a"b\\c\n\t'), '"a\\"b\\\\c\\n\\t"')
        test.eq(json.encode("naïve ✓ 日本"), '"naïve ✓ 日本"')
    end)

    test("array: keys 1..n", function()
        test.eq(json.encode({1, "two", true, json.null}), '[1,"two",true,null]')
    end)

    test("empty table is an object; json.array marks it as an array", function()
        test.eq(json.encode({}), "{}")
        test.eq(json.encode(json.array()), "[]")
        test.eq(json.encode(json.array({})), "[]")
        test.eq(json.encode({a = json.array()}), '{"a":[]}')
    end)

    test("object; numeric keys as strings", function()
        test.eq(json.encode({a = 1}), '{"a":1}')
        local mixed = json.decode(json.encode({[1] = "x", [3] = "y"}))
        test.eq(mixed, {["1"] = "x", ["3"] = "y"})
        local with_name = json.decode(json.encode({"x", name = "n"}))
        test.eq(with_name, {["1"] = "x", name = "n"})
    end)

    test("nested", function()
        test.eq(json.encode({list = {{id = 1}}}), '{"list":[{"id":1}]}')
    end)

    test("pretty", function()
        test.eq(json.encode({a = {1}}, {pretty = true}), '{\n\t"a":\t[1]\n}')
    end)

    test("errors: cycle, NaN, infinity, function, boolean key", function()
        local cycle = {}
        cycle.self = cycle
        test.raises(function() json.encode(cycle) end, "json.encode: at .self: table with a cycle")
        test.raises(function() json.encode({x = {0 / 0}}) end, "json.encode: at .x[1]: unrepresentable number (nan)")
        test.raises(function() json.encode(math.huge) end, "unrepresentable number (inf)")
        test.raises(function() json.encode({f = print}) end, "json.encode: at .f: unsupported value of type function")
        test.raises(function() json.encode({[true] = 1}) end, "unsupported key of type boolean")
        test.raises(function() json.encode("a\0b") end, "NUL byte")
    end)

    test("errors: excessive nesting", function()
        local deep = {}
        local node = deep
        for _ = 1, 1100 do
            node[1] = {}
            node = node[1]
        end
        test.raises(function() json.encode(deep) end, "nesting deeper than 1000")
    end)

    test("json.array does not overwrite another metatable", function()
        test.raises(function() json.array(setmetatable({}, {})) end, "already has a metatable")
    end)
end)

test.describe("decode", function()
    test("object and array", function()
        local value = json.decode('{"name":"Alice","age":30,"tags":["a","b"]}')
        test.eq(value, {name = "Alice", age = 30, tags = {"a", "b"}})
    end)

    test("null is json.null and keeps its position", function()
        local value = json.decode('[1,null,3]')
        test.eq(#value, 3)
        test.ok(value[2] == json.null)
        test.eq(json.decode('{"a":null}').a, json.null)
    end)

    test("lossless round trip: [], {}, null", function()
        for _, text in ipairs({"[]", "{}", '{"a":[]}', "[null]", '[[],{}]', '{"a":{"b":[1,2,{"c":null}]}}'}) do
            test.eq(json.encode(json.decode(text)), text)
        end
    end)

    test("numbers", function()
        test.eq(json.decode("[0,-1,2.5,1e3,-2E-2]"), {0, -1, 2.5, 1000, -0.02})
    end)

    test("escapes and UTF-8", function()
        test.eq(json.decode('"a\\"b\\u00ef\\n"'), 'a"bï\n')
        test.eq(json.decode('"naïve 日本"'), "naïve 日本")
    end)

    test("duplicate keys: the last one wins", function()
        test.eq(json.decode('{"a":1,"a":2}'), {a = 2})
    end)

    test("invalid: nil and an error with line and column", function()
        local value, err = json.decode('{\n  "a": 1,\n  "b": x\n}')
        test.eq(value, nil)
        test.eq(err, "json.decode: line 3, column 8: unexpected character 'x'")
        value, err = json.decode('[1, 2')
        test.eq(value, nil)
        test.eq(err, "json.decode: line 1, column 6: unexpected end of text")
        test.eq(select(2, json.decode("")), "json.decode: line 1, column 1: unexpected end of text")
        test.eq(select(2, json.decode("[1] 2")), "json.decode: line 1, column 5: unexpected character '2'")
    end)

    test("invalid: the code is \"invalid\"", function()
        test.eq({json.decode("[1, 2")}, {nil, "json.decode: line 1, column 6: unexpected end of text", "invalid"})
        test.eq(select(3, json.decode("")), "invalid")
    end)

    test("invalid: a byte that is not printable is shown in hex", function()
        test.eq(select(2, json.decode("[\128]")), "json.decode: line 1, column 2: unexpected byte 0x80")
        test.eq(select(2, json.decode("\0")), "json.decode: line 1, column 1: unexpected byte 0x00")
    end)

    test("invalid: control characters are not whitespace", function()
        test.eq(select(2, json.decode("[\1]")), "json.decode: line 1, column 2: unexpected byte 0x01")
        test.eq(select(2, json.decode('"a\31b"')), "json.decode: line 1, column 3: unexpected byte 0x1f")
        test.eq(json.decode(" \t\r\n[1]\n"), {1})
    end)

    test("argument that is not a string: error", function()
        test.raises(function() json.decode(nil) end, "bad argument #1")
    end)
end)

test("std.json alias", function()
    test.ok(require("std.json") == json)
    test.eq(tostring(json.null), "json.null")
end)

test.describe("JSONC", function()
    test("comments and trailing commas, everywhere", function()
        local text = [[
// settings
{
  /* the editor */ "tabSize": 4, // spaces
  "rulers": [80, 120,], /* end */
  "files": {"exclude": {"**/.git": true,},},
}
// done]]
        test.eq(json.decode(text, {comments = true}),
            {tabSize = 4, rulers = {80, 120}, files = {exclude = {["**/.git"] = true}}})
        test.eq(json.decode("[1,/**/2]//x", {comments = true}), {1, 2})
        test.eq(json.decode('"// not a comment"', {comments = true}), "// not a comment")
    end)

    test("rejected without the option; bad comments", function()
        test.eq(select(2, json.decode("[1] // x")), "json.decode: line 1, column 5: unexpected character '/'")
        test.eq(select(2, json.decode("[1,]")), "json.decode: line 1, column 4: unexpected character ']'")
        test.eq(select(2, json.decode("[1, /* x", {comments = true})),
            "json.decode: line 1, column 5: unterminated comment")
        test.eq(select(2, json.decode("[,]", {comments = true})), "json.decode: line 1, column 2: unexpected character ','")
        test.eq(select(2, json.decode("{,}", {comments = true})), "json.decode: line 1, column 2: unexpected character ','")
        test.eq(select(2, json.decode("[1,,]", {comments = true})), "json.decode: line 1, column 4: unexpected character ','")
    end)
end)

test.describe("exact integers", function()
    test("within 2^53 numbers, beyond int64", function()
        local v = json.decode("[9007199254740992, -9007199254740992, 9007199254740993, -9007199254740993, "
            .. "9223372036854775807, -9223372036854775808, 9223372036854775808, 1.5e300, 12.0]")
        test.eq({type(v[1]), v[1], v[2]}, {"number", 2 ^ 53, -2 ^ 53})
        test.ok(v[3] == int64("9007199254740993") and v[4] == int64("-9007199254740993"))
        test.ok(v[5] == int64("9223372036854775807") and v[6] == int64("-9223372036854775808"))
        test.eq({type(v[7]), v[7], v[8], v[9]}, {"number", 2 ^ 63, 1.5e300, 12}, "beyond int64 and fractions are numbers")
        test.eq(json.decode("9007199254740993", {int64 = false}), 2 ^ 53)
    end)

    test("every int64 boundary round-trips", function()
        for _, text in ipairs({"9007199254740993", "-9007199254740993", "9223372036854775807",
            "-9223372036854775808", "123456789012345678"}) do
            test.eq(json.encode(json.decode(text)), text)
        end
        test.eq(json.encode(json.decode('{"id":9007199254740993}')), '{"id":9007199254740993}')
    end)

    test("nesting is limited to 1000 levels", function()
        test.eq(#json.decode(("["):rep(1000) .. ("]"):rep(1000)), 1)
        test.eq(select(2, json.decode(("["):rep(1001) .. ("]"):rep(1001))),
            "json.decode: line 1, column 1001: nesting deeper than 1000 levels")
    end)

    test("strings: escapes, surrogates, UTF-8", function()
        test.eq(json.decode([["\ud83c\udf19 \u00e9 \ud800 \/"]]), "🌙 é \239\191\189 /")
        test.eq(select(2, json.decode('"\\x"')), "json.decode: line 1, column 3: unexpected character 'x'")
        test.eq(select(2, json.decode('"\\u12"')), "json.decode: line 1, column 4: invalid \\u escape")
        test.eq(select(2, json.decode('"\192\128"')), "json.decode: line 1, column 2: unexpected byte 0xc0")
    end)
end)

test.describe("JSON Lines", function()
    local LOG = '{"type":"start","id":1}\n\n{"type":"stop","id":9007199254740993}\r\nnot json\n[1, 2]\nfalse\n'

    test("from a string: values, blank lines skipped, errors as items", function()
        local seen = {}
        for value, err, code in json.lines(LOG) do
            seen[#seen + 1] = err and ("error " .. err .. " " .. code) or value
        end
        test.eq(#seen, 5)
        test.eq(seen[1], {type = "start", id = 1})
        test.ok(seen[2].id == int64("9007199254740993"))
        test.eq(seen[3], "error json.lines: line 4, column 2: unexpected character 'o' invalid")
        test.eq(seen[4], {1, 2})
        test.eq(seen[5], false, "a line with false is a value")
    end)

    test("from a file", function()
        local path = assert(fs.temp_file())
        assert(fs.write(path, LOG))
        local file = assert(fs.open(path))
        local count = 0
        for value, err in json.lines(file) do
            if not err then count = count + 1 end
        end
        file:close()
        test.eq(count, 4)
        count = 0
        for _, err in json.lines(assert(fs.lines(path))) do
            if not err then count = count + 1 end
        end
        test.eq(count, 4, "from a line iterator")
        fs.remove(path)
    end)

    test("encode_lines and arguments", function()
        test.eq(json.encode_lines({{a = 1}, {b = {1, 2}}, "x"}), '{"a":1}\n{"b":[1,2]}\n"x"\n')
        test.eq(json.encode_lines({}), "")
        test.raises(function() json.lines(1) end, "string, line iterator or readable expected")
        test.raises(function() json.encode_lines("x") end, "table expected")
        test.raises(function() json.decode("1", 1) end, "table expected")
    end)
end)

-- Cases where luna's choice and JSONTestSuite's expectation differ.
local KNOWN = {}

test("JSONTestSuite: y_ accepted, n_ rejected", function()
    local files = assert(fs.list(SUITE), "JSONTestSuite missing: build with xmake, run from the root")
    local counts, wrong = {y = 0, n = 0}, {}
    for _, name in ipairs(files) do
        local kind = name:match("^([yn])_.*%.json$")
        if kind and not KNOWN[name] then
            counts[kind] = counts[kind] + 1
            local ok = json.decode(assert(fs.read(SUITE .. "/" .. name))) ~= nil
            if ok ~= (kind == "y") then wrong[#wrong + 1] = name end
        end
    end
    test.ok(counts.y > 90 and counts.n > 180, ("y_ %d, n_ %d"):format(counts.y, counts.n))
    test.eq(wrong, {})
end)

test("JSONTestSuite: i_ cases never crash", function()
    for _, name in ipairs(assert(fs.list(SUITE))) do
        if name:match("^i_.*%.json$") then json.decode(assert(fs.read(SUITE .. "/" .. name))) end
    end
end)
