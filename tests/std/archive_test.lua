-- @std.archive (docs/specs/std-archive.md): tar and zip read against what
-- the real tools wrote (tests/std/archive_data/, made by its make.sh,
-- manifest.json listing each archive as Python reads it), written and read
-- back, and extraction that hostile archives cannot escape.
local fs = require("@std.fs")
local hash = require("@std.hash")
local json = require("@std.json")
local tar = require("@std.archive.tar")
local test = require("@std.test")

local DATA = "tests/std/archive_data/"
local MANIFEST = assert(json.decode(assert(fs.read(DATA .. "manifest.json"))))

local function read(name) return assert(fs.read(DATA .. name)) end

-- An object with read(n) that gives `data` in pieces of `size` (a stream).
local function stream(data, size)
    local at = 1
    return {read = function(_, n)
        if at > #data then return nil end
        local piece = data:sub(at, at + math.min(n, size) - 1)
        at = at + #piece
        return piece
    end}
end

-- Every entry of a reader as the manifest lists them (data as its CRC-32,
-- read in pieces of `size`), or nil, message, code.
local function entries_of(r, size)
    local out = {}
    while true do
        local entry, message, code = r:next()
        if not entry then
            if message then return nil, message, code end
            return out
        end
        local e = {name = entry.name, kind = entry.kind, size = entry.size, mode = entry.mode,
                   mtime = entry.mtime, link = entry.link}
        if entry.kind == "file" then
            local crc = 0
            while true do
                local piece, m, c = entry:read(size or 65536)
                if not piece then
                    if m then return nil, m, c end
                    break
                end
                crc = hash.crc32(piece, crc)
            end
            e.crc32 = crc
        end
        out[#out + 1] = e
    end
end

-- A tar header block: `fields` over a ustar file entry; checksum computed
-- (or `checksum` as given).
local function header(fields)
    local f = {name = "file.txt", mode = "0000644\0", uid = "0000000\0", gid = "0000000\0",
               size = "00000000000\0", mtime = "14524770000\0", type = "0", link = "",
               magic = "ustar\0", version = "00", prefix = ""}
    for k, v in pairs(fields) do f[k] = v end
    local function pad(s, n) return (s .. ("\0"):rep(n)):sub(1, n) end
    local function block(sum)
        return pad(f.name, 100) .. pad(f.mode, 8) .. pad(f.uid, 8) .. pad(f.gid, 8) .. pad(f.size, 12)
            .. pad(f.mtime, 12) .. sum .. f.type .. pad(f.link, 100) .. pad(f.magic, 6) .. pad(f.version, 2)
            .. pad("", 32) .. pad("", 32) .. pad("", 8) .. pad("", 8) .. pad(f.prefix, 155) .. pad("", 12)
    end
    local sum = 0
    for i = 1, 512 do sum = sum + block("        "):byte(i) end
    return block(fields.checksum or ("%06o\0 "):format(sum))
end

-- The data of an entry, padded to blocks.
local function body(data) return data .. ("\0"):rep((512 - #data % 512) % 512) end
local END = ("\0"):rep(1024)

-- A pax extended header carrying `records` ("key=value" strings).
local function pax(records, type)
    local text = {}
    for _, r in ipairs(records) do
        local line = " " .. r .. "\n"
        local n = #line + 1
        while #tostring(n) + #line ~= n do n = #tostring(n) + #line end
        text[#text + 1] = n .. line
    end
    local data = table.concat(text)
    return header({name = "PaxHeaders/x", type = type or "x", size = ("%011o\0"):format(#data)}) .. body(data)
end

local TARS = {"gnu.tar", "pax.tar", "ustar.tar", "v7.tar", "bsd.tar", "gnu.tar.gz", "pax.tar.zst",
              "gnu_base256.tar", "dotdot.tar", "absolute.tar", "symlink_chain.tar", "hardlink_in.tar",
              "setuid.tar", "device.tar", "duplicate.tar"}

test.describe("tar reader", function()
    test("every fixture reads as the tools wrote it, from a path, a string and a stream", function()
        for _, name in ipairs(TARS) do
            -- (Python reads no zstd: the same tree as pax.tar)
            local want = MANIFEST[name] or MANIFEST[(name:gsub("%.zst$", ""))]
            test.eq(entries_of(assert(tar.open(DATA .. name))), want, name .. " (path)")
            test.eq(entries_of(assert(tar.reader(read(name))), 1000), want, name .. " (string)")
            test.eq(entries_of(assert(tar.reader(stream(read(name), 777))), 33), want, name .. " (stream)")
        end
    end)

    test("compression is detected, or given", function()
        test.eq(entries_of(assert(tar.reader(read("gnu.tar.gz"), {compression = "gzip"}))), MANIFEST["gnu.tar.gz"])
        local r = assert(tar.reader(read("gnu.tar.gz"), {compression = "none"}))
        local entry, _, code = r:next()
        test.eq({entry, code}, {nil, "invalid"})
        test.raises(function() tar.reader("", {compression = "brotli"}) end, "compression")
    end)

    test("entries() yields every entry, and an error as an item that ends it", function()
        local names = {}
        for entry in assert(tar.open(DATA .. "hardlink_in.tar")):entries() do names[#names + 1] = entry.name end
        test.eq(names, {"one.txt", "two.txt"})
        local items = {}
        for entry in assert(tar.reader(read("gnu.tar"):sub(1, 3000))):entries() do items[#items + 1] = entry end
        test.eq(items[#items].code, "truncated")
        test.ok(items[#items].err:find("truncated", 1, true) or items[#items].err:find("ends", 1, true))
    end)

    test("read_all gives the whole data, within its max", function()
        local r = assert(tar.reader(read("pax.tar")))
        local entry
        repeat entry = r:next() until entry.name == "./text.txt"
        local text = assert(entry:read_all())
        test.eq(hash.crc32(text), (function()
            for _, e in ipairs(MANIFEST["pax.tar"]) do if e.name == "./text.txt" then return e.crc32 end end
        end)())
        r = assert(tar.reader(read("pax.tar")))
        repeat entry = r:next() until entry.name == "./data.bin"
        local out, _, code = entry:read_all({max = 1000})
        test.eq({out, code}, {nil, "too_long"})
    end)

    test("an entry left behind cannot be read", function()
        local r = assert(tar.reader(read("hardlink_in.tar")))
        local first = r:next()
        r:next()
        test.raises(function() first:read(10) end, "moved")
    end)

    test("an empty archive and an archive of nothing", function()
        test.eq(entries_of(assert(tar.reader(END))), {})
        local entry, message, code = assert(tar.reader("")):next()
        test.eq({entry, code}, {nil, "truncated"}, message)
    end)

    test("names: the ustar prefix, pax path and linkpath, GNU long names", function()
        local data = header({name = "file.txt", prefix = "a/b"}) .. END
        test.eq(assert(tar.reader(data)):next().name, "a/b/file.txt")
        -- GNU's magic: the prefix area is not a name
        data = header({name = "file.txt", prefix = "zzz", magic = "ustar ", version = " \0"}) .. END
        test.eq(assert(tar.reader(data)):next().name, "file.txt")
        data = pax({"path=long/" .. ("x"):rep(200), "linkpath=" .. ("y"):rep(150)})
            .. header({type = "2", link = "short"}) .. END
        local e = assert(tar.reader(data)):next()
        test.eq({e.name, e.kind, e.link}, {"long/" .. ("x"):rep(200), "symlink", ("y"):rep(150)})
        -- a global record sets times, never names
        data = pax({"path=global.txt", "mtime=1234"}, "g") .. header({}) .. header({name = "two"}) .. END
        local r = assert(tar.reader(data))
        local one, two = r:next(), r:next()
        test.eq({one.name, one.mtime, two.name, two.mtime}, {"file.txt", 1234, "two", 1234})
    end)

    test("the size that matters is pax's, for every type", function()
        local data = pax({"size=600"}) .. header({type = "5", name = "d/"}) .. body(("z"):rep(600))
            .. header({name = "after.txt"}) .. END
        local r = assert(tar.reader(data))
        test.eq({r:next().name, r:next().name}, {"d/", "after.txt"})
    end)

    test("v7 directories, unknown types as files, labels skipped", function()
        local data = header({name = "dir/", type = "\0", magic = "", version = ""})
            .. header({name = "x", type = "Z"}) .. header({name = "label", type = "V"})
            .. header({name = "y"}) .. END
        local got = entries_of(assert(tar.reader(data)))
        test.eq({got[1].kind, got[2].kind, got[3].name, #got}, {"dir", "file", "y", 3})
    end)

    test("numbers: octal, base-256, and nothing tonumber would take", function()
        local e = assert(assert(tar.reader(header({size = "     000017\0"}) .. body(("a"):rep(15)) .. END)):next())
        test.eq(e.size, 15)                                         -- leading spaces, as old tars wrote
        local entry, _, code = assert(tar.reader(header({mtime = "-1\0"}) .. END)):next()
        test.eq({entry, code}, {nil, "invalid"})
        e = assert(assert(tar.reader(header({mtime = "\255" .. ("\255"):rep(10) .. "\254"}) .. END)):next())
        test.eq(e.mtime, -2)                                        -- base-256, negative
        for _, v in ipairs({"nan", "inf", "0x10", "-1", "1e3", " 12", "12a"}) do
            local entry, message, code = assert(tar.reader(pax({"size=" .. v}) .. header({}) .. END)):next()
            test.eq({entry, code}, {nil, "invalid"}, v .. ": " .. tostring(message))
        end
        local big = "\128\0\0\0\1" .. ("\0"):rep(7)   -- 2^56: past 2^53
        entry, _, code = assert(tar.reader(header({size = big}) .. END)):next()
        test.eq({entry, code}, {nil, "unsupported"})
    end)

    test("pax records must hold together", function()
        for _, text in ipairs({"0 path=x\n", "5 path=x\n", "99 path=x\n", "12 path=x", "11 pathx\n"}) do
            local data = header({name = "PaxHeaders/x", type = "x", size = ("%011o\0"):format(#text)})
                .. body(text) .. header({}) .. END
            local entry, _, code = assert(tar.reader(data)):next()
            test.eq({entry, code}, {nil, "invalid"}, text)
        end
    end)

    test("damage is an error, never a raise or a hang", function()
        local good = read("hardlink_in.tar")
        local bad = header({checksum = "000000\0 "}) .. END
        local entry, _, code = assert(tar.reader(bad)):next()
        test.eq({entry, code}, {nil, "invalid"})
        -- cut at every position: an error before the first end block is whole
        local stop = 3 * 512 + 512        -- two entries (one with data), then the end block
        for cut = 0, #good - 1, 7 do
            local got, _, c = entries_of(assert(tar.reader(good:sub(1, cut))))
            if cut < stop then test.eq({got, c}, {nil, "truncated"}, "cut at " .. cut)
            else test.eq(#got, 2, "cut at " .. cut) end
        end
        -- meta headers with no entry after them
        local _, _, c = entries_of(assert(tar.reader(pax({"path=x"}) .. END)))
        test.eq(c, "invalid")
    end)

    test("damaged compression is an error too, its end checked", function()
        local gz = read("gnu.tar.gz")
        local _, _, code = entries_of(assert(tar.reader(gz:sub(1, #gz - 4))))
        test.eq(code, "truncated")
        local broken = gz:sub(1, #gz - 8) .. string.char((gz:byte(#gz - 7) + 1) % 256) .. gz:sub(#gz - 6)
        _, _, code = entries_of(assert(tar.reader(broken)))
        test.eq(code, "invalid")
    end)

    test("unsupported: sparse files, bzip2, xz", function()
        for _, name in ipairs({"sparse_gnu.tar", "sparse_pax.tar"}) do
            local _, _, code = entries_of(assert(tar.open(DATA .. name)))
            test.eq(code, "unsupported", name)
        end
        for _, data in ipairs({"BZh91AY&SY", "\253" .. "7zXZ\0\0"}) do
            local entry, _, code = assert(tar.reader(data .. ("\0"):rep(600))):next()
            test.eq({entry, code}, {nil, "unsupported"})
        end
    end)

    test("limits: entries (meta headers count) and max", function()
        local _, _, code = entries_of(assert(tar.open(DATA .. "gnu.tar", {entries = 3})))
        test.eq(code, "too_long")
        local endless = {}
        for i = 1, 50 do endless[i] = header({name = "././@LongLink", type = "L", size = "00000000002\0"}) .. body("x\0") end
        _, _, code = entries_of(assert(tar.reader(table.concat(endless) .. END, {entries = 20})))
        test.eq(code, "too_long")
        _, _, code = entries_of(assert(tar.open(DATA .. "pax.tar", {max = 50000})))
        test.eq(code, "too_long")
        -- a bomb: an entry declaring 2 GiB, past the default 1 GiB, refused at its header
        local r = assert(tar.open(DATA .. "bomb.tar.zst"))
        local entry, _, c = r:next()
        test.eq({entry, c}, {nil, "too_long"})
        -- what follows the end inside a compressed stream counts too
        local gz = require("@std.compress.gzip").compress(header({}) .. END .. ("\0"):rep(3 * 1024 * 1024))
        _, _, code = entries_of(assert(tar.reader(gz, {max = 1024 * 1024})))
        test.eq(code, "too_long")
        r = assert(tar.open(DATA .. "bomb.tar.zst", {max = false}))
        test.eq(r:next().size, 2 * 1024 * 1024 * 1024)
    end)

    test("a stream's error is the reader's", function()
        local failing = {read = function() return nil, "net.read: connection reset", "reset" end}
        local entry, message, code = assert(tar.reader(failing)):next()
        test.eq({entry, message, code}, {nil, "net.read: connection reset", "reset"})
    end)

    test("open fails with fs's code", function()
        local r, _, code = tar.open(DATA .. "missing.tar")
        test.eq({r, code}, {nil, "not_found"})
    end)
end)
