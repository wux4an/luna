-- @std.iter (docs/specs/std-iter.md).
local iter = require("@std.iter")
local test = require("@std.test")

-- A source that counts how many times it was pulled.
local function counted()
    local source = {pulls = 0}
    source.it = iter.range(1):map(function(x)
        source.pulls = source.pulls + 1
        return x
    end)
    return source
end

test.describe("sources", function()
    test("range, values, ipairs, pairs", function()
        test.eq(iter.range(1, 5):collect(), {1, 2, 3, 4, 5})
        test.eq(iter.range(10, 1, -3):collect(), {10, 7, 4, 1})
        test.eq(iter.range(0, 1, 0.25):collect(), {0, 0.25, 0.5, 0.75, 1})
        test.eq(iter.range(5, 1):collect(), {})
        test.eq(iter.values({"a", "b"}):collect(), {"a", "b"})
        test.eq(iter.ipairs({"a", "b"}):to_map(), {"a", "b"})
        test.eq(iter.pairs({x = 1, y = 2}):to_map(), {x = 1, y = 2})
        test.raises(function() iter.range(1, 2, 0) end, "step cannot be 0")
    end)

    test("chars, bytes, split, from", function()
        test.eq(iter.chars("añ🌙"):collect(), {"a", "ñ", "🌙"})
        test.eq(iter.bytes("AB"):collect(), {65, 66})
        test.eq(iter.split("a,b,,c", ","):collect(), {"a", "b", "", "c"})
        test.eq(iter.split("", ","):collect(), {""})
        test.eq(iter.from(string.gmatch("one two", "%a+")):collect(), {"one", "two"})
        local seen = iter.from(pairs({k = "v"})):to_map()
        test.eq(seen, {k = "v"})
    end)

    test("rep, cycle, chain, zip", function()
        test.eq(iter.rep("x", 3):collect(), {"x", "x", "x"})
        test.eq(iter.cycle({1, 2}):take(5):collect(), {1, 2, 1, 2, 1})
        test.eq(iter.cycle({}):collect(), {})
        test.eq(iter.chain({1, 2}, iter.range(3, 4), {}, {5}):collect(), {1, 2, 3, 4, 5})
        test.eq(iter.zip({1, 2, 3}, {"a", "b"}):to_map(), {[1] = "a", [2] = "b"})
    end)
end)

test.describe("steps", function()
    test("map, filter, flat_map with several values", function()
        test.eq(iter.range(1, 4):map(function(x) return x * x end):collect(), {1, 4, 9, 16})
        test.eq(iter.range(1, 10):filter(function(x) return x % 3 == 0 end):collect(), {3, 6, 9})
        test.eq(iter.pairs({a = 1}):map(function(k, v) return v, k end):to_map(), {[1] = "a"})
        test.eq(iter.values({"a b", "c"}):flat_map(function(s) return iter.split(s, " ") end):collect(),
            {"a", "b", "c"})
        test.eq(iter.values({1, 2, 3}):flat_map(function(x) if x ~= 2 then return {x, x} end end):collect(),
            {1, 1, 3, 3})
    end)

    test("take, skip, take_while, skip_while, enumerate", function()
        test.eq(iter.range(1):take(3):collect(), {1, 2, 3})
        test.eq(iter.range(1, 5):skip(3):collect(), {4, 5})
        test.eq(iter.range(1, 2):skip(5):collect(), {})
        test.eq(iter.range(1):take_while(function(x) return x < 4 end):collect(), {1, 2, 3})
        test.eq(iter.range(1, 6):skip_while(function(x) return x < 4 end):collect(), {4, 5, 6})
        local pairs_seen = {}
        for i, v in iter.values({"a", "b"}):enumerate() do pairs_seen[#pairs_seen + 1] = i .. v end
        test.eq(pairs_seen, {"1a", "2b"})
    end)

    test("chunks, windows, unique, tap", function()
        test.eq(iter.range(1, 5):chunks(2):collect(), {{1, 2}, {3, 4}, {5}})
        test.eq(iter.range(1, 4):windows(2):collect(), {{1, 2}, {2, 3}, {3, 4}})
        test.eq(iter.range(1, 1):windows(2):collect(), {})
        test.eq(iter.values({1, 2, 1, 3, 2}):unique():collect(), {1, 2, 3})
        local tapped = {}
        iter.range(1, 3):tap(function(x) tapped[#tapped + 1] = x end):count()
        test.eq(tapped, {1, 2, 3})
    end)
end)

test.describe("consumers", function()
    test("reduce, sum, count, first, last, nth, min, max", function()
        test.eq(iter.range(1, 100):reduce(function(a, b) return a + b end), 5050)
        test.eq(iter.range(1, 3):reduce(function(acc, x) return acc .. x end, ""), "123")
        test.eq(iter.range(1, 0):reduce(function(a, b) return a + b end), nil)
        test.eq({iter.range(1, 4):sum(), iter.range(1, 4):count()}, {10, 4})
        test.eq({iter.range(5, 9):first(), iter.range(5, 9):last(), iter.range(5, 9):nth(2)}, {5, 9, 6})
        test.eq({iter.values({3, 1, 2}):min(), iter.values({3, 1, 2}):max()}, {1, 3})
        test.eq(iter.values({"aa", "b", "ccc"}):max(function(s) return #s end), "ccc")
        test.eq(iter.range(1, 0):first(), nil)
    end)

    test("any, all, each, join", function()
        test.eq({iter.range(1, 5):any(function(x) return x > 4 end), iter.range(1, 5):all(function(x) return x > 0 end)},
            {true, true})
        test.eq(iter.range(1, 0):all(function() return false end), true)
        local seen = {}
        iter.values({"x", "y"}):each(function(v) seen[#seen + 1] = v end)
        test.eq(seen, {"x", "y"})
        test.eq(iter.range(1, 3):join(", "), "1, 2, 3")
    end)
end)

test.describe("laziness", function()
    test("nothing runs before a consumer; take stops pulling", function()
        local source = counted()
        local squares = source.it:map(function(x) return x * x end)
        test.eq(source.pulls, 0)
        test.eq(squares:take(5):collect(), {1, 4, 9, 16, 25})
        test.eq(source.pulls, 5)
    end)

    test("any stops at the first match", function()
        local source = counted()
        source.it:any(function(x) return x == 3 end)
        test.eq(source.pulls, 3)
    end)

    test("for loops and single use", function()
        local it = iter.range(1, 3)
        local sum = 0
        for x in it do sum = sum + x end
        test.eq(sum, 6)
        test.eq(it:collect(), {}, "an iterator is used once")
        test.raises(function() iter.range(1):map(1) end, "function expected")
        test.ok(require("std.iter") == iter)
    end)
end)
