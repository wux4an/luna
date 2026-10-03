-- @std.encoding (docs/specs/std-encoding.md): published test vectors,
-- malformed input with its position, and random round trips.
local encoding = require("@std.encoding")
local int64 = require("@std.int64")
local test = require("@std.test")

local hex, base64, base32, base58 = encoding.hex, encoding.base64, encoding.base32, encoding.base58
local ascii85, varint, qp, percent = encoding.ascii85, encoding.varint, encoding.quoted_printable, encoding.percent

-- decode's failure: nil, a message mentioning `fragment`, "invalid".
local function invalid(fragment, ...)
    local value, message, code = ...
    test.eq({value, code}, {nil, "invalid"}, "expected a failure")
    test.ok(message:find(fragment, 1, true), ("%q does not contain %q"):format(message, fragment))
end

local function unhex(s)
    return (s:gsub("..", function(h) return string.char(tonumber(h, 16)) end))
end

local function random_bytes(n)
    local t = {}
    for i = 1, n do t[i] = string.char(math.random(0, 255)) end
    return table.concat(t)
end

local RFC4648 = {"", "f", "fo", "foo", "foob", "fooba", "foobar"}

test.describe("hex", function()
    test("RFC 4648 base16 vectors", function()
        local expected = {"", "66", "666f", "666f6f", "666f6f62", "666f6f6261", "666f6f626172"}
        for i, s in ipairs(RFC4648) do
            test.eq(hex.encode(s), expected[i])
            test.eq(hex.encode(s, {upper = true}), expected[i]:upper())
            test.eq(hex.decode(expected[i]), s)
            test.eq(hex.decode(expected[i]:upper()), s)
        end
        test.eq(hex.encode("\0\255"), "00ff")
    end)

    test("malformed", function()
        invalid("odd length", hex.decode("abc"))
        invalid("invalid character 'g' at position 3", hex.decode("00g0"))
        invalid("position 2", hex.decode("0\0"))
    end)
end)

