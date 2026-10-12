-- @std.compress (docs/specs/std-compress.md): every format in one call and
-- in pieces, the real tools' files (tests/std/compress_data/, made by its
-- make.sh), errors, the limit on what decompression produces.
local compress = require("@std.compress")
local fs = require("@std.fs")
local formats = {
    gzip = require("@std.compress.gzip"), zlib = require("@std.compress.zlib"),
    deflate = require("@std.compress.deflate"),
}
local test = require("@std.test")

local DATA = "tests/std/compress_data/"
local MiB = 1024 * 1024

local function read(name) return assert(fs.read(DATA .. name)) end

local TEXT, RANDOM = read("text.txt"), read("random.bin")
local INPUTS = {{"text", TEXT}, {"random", RANDOM}, {"empty", ""}}

-- The formats under test and their levels (low, default, high).
local FORMATS = {
    {name = "gzip", ext = "gz", levels = {0, 1, 6, 9}},
    {name = "zlib", ext = "zlib", levels = {0, 1, 6, 9}},
    {name = "deflate", ext = "deflate", levels = {0, 1, 6, 9}},
}

-- Feeds `data` to a stream in pieces of `size`: everything it produced.
local function in_pieces(stream, data, size)
    local out = {}
    for i = 1, #data, size do
        local piece, message, code = stream:write(data:sub(i, i + size - 1))
        if not piece then return nil, message, code end
        out[#out + 1] = piece
    end
    local rest, message, code = stream:finish()
    if not rest then return nil, message, code end
    out[#out + 1] = rest
    return table.concat(out)
end

for _, f in ipairs(FORMATS) do
    local format = formats[f.name]

    test.describe(f.name, function()
        test("round trips at every level", function()
            for _, level in ipairs(f.levels) do
                for _, input in ipairs(INPUTS) do
                    local packed = format.compress(input[2], {level = level})
                    test.eq(assert(format.decompress(packed)), input[2], ("%s, level %d"):format(input[1], level))
                end
            end
        end)

        test("in pieces of every size, both ways", function()
            local packed = format.compress(TEXT)
            for _, size in ipairs({1, 7, 1000, 65536, #TEXT}) do
                test.eq(assert(in_pieces(format.compressor(), TEXT, size)), packed, "compress, pieces of " .. size)
                test.eq(assert(in_pieces(format.decompressor(), packed, size)), TEXT, "decompress, pieces of " .. size)
            end
        end)

        test("the tools' files decompress", function()
            for _, input in ipairs(INPUTS) do
                local name = ({text = "text.txt", random = "random.bin", empty = "empty.txt"})[input[1]]
                test.eq(assert(format.decompress(read(name .. "." .. f.ext))), input[2], input[1])
            end
        end)

        test("the same bytes every time", function()
            test.eq(format.compress(TEXT), format.compress(TEXT))
        end)

        test("damaged, truncated and trailing data are errors", function()
            for _, case in ipairs({{"corrupt", "invalid"}, {"truncated", "truncated"}, {"trailing", "invalid"}}) do
                local out, message, code = format.decompress(read(case[1] .. "." .. f.ext))
                if f.name == "deflate" and case[1] == "corrupt" then
                    -- Raw deflate has no checksum: damage may decode to other bytes.
                    assert(out ~= TEXT, "damaged raw deflate gave the original back")
                else
                    test.eq({out, code}, {nil, case[2]}, case[1])
                    assert(message:find("^compress%." .. f.name .. "%.decompress: "), message)
                end
            end
        end)

        test("flush makes everything so far decodable", function()
            local enc, dec = format.compressor(), format.decompressor()
            local got = {}
            for i, line in ipairs({"one\n", "two\n", "three\n"}) do
                local packed = enc:write(line) .. enc:flush()
                got[i] = assert(dec:write(packed))
            end
            test.eq(got, {"one\n", "two\n", "three\n"})
            assert(dec:write(enc:finish()))
            test.eq(dec:finish(), "")
        end)

        test("max: the limit, raised, removed", function()
            local packed = format.compress(("x"):rep(1000))
            local out, message, code = format.decompress(packed, {max = 999})
            test.eq({out, code}, {nil, "too_long"})
            assert(message:find("999", 1, true), message)
            test.eq(#assert(format.decompress(packed, {max = 1000})), 1000)
            test.eq(#assert(format.decompress(packed, {max = false})), 1000)
        end)

        test("a stream that failed stays failed; a finished one cannot write", function()
            local dec = format.decompressor()
            test.eq(select(3, dec:write(read("trailing." .. f.ext))), "invalid")
            test.eq(select(3, dec:write("more")), "invalid")
            local enc = format.compressor()
            enc:finish()
            test.raises(function() enc:write("late") end, "finished")
        end)

        test("bad options raise", function()
            test.raises(function() format.compress("x", {level = 99}) end, "level")
            test.raises(function() format.compress("x", {level = 1.5}) end, "level")
            test.raises(function() format.compress("x", {colour = 1}) end, "unknown option 'colour'")
            test.raises(function() format.decompress("x", {max = 0}) end, "max")
            test.raises(function() format.compress(1) end, "string expected")
        end)
    end)
end

test.describe("gzip", function()
    test("members one after another decompress as one, like gzip -d", function()
        test.eq(assert(formats.gzip.decompress(read("multi.gz"))), "first member\nsecond member\n")
        test.eq(assert(in_pieces(formats.gzip.decompressor(), read("multi.gz"), 5)),
                "first member\nsecond member\n")
    end)

    test("a wrong CRC-32 is invalid", function()
        local out, message, code = formats.gzip.decompress(read("bad_crc.gz"))
        test.eq({out, code}, {nil, "invalid"})
        assert(message:find("check", 1, true), message)
    end)

    test("its header carries no time or name", function()
        local header = formats.gzip.compress("x"):sub(1, 10)
        test.eq({header:byte(1, 10)}, {0x1f, 0x8b, 8, 0, 0, 0, 0, 0, 0, 3})
    end)

    test("a bomb stops at the limit, in one call and in pieces", function()
        local bomb = read("bomb.gz")                -- 128 MiB of zeros
        local out, _, code = formats.gzip.decompress(bomb)
        test.eq({out, code}, {nil, "too_long"})
        local dec = formats.gzip.decompressor({max = MiB})
        local total, failed = 0, nil
        for i = 1, #bomb, 4096 do
            local piece, _, c = dec:write(bomb:sub(i, i + 4095))
            if not piece then failed = c break end
            total = total + #piece
        end
        test.eq(failed, "too_long")
        assert(total <= MiB, total)
    end)
end)

test.describe("zlib", function()
    test("a wrong Adler-32 is invalid", function()
        test.eq(select(3, formats.zlib.decompress(read("bad_adler.zlib"))), "invalid")
    end)
end)

test.describe("modules", function()
    test("one per format, each with its library's version; std. names too", function()
        test.eq({formats.gzip.version(), formats.zlib.version(), formats.deflate.version()},
                {"1.3.2", "1.3.2", "1.3.2"})
        test.eq(require("std.compress.gzip"), formats.gzip)
        test.eq(compress.gzip, nil)
    end)
end)

test.describe("detect", function()
    test("gzip, zlib and zstd by their first bytes; nil otherwise", function()
        test.eq({compress.detect(read("text.txt.gz")), compress.detect(read("text.txt.zlib")),
                 compress.detect(read("text.txt.zst")), compress.detect(TEXT), compress.detect(""),
                 compress.detect(read("text.txt.br"))},
                {"gzip", "zlib", "zstd", nil, nil, nil})
    end)
end)
