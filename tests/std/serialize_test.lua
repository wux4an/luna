-- @std.serialize (docs/specs/std-serialize.md).
local int64 = require("@std.int64")
local serialize = require("@std.serialize")
local test = require("@std.test")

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

local function round_trip(v)
    local text = serialize.dump(v)
    local back, err = serialize.load(text)
    if err then error(err .. "\n" .. text, 2) end
    return back, text
end

test.describe("dump", function()
    test("compact and deterministic", function()
        test.eq(serialize.dump({true, name = "luna", nested = {1, 2}, [10] = "x", ["end"] = 1, ["a b"] = 2}),
            'return {true, [10] = "x", ["a b"] = 2, ["end"] = 1, name = "luna", nested = {1, 2}}')
        test.eq(serialize.dump("x"), 'return "x"')
        test.eq(serialize.dump(nil), "return nil")
        test.eq(serialize.dump({}), "return {}")
        test.eq(serialize.dump({1, nil, 3}), "return {1, [3] = 3}")
    end)

    test("pretty", function()
        test.eq(serialize.dump({a = {1, 2}, b = {}}, {pretty = true}),
            "return {\n  a = {\n    1,\n    2,\n  },\n  b = {},\n}")
    end)

    test("numbers, strings, int64", function()
        test.eq(serialize.dump({1 / 0, -1 / 0, 0.1, 1e300, -0.5, 2 ^ 53}),
            "return {1/0, -1/0, 0.1, 1e+300, -0.5, 9007199254740992}")
        test.eq(serialize.dump('a"b\\c\n\t\0\1ñ\255'), [[return "a\"b\\c\n\t\000\001ñ\255"]])
        test.eq(serialize.dump({int64("9007199254740993"), int64.unsigned("18446744073709551615")}),
            'return {int64("9007199254740993"), int64.unsigned("18446744073709551615")}')
    end)

    test("what cannot be written raises", function()
        local cycle = {}
        cycle.self = cycle
        test.raises(function() serialize.dump(cycle) end, "a cycle")
        test.raises(function() serialize.dump({f = print}) end, "cannot write a function")
        local deep = {}
        for _ = 1, 1001 do deep = {deep} end
        test.raises(function() serialize.dump(deep) end, "nesting deeper than 1000")
        local shared = {1}
        test.eq(serialize.dump({shared, shared}), "return {{1}, {1}}", "shared tables are written twice")
    end)
end)

test.describe("load", function()
    test("round trips of every type", function()
        local values = {
            0, -1, 1.5, 1 / 3, 1e-300, 2 ^ 63, math.huge, -math.huge, "", "plain", true, false,
            {}, {1, 2, 3}, {a = {b = {c = "d"}}}, {[1.5] = "x", [true] = "y", [-3] = "z"},
            int64("-9223372036854775808"), int64.unsigned("18446744073709551615"),
        }
        for _, v in ipairs(values) do
            local back, text = round_trip(v)
            test.ok(same(back, v), text)
        end
        local nan = round_trip(0 / 0)
        test.ok(nan ~= nan)
        local bytes = {}
        for i = 0, 255 do bytes[#bytes + 1] = string.char(i) end
        local all = table.concat(bytes)
        test.eq(round_trip(all), all, "every byte")
    end)

    test("random values", function()
        local seed = 11
        local function random(n)
            seed = (seed * 1103515245 + 12345) % 2147483648
            return seed % n + 1
        end
        local pieces = {"a", "Z", "\n", "\"", "\\", "\0", "ñ", "\200", "]]", "=", "--"}
        local function value(depth)
            local kind = random(depth > 3 and 4 or 6)
            if kind == 1 then
                local parts = {}
                for i = 1, random(5) - 1 do parts[i] = pieces[random(#pieces)] end
                return table.concat(parts)
            end
            if kind == 2 then return (random(20001) - 10001) / 7 end
            if kind == 3 then return random(2) == 1 end
            if kind == 4 then return random(100) end
            local t = {}
            for i = 1, random(4) - 1 do t[i] = value(depth + 1) end
            for _ = 1, random(3) - 1 do t[value(4)] = value(depth + 1) end
            return t
        end
        for i = 1, 300 do
            local v = value(0)
            local back, text = round_trip(v)
            if not same(back, v) then test.fail(("case %d: %s"):format(i, text)) end
        end
    end)

    test("hand-written text: comments, quotes, long strings, separators", function()
        local v = assert(serialize.load([==[
-- settings
return {
  name = 'luna', --[[ inline ]] tags = {"a"; "b",},
  [ [[long
key]] ] = [=[x]]y]=],
  hex = 0x1F, exp = 1.5e3, neg = -2,
}]==]))
        test.eq(v, {name = "luna", tags = {"a", "b"}, ["long\nkey"] = "x]]y", hex = 31, exp = 1500, neg = -2})
        test.eq(serialize.load("{1, 2}"), {1, 2}, "return is optional")
        test.eq({serialize.load("return nil")}, {nil}, "nil is a value")
    end)

    test("code never runs: anything else is invalid", function()
        for _, text in ipairs({
            "return os.exit()", "return print", "return (function() end)()", "return 1 + 2", "return {x = y}",
            "return {} {}", "return 2/0", "return 1/2", 'return "unfinished', "return {", "return {,}",
            "return {1 2}", "return [==[x]=]", 'return "\\q"', "return int64(1)", "x = 1",
        }) do
            local v, err, code = serialize.load(text)
            test.eq({v, code}, {nil, "invalid"}, text)
            test.ok(err:find("^serialize.load: line %d+, column %d+: "), err)
        end
        test.eq(select(2, serialize.load("return {\n  a = ?\n}")), "serialize.load: line 2, column 7: unexpected \"?\"")
        test.eq(select(3, serialize.load(("{"):rep(1001) .. ("}"):rep(1001))), "invalid", "nesting is limited")
        test.raises(function() serialize.load(1) end, "string expected")
        test.ok(require("std.serialize") == serialize)
    end)
end)
