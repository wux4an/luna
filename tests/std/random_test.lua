-- @std.random (docs/specs/std-random.md): xoshiro256** seeded through
-- SplitMix64 gives the same sequences on every target (this file also runs
-- as a binary under qemu), the helpers keep their contracts, and the
-- system's CSPRNG is behind random.secure and random.bytes.
local random = require("@std.random")
local int64 = require("@std.int64")
local test = require("@std.test")

local u = int64.unsigned

-- The next raw 64-bit output: the whole unsigned range.
local function raw(rng)
    return tostring(rng:int(u(0), int64.umax))
end

test.describe("reproducible generators", function()
    test("reference outputs (xoshiro256** seeded by SplitMix64)", function()
        local cases = {
            [0] = {"11091344671253066420", "13793997310169335082", "1900383378846508768", "7684712102626143532",
                "13521403990117723737"},
            [42] = {"1546998764402558742", "6990951692964543102", "12544586762248559009", "17057574109182124193",
                "18295552978065317476"},
            [-1] = {"10328197420357168392", "14156678507024973869", "9357971779955476126", "13791585006304312367",
                "10463432026814718762"},
        }
        for seed, expected in pairs(cases) do
            local rng = random.new(seed)
            local got = {}
            for i = 1, 5 do got[i] = raw(rng) end
            test.eq(got, expected, "seed " .. seed)
        end
    end)

    test("seeds: numbers, int64 and strings (FNV-1a 64)", function()
        test.eq(raw(random.new(int64(42))), "1546998764402558742")
        test.eq(raw(random.new(u("0xffffffffffffffff"))), "10328197420357168392")
        local rng = random.new("luna")
        test.eq({raw(rng), raw(rng), raw(rng)}, {"9455872385365853071", "13699152647470961163", "16642602594985722673"})
    end)

    test("float has 53 random bits in [0, 1)", function()
        local rng = random.new(42)
        test.eq({rng:float(), rng:float(), rng:float()}, {0.08386297105988216, 0.3789802506626686, 0.6800434110281394})
    end)

    test("seed restarts the sequence; generators are independent", function()
        local a, b = random.new(7), random.new(7)
        local first = raw(a)
        test.eq(raw(b), first)
        raw(a)
        a:seed(7)
        test.eq(raw(a), first)
        test.raises(function() random.new(1.5) end, "seed")
        test.raises(function() random.new({}) end, "seed")
    end)

    test("unseeded generators differ", function()
        test.ok(raw(random.new()) ~= raw(random.new()))
    end)
end)

