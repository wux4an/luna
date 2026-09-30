-- @std.json (docs/specs/std-json.md).
local json = require("@std.json")
local test = require("@std.test")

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
