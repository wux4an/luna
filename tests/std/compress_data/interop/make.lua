-- Writes what luna makes, for interop.sh: each input in each format and
-- level, one call and a stream with flushes, into arg[1].
local fs = require("@std.fs")
local compress = {}
for _, name in ipairs({"gzip", "zlib", "deflate", "brotli", "zstd"}) do compress[name] = require("@std.compress." .. name) end
local out = assert(arg[1], "an output directory")
local inputs = {text = assert(fs.read("tests/std/compress_data/text.txt")),
                random = assert(fs.read("tests/std/compress_data/random.bin")), empty = ""}
local levels = {gzip = {0, 1, 6, 9}, zlib = {0, 6, 9}, deflate = {0, 6, 9}, brotli = {0, 6, 11}, zstd = {1, 3, 19}}
local count = 0
for name, list in pairs(levels) do
    for _, level in ipairs(list) do
        for input_name, data in pairs(inputs) do
            local base = ("%s/%s.%s.%d"):format(out, input_name, name, level)
            assert(fs.write(base .. ".one", compress[name].compress(data, {level = level})))
            local s, parts = compress[name].compressor({level = level}), {}
            for i = 1, #data, 4000 do parts[#parts + 1] = s:write(data:sub(i, i + 3999)) .. s:flush() end
            parts[#parts + 1] = s:finish()
            assert(fs.write(base .. ".stream", table.concat(parts)))
            count = count + 2
        end
    end
end
print(count .. " files")