test.describe("int", function()
    test("bounds are inclusive and respected", function()
        local rng = random.new(1)
        local seen = {}
        for _ = 1, 2000 do
            local n = rng:int(1, 6)
            test.ok(n >= 1 and n <= 6 and n == math.floor(n), "in range: " .. n)
            seen[n] = true
        end
        test.eq(#seen, 6)
        test.eq(rng:int(5, 5), 5)
        for _ = 1, 100 do
            local n = rng:int(-3, -1)
            test.ok(n >= -3 and n <= -1)
        end
        local big = rng:int(-2 ^ 53, 2 ^ 53)
        test.ok(big >= -2 ^ 53 and big <= 2 ^ 53)
    end)

    test("int64 bounds give int64", function()
        local rng = random.new(3)
        for _ = 1, 100 do
            local n = rng:int(int64.max - 10, int64.max)
            test.ok(int64.is(n) and n >= int64.max - 10)
            local m = rng:int(int64.min, int64.min + 1)
            test.ok(m == int64.min or m == int64.min + 1)
        end
        test.ok(rng:int(int64(1), 3):lt(4), "a number bound takes the int64's kind")
        test.ok(rng:int(u(0), int64.umax):is_unsigned())
    end)

    test("uniform: chi-square sanity", function()
        local rng = random.new(2024)
        local counts, draws = {0, 0, 0, 0, 0, 0, 0, 0, 0, 0}, 50000
        for _ = 1, draws do
            local n = rng:int(1, 10)
            counts[n] = counts[n] + 1
        end
        local expected, chi = draws / 10, 0
        for i = 1, 10 do chi = chi + (counts[i] - expected) ^ 2 / expected end
        test.ok(chi < 27.88, "chi-square with 9 degrees of freedom (p = 0.001): " .. chi)
    end)

    test("bad bounds raise", function()
        local rng = random.new(1)
        test.raises(function() rng:int(5, 1) end, "empty interval")
        test.raises(function() rng:int(1.5, 3) end, "integer")
        test.raises(function() rng:int(1, 2 ^ 60) end, "int64")
        test.raises(function() rng:int(int64(1), u(3)) end, "signed and unsigned")
        test.raises(function() rng:int("1", 2) end, "number or int64 expected")
    end)
end)

test.describe("helpers", function()
    test("bool and normal", function()
        local rng = random.new(5)
        local trues = 0
        for _ = 1, 10000 do if rng:bool() then trues = trues + 1 end end
        test.ok(trues > 4700 and trues < 5300, "bool(): " .. trues)
        trues = 0
        for _ = 1, 10000 do if rng:bool(0.1) then trues = trues + 1 end end
        test.ok(trues > 850 and trues < 1150, "bool(0.1): " .. trues)
        test.eq({rng:bool(0), rng:bool(1)}, {false, true})
        local sum, squares, n = 0, 0, 20000
        for _ = 1, n do
            local x = rng:normal(10, 2)
            sum, squares = sum + x, squares + x * x
        end
        local mean = sum / n
        local stdev = math.sqrt(squares / n - mean * mean)
        test.ok(math.abs(mean - 10) < 0.1 and math.abs(stdev - 2) < 0.1, ("mean %f, stdev %f"):format(mean, stdev))
        test.raises(function() rng:bool(1.5) end, "probability")
    end)

    test("choice, shuffle, sample", function()
        local rng = random.new(9)
        local list = {"a", "b", "c", "d", "e"}
        local seen = {}
        for _ = 1, 200 do seen[rng:choice(list)] = true end
        test.eq(seen, {a = true, b = true, c = true, d = true, e = true})
        test.eq(rng:choice({}), nil)
        local copy = {1, 2, 3, 4, 5, 6, 7, 8, 9, 10}
        test.ok(rng:shuffle(copy) == copy, "in place")
        table.sort(copy)
        test.eq(copy, {1, 2, 3, 4, 5, 6, 7, 8, 9, 10})
        local s = rng:sample(list, 3)
        test.eq(#s, 3)
        local distinct = {}
        for _, v in ipairs(s) do distinct[v] = true end
        test.eq((function() local n = 0 for _ in pairs(distinct) do n = n + 1 end return n end)(), 3)
        test.eq(#list, 5, "sample does not change the list")
        test.eq(rng:sample(list, 0), {})
        test.raises(function() rng:sample(list, 6) end, "sample")
    end)

    test("weighted picks keys or indexes proportionally", function()
        local rng = random.new(11)
        local counts = {common = 0, rare = 0}
        for _ = 1, 10000 do
            local k = rng:weighted({common = 9, rare = 1})
            counts[k] = counts[k] + 1
        end
        test.ok(counts.rare > 850 and counts.rare < 1150, "rare: " .. counts.rare)
        local idx = {0, 0, 0}
        for _ = 1, 6000 do
            local i = rng:weighted({1, 0, 2})
            idx[i] = idx[i] + 1
        end
        test.eq(idx[2], 0, "a zero weight is never picked")
        test.ok(idx[3] > idx[1] * 1.7, "proportional")
        test.raises(function() rng:weighted({a = -1, b = 2}) end, "negative")
        test.raises(function() rng:weighted({a = 0}) end, "zero")
        test.raises(function() rng:weighted({}) end, "zero")
    end)

    test("bytes", function()
        local rng = random.new(1)
        test.eq(#rng:bytes(0), 0)
        test.eq(#rng:bytes(13), 13)
        test.eq(random.new(1):bytes(16), random.new(1):bytes(16), "reproducible")
        test.raises(function() rng:bytes(-1) end, "bad argument")
    end)
end)

test.describe("secure and module functions", function()
    test("random.secure has the same methods, from the CSPRNG", function()
        local s = random.secure
        local n = s:int(1, 6)
        test.ok(n >= 1 and n <= 6)
        test.ok(s:float() < 1)
        test.eq(#s:bytes(32), 32)
        test.ok(s:bytes(16) ~= s:bytes(16))
        test.ok(s:choice({1, 2}) ~= nil)
        test.raises(function() s:seed(1) end, "secure")
    end)

    test("module functions use a system-seeded generator", function()
        local n = random.int(1, 6)
        test.ok(n >= 1 and n <= 6)
        test.ok(random.float() < 1)
        test.eq(#random.bytes(24), 24)
        test.ok(random.bytes(16) ~= random.bytes(16))
        local k = random.secure_int(10, 20)
        test.ok(k >= 10 and k <= 20)
        test.eq(#random.shuffle({1, 2, 3}), 3)
        test.ok(random.choice({"x"}) == "x")
        test.eq(#random.sample({1, 2, 3}, 2), 2)
        test.ok(random.weighted({a = 1}) == "a")
        test.ok(type(random.bool()) == "boolean")
        test.ok(type(random.normal()) == "number")
    end)

    test("math.random is untouched; the alias", function()
        math.randomseed(1)
        local a = math.random(1000)
        random.int(1, 6)
        math.randomseed(1)
        test.eq(math.random(1000), a)
        test.ok(require("std.random") == random)
    end)
end)
