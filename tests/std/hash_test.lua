-- @std.hash (docs/specs/std-hash.md): published check values, xxHash's
-- sanity vectors, seeds, hex output, streaming.
local hash = require("@std.hash")
local int64 = require("@std.int64")
local test = require("@std.test")

local u = int64.unsigned
local PRIME32 = 2654435761
local PRIME64 = u("11400714785074694797")

-- xxHash's sanity buffer (cli/xsum_sanity_check.c, XSUM_fillTestBuffer).
local sanity
do
    local t, gen = {}, u(PRIME32)
    for i = 1, 2367 do
        t[i] = string.char(gen:rshift(56):tonumber())
        gen = gen * PRIME64
    end
    sanity = table.concat(t)
end

local function hex32(n) return ("%08x"):format(n) end

local NAMES = {"crc32", "crc32c", "crc64", "adler32", "fnv1a32", "fnv1a64", "murmur3", "xxh32", "xxh64", "xxh3"}

test.describe("check values", function()
    test("CRCs and Adler-32", function()
        test.eq(hash.crc32("123456789"), 0xcbf43926)
        test.eq(hash.crc32c("123456789"), 0xe3069283)
        test.ok(hash.crc64("123456789") == u("0x995dc9bbdf1939fa"))
        test.eq(hash.adler32("Wikipedia"), 0x11e60398)
        test.eq({hash.crc32(""), hash.crc32c(""), hash.adler32("")}, {0, 0, 1})
        test.ok(hash.crc64("") == u(0))
        test.eq(hash.crc32("luna"), 3276090107)
        local long = sanity:rep(3)
        test.eq(hash.crc32(long), hash.crc32(long:sub(1000), hash.crc32(long:sub(1, 999))))
    end)

    test("seeds continue a CRC or Adler-32, as zlib", function()
        test.eq(hash.crc32("na", hash.crc32("lu")), hash.crc32("luna"))
        test.eq(hash.crc32c("na", hash.crc32c("lu")), hash.crc32c("luna"))
        test.eq(hash.adler32("na", hash.adler32("lu")), 72352177)
        test.eq(hash.adler32("luna"), 72352177)
    end)

    test("FNV-1a", function()
        test.eq({hash.fnv1a32(""), hash.fnv1a32("a"), hash.fnv1a32("foobar")}, {0x811c9dc5, 0xe40c292c, 0xbf9cf968})
        test.eq({hash.fnv1a64(""):tohex(), hash.fnv1a64("a"):tohex(), hash.fnv1a64("foobar"):tohex()},
            {"cbf29ce484222325", "af63dc4c8601ec8c", "85944171f73967e8"})
    end)

    test("MurmurHash3 x86_32", function()
        test.eq({hash.murmur3(""), hash.murmur3("", 1), hash.murmur3("", 0xffffffff)}, {0, 0x514e28b7, 0x81f16f39})
        test.eq(hash.murmur3("\0\0\0\0"), 0x2362f9de)
        test.eq(hash.murmur3("Hello, world!", 1234), 0xfaf6cdb3)
        test.eq(hash.murmur3("The quick brown fox jumps over the lazy dog"), 0x2e4ff723)
    end)

    test("xxHash sanity vectors", function()
        local xxh32 = {{0, 0, 0x02CC5D05}, {0, PRIME32, 0x36B78AE7}, {1, 0, 0xCF65B03E}, {1, PRIME32, 0xB4545AA4},
            {14, 0, 0x1208E7E2}, {14, PRIME32, 0x6AF1D1FE}, {222, 0, 0x5BD11DBD}, {222, PRIME32, 0x58803C5F}}
        for _, v in ipairs(xxh32) do
            test.eq(hash.xxh32(sanity:sub(1, v[1]), v[2]), v[3], "xxh32 " .. v[1])
        end
        local xxh64 = {{0, 0, "ef46db3751d8e999"}, {0, PRIME32, "ac75fda2929b17ef"}, {1, 0, "e934a84adb052768"},
            {1, PRIME32, "5014607643a9b4c3"}, {4, 0, "9136a0dca57457ee"}, {14, 0, "8282dcc4994e35c8"},
            {14, PRIME32, "c3bd6bf63deb6df0"}, {222, 0, "b641ae8cb691c174"}, {222, PRIME32, "20cb8ab7ae10c14a"}}
        for _, v in ipairs(xxh64) do
            test.eq(hash.xxh64(sanity:sub(1, v[1]), v[2]):tohex(), v[3], "xxh64 " .. v[1])
        end
        local xxh3 = {{0, "2d06800538d394c2", "a8a6b918b2f0364a"}, {1, "c44bdff4074eecdb", "032be332dd766ef8"},
            {6, "27b56a84cd2d7325", "84589c116ab59ab9"}, {12, "a713daf0dfbb77e7", "e7303e1b2336de0e"},
            {24, "a3fe70bf9d3510eb", "850e80fc35bdd690"}, {48, "397da259ecba1f11", "adc2cbaa44acc616"},
            {80, "bcdefbbb2c47c90a", "c6dd0cb699532e73"}, {195, "cd94217ee362ec3a", "ba68003d370cb3d9"},
            {403, "cdeb804d65c6dea4", "6259f6ecfd6443fd"}, {512, "617e49599013cb6b", "3ce457de14c27708"},
            {2048, "dd59e2c3a5f038e0", "66f81670669ababc"}, {2099, "c6b9d9b3fc9ac765", "184f316843663974"},
            {2240, "6e73a90539cf2948", "757ba8487d1b5247"}, {2367, "cb37aeb9e5d361ed", "d2db3415b942b42a"}}
        for _, v in ipairs(xxh3) do
            local data = sanity:sub(1, v[1])
            test.eq(hash.xxh3(data):tohex(), v[2], "xxh3 " .. v[1])
            test.eq(hash.xxh3(data, PRIME64):tohex(), v[3], "xxh3 seeded " .. v[1])
        end
    end)
end)