test.describe("base64", function()
    test("RFC 4648 vectors, url, padding", function()
        local expected = {"", "Zg==", "Zm8=", "Zm9v", "Zm9vYg==", "Zm9vYmE=", "Zm9vYmFy"}
        for i, s in ipairs(RFC4648) do
            test.eq(base64.encode(s), expected[i])
            test.eq(base64.decode(expected[i]), s)
            local bare = expected[i]:gsub("=", "")
            test.eq(base64.encode(s, {padding = false}), bare)
            test.eq(base64.decode(bare), s, "decode accepts no padding")
        end
        test.eq(base64.encode("luna"), "bHVuYQ==")
        test.eq(base64.encode("luna", {url = true, padding = false}), "bHVuYQ")
        test.eq(base64.encode("\251\255\191"), "+/+/")
        test.eq(base64.encode("\251\255\191", {url = true}), "-_-_")
        test.eq(base64.decode("-_-_", {url = true}), "\251\255\191")
    end)

    test("wrap and line breaks", function()
        local data = ("x"):rep(100)
        local wrapped = base64.encode(data, {wrap = 76})
        local lines = {}
        for line in (wrapped .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end
        test.eq({#lines, #lines[1], #lines[2]}, {2, 76, 60})
        test.eq(base64.decode(wrapped, {wrap = 76}), data)
        test.eq(base64.decode(base64.encode(data, {wrap = 76, newline = "\r\n"}), {mime = true}), data)
        invalid("invalid character '\\n' at position 77", base64.decode(wrapped))
    end)

    test("malformed", function()
        invalid("invalid character '-' at position 1", base64.decode("-_-_"))
        invalid("invalid character '+' at position 1", base64.decode("+/+/", {url = true}))
        invalid("invalid character '!' at position 3", base64.decode("Zm!v"))
        invalid("length", base64.decode("Zm9vY"))
        invalid("padding", base64.decode("Zg="))
        invalid("padding", base64.decode("Zg==="))
        invalid("padding", base64.decode("Zm9v===="))
        invalid("invalid character 'Z' at position 5", base64.decode("Zg==Zg=="))
        invalid("trailing bits at position 2", base64.decode("Zh=="))
        invalid("trailing bits at position 3", base64.decode("Zm9="))
    end)
end)

test.describe("base32", function()
    test("RFC 4648 vectors, hex alphabet, case", function()
        local std = {"", "MY======", "MZXQ====", "MZXW6===", "MZXW6YQ=", "MZXW6YTB", "MZXW6YTBOI======"}
        local hexv = {"", "CO======", "CPNG====", "CPNMU===", "CPNMUOG=", "CPNMUOJ1", "CPNMUOJ1E8======"}
        for i, s in ipairs(RFC4648) do
            test.eq(base32.encode(s), std[i])
            test.eq(base32.decode(std[i]), s)
            test.eq(base32.decode(std[i]:lower()), s)
            test.eq(base32.encode(s, {hex = true}), hexv[i])
            test.eq(base32.decode(hexv[i], {hex = true}), s)
            test.eq(base32.encode(s, {padding = false}), (std[i]:gsub("=", "")))
            test.eq(base32.decode((std[i]:gsub("=", ""))), s)
        end
    end)

    test("malformed", function()
        invalid("invalid character '1' at position 2", base32.decode("M1======"))
        invalid("length", base32.decode("MZX"))
        invalid("padding", base32.decode("MY====="))
        invalid("trailing bits", base32.decode("MZ======"))
    end)
end)

test.describe("base58", function()
    test("Bitcoin's vectors", function()
        local vectors = {
            {"", ""}, {"61", "2g"}, {"626262", "a3gV"}, {"636363", "aPEr"},
            {"73696d706c792061206c6f6e6720737472696e67", "2cFupjhnEsSn59qHXstmK2ffpLv2"},
            {"00eb15231dfceb60925886b67d065299925915aeb172c06647", "1NS17iag9jJgTHD1VXjvLCEnZuQ3rJDE9L"},
            {"516b6fcd0f", "ABnLTmg"}, {"bf4f89001e670274dd", "3SEo3LWLoPntC"}, {"572e4794", "3EFU7m"},
            {"ecac89cad93923c02321", "EJDM8drfXA6uyA"}, {"10c8511e", "Rt5zm"}, {"00000000000000000000", "1111111111"},
        }
        for _, v in ipairs(vectors) do
            test.eq(base58.encode(unhex(v[1])), v[2])
            test.eq(base58.decode(v[2]), unhex(v[1]))
        end
    end)

    test("malformed", function()
        invalid("invalid character '0' at position 3", base58.decode("ab0"))
        invalid("invalid character 'l' at position 1", base58.decode("l"))
    end)
end)

test.describe("ascii85", function()
    test("Adobe's variant", function()
        test.eq(ascii85.encode("Man is distinguished"), "9jqo^BlbD-BleB1DJ+*+F(f,q")
        test.eq(ascii85.encode("Man is distinguished", {delimiters = true}), "<~9jqo^BlbD-BleB1DJ+*+F(f,q~>")
        test.eq(ascii85.encode("hello world"), "BOu!rD]j7BEbo7")
        test.eq(ascii85.encode("\0\0\0\0abc"), "z@:E^")
        test.eq(ascii85.encode("\0\0\0"), "!!!!")
        test.eq(ascii85.decode("9jqo^BlbD-BleB1DJ+*+F(f,q"), "Man is distinguished")
        test.eq(ascii85.decode("<~z@:E^~>", {delimiters = true}), "\0\0\0\0abc")
        test.eq(ascii85.decode("BOu!r D]j7\nBEbo7"), "hello world", "whitespace is ignored")
        test.eq(ascii85.decode(""), "")
    end)

    test("malformed", function()
        invalid("invalid character 'v' at position 3", ascii85.decode("BOv!r"))
        invalid("'z' inside a group at position 2", ascii85.decode("Bz"))
        invalid("position 1", ascii85.decode("B"))
        invalid("overflow", ascii85.decode("uuuuu"))
        invalid("delimiters", ascii85.decode("BOu!r", {delimiters = true}))
    end)
end)

test.describe("varint", function()
    test("protobuf examples", function()
        test.eq({varint.encode(0), varint.encode(1), varint.encode(150), varint.encode(300)},
            {"\0", "\1", "\150\1", "\172\2"})
        test.eq({varint.decode("\172\2")}, {300, 3})
        test.eq({varint.decode("xx\150\1yy", 3)}, {150, 5})
        test.eq(varint.encode(int64.umax), ("\255"):rep(9) .. "\1")
        test.ok(varint.decode(("\255"):rep(9) .. "\1") == int64.umax)
        test.eq(varint.decode(varint.encode(2 ^ 53)), 2 ^ 53)
        test.ok(varint.decode(varint.encode(int64.unsigned(2 ^ 53) + 1)) == int64.unsigned(2 ^ 53) + 1)
    end)

    test("zigzag", function()
        local cases = {{0, 0}, {-1, 1}, {1, 2}, {-2, 3}, {2147483647, 4294967294}, {-2147483648, 4294967295}}
        for _, c in ipairs(cases) do
            test.eq(varint.encode(c[1], {zigzag = true}), varint.encode(c[2]))
            test.eq(varint.decode(varint.encode(c[2]), 1, {zigzag = true}), c[1])
            test.eq(varint.decode(varint.encode(c[2]), {zigzag = true}), c[1])
        end
        test.ok(varint.decode(varint.encode(int64.min, {zigzag = true}), {zigzag = true}) == int64.min)
        test.ok(varint.decode(varint.encode(int64.max, {zigzag = true}), {zigzag = true}) == int64.max)
    end)

    test("malformed and wrong arguments", function()
        invalid("truncated varint at position 1", varint.decode("\128"))
        invalid("truncated varint at position 3", varint.decode("xx\255\255", 3))
        invalid("overflows 64 bits at position 1", varint.decode(("\255"):rep(9) .. "\2"))
        invalid("overflows 64 bits", varint.decode(("\255"):rep(10) .. "\1"))
        test.raises(function() varint.encode(-1) end, "zigzag")
        test.raises(function() varint.encode(1.5) end, "integer")
        test.raises(function() varint.encode(2 ^ 60) end, "int64")
        test.raises(function() varint.decode("\1", 3) end, "out of string")
    end)
end)

test.describe("quoted_printable", function()
    test("RFC 2045", function()
        test.eq(qp.encode("caf\195\169 = ok \nline  \n"), "caf=C3=A9 =3D ok=20\nline =20\n")
        test.eq(qp.encode(("x"):rep(80)), ("x"):rep(75) .. "=\r\n" .. ("x"):rep(5))
        test.eq(qp.encode("a\r\nb"), "a\r\nb")
        test.eq(qp.encode("a\r\nb", {binary = true}), "a=0D=0Ab")
        test.eq(qp.encode("tab\t"), "tab=09")
        test.eq(qp.decode("caf=C3=A9 =3D ok=20\nline =20\n"), "caf\195\169 = ok \nline  \n")
        test.eq(qp.decode(("x"):rep(75) .. "=\r\n" .. ("x"):rep(5)), ("x"):rep(80))
        test.eq(qp.decode("soft=  \r\nbreak"), "softbreak")
        test.eq(qp.decode("trailing   \r\nspace"), "trailing\r\nspace", "transport padding is removed")
        test.eq(qp.decode("=c3=a9"), "\195\169")
    end)

    test("malformed", function()
        invalid("invalid escape at position 2", qp.decode("a=G1"))
        invalid("invalid escape at position 2", qp.decode("a="))
        invalid("invalid character '\\0' at position 2", qp.decode("a\0"))
        invalid("invalid character '\\r' at position 2", qp.decode("a\rb"))
    end)
end)

test.describe("percent", function()
    test("RFC 3986 and forms", function()
        test.eq(percent.encode("a b&c"), "a%20b%26c")
        test.eq(percent.encode("AZaz09-._~"), "AZaz09-._~")
        test.eq(percent.encode("/path/to file", {safe = "/"}), "/path/to%20file")
        test.eq(percent.encode("\0\255"), "%00%FF")
        test.eq(percent.encode("a b*~", {form = true}), "a+b*%7E")
        test.eq(percent.decode("a%20b%26c"), "a b&c")
        test.eq(percent.decode("%e2%9c%93"), "\226\156\147")
        test.eq(percent.decode("a+b"), "a+b")
        test.eq(percent.decode("a+b%2B", {form = true}), "a b+")
    end)

    test("malformed", function()
        invalid("invalid escape at position 2", percent.decode("a%2"))
        invalid("invalid escape at position 1", percent.decode("%zz"))
    end)
end)

test.describe("common behavior", function()
    test("random round trips", function()
        math.randomseed(1234)
        for n = 0, 64 do
            for _ = 1, 4 do
                local data = random_bytes(n * 16 % 1025 + n % 7)
                test.eq(hex.decode(hex.encode(data)), data)
                test.eq(base64.decode(base64.encode(data)), data)
                test.eq(base64.decode(base64.encode(data, {url = true, padding = false}), {url = true}), data)
                test.eq(base32.decode(base32.encode(data)), data)
                test.eq(base32.decode(base32.encode(data, {hex = true}), {hex = true}), data)
                test.eq(base58.decode(base58.encode(data)), data)
                test.eq(ascii85.decode(ascii85.encode(data)), data)
                test.eq(qp.decode(qp.encode(data, {binary = true})), data)
                test.eq(percent.decode(percent.encode(data)), data)
                test.eq(percent.decode(percent.encode(data, {form = true}), {form = true}), data)
            end
        end
        for _ = 1, 200 do
            local n = math.random(0, 2 ^ 53)
            test.eq((varint.decode(varint.encode(n))), n)
            test.eq((varint.decode(varint.encode(-n, {zigzag = true}), {zigzag = true})), -n)
        end
    end)

    test("wrong arguments and unknown options raise", function()
        test.raises(function() base64.encode(1) end, "string expected")
        test.raises(function() hex.decode({}) end, "string expected")
        test.raises(function() base64.encode("x", {padding = false, pading = true}) end, "unknown option 'pading'")
        test.raises(function() base64.encode("x", {wrap = 0}) end, "wrap")
        test.raises(function() percent.encode("x", "/") end, "table expected")
    end)

    test("the alias", function()
        test.ok(require("std.encoding") == encoding)
    end)
end)
