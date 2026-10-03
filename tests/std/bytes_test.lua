-- @std.bytes (docs/specs/std-bytes.md). The pack/unpack cases are Lua 5.3's
-- test suite (tpack.lua) adapted to Lua 5.1: integers of 7 bytes or more
-- are int64, and unsigned ones keep their kind.
local bytes = require("@std.bytes")
local int64 = require("@std.int64")
local test = require("@std.test")

local pack, packsize, unpack = bytes.pack, bytes.packsize, bytes.unpack

-- An integer (number or int64) as decimal, to compare across kinds.
local function dec(v)
    if not int64.is(v) then
        v = assert(int64(v))
    end
    return tostring(v)
end

local NB = 16

test.describe("pack/unpack (Lua 5.3's tpack.lua)", function()
    test("sizes", function()
        test.eq({packsize("h"), packsize("i"), packsize("l"), packsize("T"), packsize("j"), packsize("f"),
            packsize("d"), packsize("n"), packsize("!xXi16")}, {2, 4, 8, 8, 8, 4, 8, 8, 8})
        test.eq(pack("i2", 1), "\1\0")
    end)

    test("minimum behavior of integer formats", function()
        test.eq(unpack("B", pack("B", 0xff)), 0xff)
        test.eq(unpack("b", pack("b", 0x7f)), 0x7f)
        test.eq(unpack("b", pack("b", -0x80)), -0x80)
        test.eq(unpack("H", pack("H", 0xffff)), 0xffff)
        test.eq(unpack("h", pack("h", 0x7fff)), 0x7fff)
        test.eq(unpack("h", pack("h", -0x8000)), -0x8000)
        test.eq(dec(unpack("L", pack("L", 0xffffffff))), "4294967295")
        test.eq(dec(unpack("l", pack("l", 0x7fffffff))), "2147483647")
        test.eq(dec(unpack("l", pack("l", -0x80000000))), "-2147483648")
    end)

    test("every size, sign extension, both endiannesses", function()
        for i = 1, NB do
            local s = ("\255"):rep(i)
            test.eq(pack("i" .. i, -1), s)
            test.eq(packsize("i" .. i), #s)
            test.eq(dec(unpack("i" .. i, s)), "-1")
            s = "\170" .. ("\0"):rep(i - 1)
            test.eq(pack("<I" .. i, 0xAA), s)
            test.eq(dec(unpack("<I" .. i, s)), "170")
            test.eq(pack(">I" .. i, 0xAA), s:reverse())
            test.eq(dec(unpack(">I" .. i, s:reverse())), "170")
        end
    end)

    test("integers wider than 64 bits", function()
        local lnum = int64("0x0807060504030201")
        local s = pack("<j", lnum)
        test.ok(unpack("<j", s) == lnum)
        test.ok(unpack("<i9", s .. "\0") == lnum)
        for i = 9, NB do
            s = pack("<j", -lnum)
            test.ok(unpack("<j", s) == -lnum)
            test.ok(unpack("<i" .. i, s .. ("\255"):rep(i - 8)) == -lnum)
            test.ok(unpack(">i" .. i, ("\255"):rep(i - 8) .. s:reverse()) == -lnum)
            test.ok(unpack("<I" .. i, s .. ("\0"):rep(i - 8)) == (-lnum):unsigned())
            test.raises(function() unpack("<I" .. i, ("\0"):rep(i - 1) .. "\1") end, "does not fit")
            test.raises(function() unpack(">i" .. i, "\1" .. ("\0"):rep(i - 1)) end, "does not fit")
        end
    end)

    test("the low bytes of a number", function()
        local lstr = "\1\2\3\4\5\6\7\8"
        for i = 1, 8 do
            local n = int64(0)
            for k = i, 1, -1 do n = n * 256 + k end
            local s = lstr:sub(1, i)
            test.eq(pack("<i" .. i, n), s)
            test.eq(pack(">i" .. i, n), s:reverse())
            test.eq(dec(unpack(">i" .. i, s:reverse())), dec(n))
        end
    end)

    test("sign extension", function()
        local u = int64(0xf0)
        for i = 1, 7 do
            test.eq(dec(unpack("<i" .. i, "\240" .. ("\255"):rep(i - 1))), "-16")
            test.eq(dec(unpack(">I" .. i, "\240" .. ("\255"):rep(i - 1))), dec(u))
            u = u * 256 + 0xff
        end
    end)

    test("mixed endianness", function()
        test.eq(pack(">i2 <i2", 10, 20), "\0\10\20\0")
        test.eq({unpack("<i2 >i2", "\10\0\0\20")}, {10, 20, 5})
        test.eq(pack("=i4", 2001), pack("i4", 2001))
    end)

    test("invalid formats", function()
        test.raises(function() pack("i0", 0) end, "out of limits")
        test.raises(function() pack("i" .. NB + 1, 0) end, "out of limits")
        test.raises(function() pack("!" .. NB + 1, 0) end, "out of limits")
        test.raises(function() pack("Xi" .. NB + 1) end, "(17) out of limits [1,16]")
        test.raises(function() pack("i3r", 0) end, "invalid format option 'r'")
        test.raises(function() unpack("i16", ("\3"):rep(16)) end, "16-byte integer")
        test.raises(function() pack("!4i3", 0) end, "not power of 2")
        test.raises(function() pack("c", "") end, "missing size")
        test.raises(function() packsize("s") end, "variable-length format")
        test.raises(function() packsize("z") end, "variable-length format")
        test.raises(function() packsize("c1" .. ("0"):rep(40)) end, "invalid format")
        test.raises(function() packsize(("c268435456"):rep(8)) end, "too large")
        test.eq(packsize(("c268435456"):rep(7) .. "c268435455"), 0x7fffffff)
    end)

    test("overflow in packing", function()
        for i = 1, 7 do
            local umax = int64.unsigned(1):lshift(i * 8) - 1
            local max = umax:rshift(1):signed()
            local min = max:bnot()
            test.raises(function() pack("<I" .. i, -1) end, "overflow")
            test.raises(function() pack("<I" .. i, min) end, "overflow")
            test.raises(function() pack(">I" .. i, umax + 1) end, "overflow")
            test.raises(function() pack(">i" .. i, umax) end, "overflow")
            test.raises(function() pack(">i" .. i, max + 1) end, "overflow")
            test.raises(function() pack("<i" .. i, min - 1) end, "overflow")
            test.eq(dec(unpack(">i" .. i, pack(">i" .. i, max))), dec(max))
            test.eq(dec(unpack("<i" .. i, pack("<i" .. i, min))), dec(min))
            test.eq(dec(unpack(">I" .. i, pack(">I" .. i, umax))), dec(umax))
        end
    end)

    test("64-bit integers", function()
        test.ok(unpack(">j", pack(">j", int64.max)) == int64.max)
        test.ok(unpack("<j", pack("<j", int64.min)) == int64.min)
        test.ok(unpack("<J", pack("<j", -1)) == int64.umax, "unsigned keeps its kind")
        test.ok(unpack("<J", pack("<J", int64.umax)) == int64.umax)
        test.raises(function() pack("j", int64.umax) end, "overflow")
        test.raises(function() pack("J", -1) end, "overflow")
        test.raises(function() pack("j", 2 ^ 60) end, "int64")
        test.raises(function() pack("j", 1.5) end, "int64")
        test.raises(function() pack("i4", "1") end, "integer expected")
    end)

    test("floating-point numbers", function()
        test.eq(pack("f", 24), pack("<f", 24))
        for _, n in ipairs({0, -1.1, 1.9, 1 / 0, -1 / 0, 1e20, -1e20, 0.1, 2000.7}) do
            test.eq(unpack("n", pack("n", n)), n)
            test.eq(unpack("<n", pack("<n", n)), n)
            test.eq(unpack(">n", pack(">n", n)), n)
            test.eq(pack("<f", n), pack(">f", n):reverse())
            test.eq(pack(">d", n), pack("<d", n):reverse())
        end
        for _, n in ipairs({0, -1.5, 1 / 0, -1 / 0, 1e10, -1e9, 0.5, 2000.25}) do
            test.eq((unpack("<f", pack("<f", n))), n)
            test.eq((unpack(">f", pack(">f", n))), n)
            test.eq((unpack("<d", pack("<d", n))), n)
            test.eq((unpack(">d", pack(">d", n))), n)
        end
    end)

    test("strings", function()
        local s = ("abc"):rep(1000)
        test.eq(pack("zB", s, 247), s .. "\0\247")
        local s1, b = unpack("zB", s .. "\0\249")
        test.ok(b == 249 and s1 == s)
        test.eq(unpack("s", pack("s", s)), s)
        test.raises(function() pack("s1", s) end, "does not fit")
        test.raises(function() pack("z", "alo\0") end, "contains zeros")
        for i = 2, NB do
            local packed = pack("s" .. i, s)
            test.ok(unpack("s" .. i, packed) == s and #packed == #s + i)
        end
        local x = pack("s", "alo")
        test.raises(function() unpack("s", x:sub(1, -2)) end, "too short")
        test.raises(function() unpack("c5", "abcd") end, "too short")
        test.raises(function() unpack("z", "abc") end, "unfinished string")
        test.raises(function() pack("s100", "alo") end, "out of limits")
    end)

    test("fixed-size strings", function()
        test.eq({pack("c0", ""), packsize("c0"), unpack("c0", "")}, {"", 0, "", 1})
        test.eq({pack("<! c3", "abc"), packsize("<! c3")}, {"abc", 3})
        test.eq(pack(">!4 c6", "abcdef"), "abcdef")
        test.eq(pack("c8", "123456"), "123456\0\0")
        test.eq(pack("c88", ""), ("\0"):rep(88))
        test.eq(pack("c188", "ab"), "ab" .. ("\0"):rep(188 - 2))
        test.eq({unpack("!4 z c3", "abcdefghi\0xyz")}, {"abcdefghi", "xyz", 14})
        test.raises(function() pack("c3", "1234") end, "longer than")
    end)

    test("multiple types", function()
        local x = pack("<b h b f d f n i", 1, 2, 3, 4, 5, 6, 7, 8)
        test.eq(#x, packsize("<b h b f d f n i"))
        test.eq({unpack("<b h b f d f n i", x)}, {1, 2, 3, 4, 5, 6, 7, 8, #x + 1})
    end)

    test("alignment", function()
        test.eq(pack(" < i1 i2 ", 2, 3), "\2\3\0")
        local x = pack(">!8 b Xh i4 i8 c1 Xi8", -12, 100, 200, "\236")
        test.eq(#x, packsize(">!8 b Xh i4 i8 c1 Xi8"))
        test.eq(x, "\244\0\0\0\0\0\0\100\0\0\0\0\0\0\0\200\236\0\0\0\0\0\0\0")
        local a, b, c, d, pos = unpack(">!8 c1 Xh i4 i8 b Xi8 XI XH", x)
        test.eq({a, b, dec(c), d, pos - 1}, {"\244", 100, "200", -20, #x})

        x = pack(">!4 c3 c4 c2 z i4 c5 c2 Xi4", "abc", "abcd", "xz", "hello", 5, "world", "xy")
        test.eq(x, "abcabcdxzhello\0\0\0\0\0\5worldxy\0")
        local r = {unpack(">!4 c3 c4 c2 z i4 c5 c2 Xh Xi4", x)}
        test.eq({r[1], r[2], r[3], r[4], r[5], r[6], r[7], (r[8] - 1) % 4}, {"abc", "abcd", "xz", "hello", 5, "world",
            "xy", 0})

        x = pack(" b b Xd b Xb x", 1, 2, 3)
        test.eq({packsize(" b b Xd b Xb x"), x}, {4, "\1\2\3\0"})
        test.eq({unpack("bbXdb", x)}, {1, 2, 3, #x})

        test.eq({packsize("!8 xXi8"), unpack("!8 xXi8", "0123456701234567")}, {8, 9})
        test.eq({packsize("!8 xXi2"), unpack("!8 xXi2", "0123456701234567")}, {2, 3})
        test.eq({packsize("!2 xXi2"), unpack("!2 xXi2", "0123456701234567")}, {2, 3})
        test.eq({packsize("!2 xXi8"), unpack("!2 xXi8", "0123456701234567")}, {2, 3})
        test.eq({packsize("!16 xXi16"), unpack("!16 xXi16", "0123456701234567")}, {16, 17})

        test.raises(function() pack("X") end, "invalid next option")
        test.raises(function() unpack("XXi", "") end, "invalid next option")
        test.raises(function() unpack("X i", "") end, "invalid next option")
        test.raises(function() pack("Xc1") end, "invalid next option")
    end)

    test("initial position", function()
        local x = pack("i4i4i4i4", 1, 2, 3, 4)
        for pos = 1, 16, 4 do
            test.eq({unpack("i4", x, pos)}, {math.floor(pos / 4) + 1, pos + 4})
        end
        for pos = 0, 12 do
            local i, p = unpack("!4 i4", x, pos + 1)
            test.ok(i == math.floor((pos + 3) / 4) + 1 and p == i * 4 + 1)
        end
        test.eq({unpack("!4 i4", x, -4)}, {4, 17})
        test.eq({unpack("!4 i4", x, -7)}, {4, 17})
        test.eq({unpack("!4 i4", x, -#x)}, {1, 5})
        for i = 1, #x + 1 do
            test.eq(unpack("c0", x, i), "")
        end
        test.raises(function() unpack("c0", x, 0) end, "out of string")
        test.raises(function() unpack("c0", x, #x + 2) end, "out of string")
        test.raises(function() unpack("c0", x, -(#x + 1)) end, "out of string")
    end)
end)

test.describe("buffer", function()
    test("write, typed writes, pack, chaining", function()
        local buf = bytes.buffer()
        test.ok(buf:write("ab", 12, int64("9007199254740993")) == buf)
        buf:write_u8(255):write_u16(0x0102):write_u16(0x0102, "big"):write_u32(1, "big")
        buf:write_i8(-1):write_i16(-2):write_i32(-3, "big"):write_i64(int64.min):write_u64(int64.umax, "big")
        buf:write_f32(0.5):write_f64(-2.25, "big"):pack(">I3", 0x010203)
        test.eq(buf:tostring(), "ab129007199254740993\255\2\1\1\2\0\0\0\1\255\254\255\255\255\255\253" ..
            "\0\0\0\0\0\0\0\128" .. ("\255"):rep(8) .. pack("<f", 0.5) .. pack(">d", -2.25) .. "\1\2\3")
        test.eq(buf:len(), #buf:tostring())
        test.eq(#buf, buf:len())
    end)

    test("initial contents, sub, clear, growth", function()
        local buf = bytes.buffer("hello")
        test.eq({buf:sub(2), buf:sub(2, 3), buf:sub(-3, -2), buf:sub(4, 2), buf:sub(0, 100)},
            {"ello", "el", "ll", "", "hello"})
        buf:clear()
        test.eq({buf:len(), buf:tostring()}, {0, ""})
        for i = 1, 10000 do buf:write_u32(i) end
        test.eq(buf:len(), 40000)
        test.eq({unpack("<I4", buf:tostring(), 39997)}, {10000, 40001})
    end)

    test("errors raise", function()
        local buf = bytes.buffer()
        test.raises(function() buf:write_u8(256) end, "overflow")
        test.raises(function() buf:write_i8(-129) end, "overflow")
        test.raises(function() buf:write_u16(-1) end, "overflow")
        test.raises(function() buf:write_u32(1, "middle") end, "endian")
        test.raises(function() buf:write({}) end, "string or number expected")
        test.raises(function() buf:write_u64(2 ^ 60) end, "int64")
    end)
end)

test.describe("reader", function()
    test("typed reads, unpack, pos, seek, remaining", function()
        local data = "\1\2\0\0\1" .. pack("<i2", -2) .. ("\255"):rep(8) .. pack(">d", 1.5) .. "tail" .. pack("s1", "luna")
        local r = bytes.reader(data)
        test.eq({r:read_u8(), r:read_u16(), r:read_u16("big"), r:read_i16()}, {1, 2, 1, -2})
        test.ok(r:read_u64() == int64.umax)
        test.eq(r:read_f64("big"), 1.5)
        test.eq(r:pos(), 23, "bytes consumed, like file:seek")
        test.eq(r:read(4), "tail")
        test.eq(r:unpack("s1"), "luna")
        test.eq(r:remaining(), 0)
        test.eq(r:seek(0), 0)
        test.eq({r:pos(), r:read_i8(), r:remaining()}, {0, 1, #data - 1})
        test.eq({r:unpack("<I2 >I2")}, {2, 1})
        local r2 = bytes.reader(pack("<i4 <i8 <f", -5, int64.min, 0.25))
        test.eq({r2:read_i32(), tostring(r2:read_i64()), r2:read_f32()}, {-5, tostring(int64.min), 0.25})
        test.eq(bytes.reader(("\255"):rep(4)):read_u32(), 4294967295)
    end)

    test("reading past the end returns nil, message, invalid", function()
        local r = bytes.reader("\1\2\3")
        local v, message, code = r:read_u32()
        test.eq({v, code}, {nil, "invalid"})
        test.ok(message:find("4 bytes"), message)
        test.eq(r:pos(), 0, "a failed read does not move")
        test.eq({select(3, r:read(4))}, {"invalid"})
        test.eq({select(3, r:unpack("I4"))}, {"invalid"})
        test.eq({select(3, bytes.reader("\5ab"):unpack("s1"))}, {"invalid"})
        test.eq(r:read(3), "\1\2\3")
        test.eq(r:read(0), "")
        test.eq({select(3, r:read_u8())}, {"invalid"})
    end)

    test("programming errors raise", function()
        local r = bytes.reader("abc")
        test.raises(function() r:unpack("i3r") end, "invalid format option")
        test.raises(function() r:seek(4) end, "out of range")
        test.raises(function() r:read(-1) end, "bad argument")
        test.raises(function() r:read_u16("middle") end, "endian")
        test.raises(function() bytes.reader(1) end, "string expected")
    end)
end)

test.describe("helpers", function()
    test("xor", function()
        test.eq(bytes.xor("\1\2\255", "\3\2\15"), "\2\0\240")
        test.eq(bytes.xor("", ""), "")
        test.raises(function() bytes.xor("a", "ab") end, "same length")
    end)

    test("find, count, split: plain", function()
        test.eq({bytes.find("a.b.c", ".")}, {2, 2})
        test.eq({bytes.find("a.b.c", ".", 3)}, {4, 4})
        test.eq(bytes.find("abc", "x"), nil)
        test.eq({bytes.count("a.b.c", "."), bytes.count("aaaa", "aa"), bytes.count("abc", "")}, {2, 2, 4})
        test.eq(bytes.split("a,b,,c,", ","), {"a", "b", "", "c", ""})
        test.eq(bytes.split("a%.b", "%."), {"a", "b"})
        test.eq(bytes.split("", ","), {""})
        test.eq(bytes.split("abc", ""), {"a", "b", "c"})
    end)

    test("starts_with, ends_with, reverse", function()
        test.eq({bytes.starts_with("luna", "lu"), bytes.starts_with("luna", "na"), bytes.starts_with("lu", "luna"),
            bytes.starts_with("x", "")}, {true, false, false, true})
        test.eq({bytes.ends_with("luna", "na"), bytes.ends_with("luna", "lu"), bytes.ends_with("", "")},
            {true, false, true})
        test.eq(bytes.reverse("\1\2\3"), "\3\2\1")
    end)

    test("the alias", function()
        test.ok(require("std.bytes") == bytes)
    end)
end)