test.describe("results", function()
    test("32-bit results are numbers, 64-bit ones unsigned int64", function()
        for _, name in ipairs(NAMES) do
            local value = hash[name]("luna")
            if name == "crc64" or name == "fnv1a64" or name == "xxh64" or name == "xxh3" then
                test.ok(int64.is(value) and value:is_unsigned(), name)
            else
                test.ok(type(value) == "number" and value >= 0 and value < 2 ^ 32, name)
            end
        end
    end)

    test("hex", function()
        test.eq(hash.crc32("123456789", {hex = true}), "cbf43926")
        test.eq(hash.adler32("", {hex = true}), "00000001")
        test.eq(hash.crc64("123456789", {hex = true}), "995dc9bbdf1939fa")
        test.eq(hash.xxh64("", 0, {hex = true}), "ef46db3751d8e999")
        test.eq(hash.murmur3("", 1, {hex = true}), "514e28b7")
        for _, name in ipairs(NAMES) do
            local value, text = hash[name]("luna"), hash[name]("luna", {hex = true})
            test.eq(text, int64.is(value) and value:tohex() or hex32(value), name)
        end
    end)

    test("seeds as numbers or int64", function()
        test.eq(hash.xxh64("x", PRIME32), hash.xxh64("x", u(PRIME32)))
        test.eq(hash.xxh3("x", int64(5)), hash.xxh3("x", 5))
        test.eq(hash.xxh32("x", u(7)), hash.xxh32("x", 7))
    end)
end)

test.describe("streaming", function()
    test("equals one-shot for any split", function()
        math.randomseed(42)
        local seeds = {crc32 = 7, crc32c = 9, adler32 = 3, murmur3 = 11, xxh32 = 13, xxh64 = PRIME64, xxh3 = PRIME64}
        for _, name in ipairs(NAMES) do
            for _ = 1, 30 do
                local data = sanity:sub(1, math.random(0, #sanity))
                local h = hash[name .. "_stream"](seeds[name])
                local i = 1
                while i <= #data do
                    local j = math.min(#data, i + math.random(0, 300))
                    test.ok(h:update(data:sub(i, j)) == h, "update is chainable")
                    i = j + 1
                end
                local expected = seeds[name] and hash[name](data, seeds[name]) or hash[name](data)
                test.eq(h:digest(), expected, name .. " " .. #data)
                test.eq(h:digest({hex = true}), seeds[name] and hash[name](data, seeds[name], {hex = true})
                    or hash[name](data, {hex = true}))
            end
        end
    end)

    test("digest does not end the stream", function()
        local h = hash.xxh3_stream():update("lu")
        test.eq(h:digest(), hash.xxh3("lu"))
        h:update("na")
        test.eq(h:digest(), hash.xxh3("luna"))
        local c = hash.crc32_stream():update("lu")
        test.eq(c:digest(), hash.crc32("lu"))
        test.eq(c:update("na"):digest(), hash.crc32("luna"))
    end)
end)

test.describe("errors", function()
    test("wrong arguments raise", function()
        test.raises(function() hash.crc32(1) end, "string expected")
        test.raises(function() hash.crc32("x", -1) end, "seed")
        test.raises(function() hash.crc32("x", 2 ^ 32) end, "seed")
        test.raises(function() hash.xxh32("x", u(2 ^ 32)) end, "seed")
        test.raises(function() hash.crc64("x", 1) end, "no seed")
        test.raises(function() hash.fnv1a32_stream(1) end, "no seed")
        test.raises(function() hash.crc32("x", {hexa = true}) end, "unknown option 'hexa'")
        test.raises(function() hash.crc32_stream():update(1) end, "string expected")
    end)

    test("the alias", function()
        test.ok(require("std.hash") == hash)
    end)
end)
