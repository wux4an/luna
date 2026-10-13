-- @std.archive (docs/specs/std-archive.md): tar and zip read against what
-- the real tools wrote (tests/std/archive_data/, made by its make.sh,
-- manifest.json listing each archive as Python reads it), written and read
-- back, and extraction that hostile archives cannot escape.
local archive = require("@std.archive")
local fs = require("@std.fs")
local hash = require("@std.hash")
local json = require("@std.json")
local tar = require("@std.archive.tar")
local test = require("@std.test")
local zip = require("@std.archive.zip")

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

-- Everything a reader holds, data included (as strings).
local function contents(r)
    local out = {}
    while true do
        local entry, message, code = r:next()
        if not entry then
            assert(not message, message)
            return out, code
        end
        local e = {name = entry.name, kind = entry.kind, size = entry.size, mode = entry.mode,
                   mtime = entry.mtime, link = entry.link}
        if entry.kind == "file" then e.data = assert(entry:read_all({max = false})) end
        out[#out + 1] = e
    end
end

local function temp_dir()
    return assert(fs.temp_dir({prefix = "archive-test-"}))
end

local BIG = ("0123456789abcdef"):rep(200000)        -- 3.2 MB

test.describe("tar writer", function()
    test("round trips: files, directories, links, long names, modes and times", function()
        local long_dir = ("d"):rep(120) .. "/" .. ("f"):rep(90)          -- prefix + name
        local long_one = ("x"):rep(300)                                  -- pax path
        local w = tar.writer()
        w:add("hello.txt", "Hello\n", {mode = "600", mtime = 1700000000})
        w:add("empty.txt", "", {mtime = 0})
        w:add_dir("dir", {mtime = 5})
        w:add_dir("dir/sub/", {mode = "700", mtime = 6})
        w:add(long_dir, "a", {mtime = 7})
        w:add(long_one, "b", {mtime = 8})
        w:add_symlink("link", ("t"):rep(150), {mtime = 9})
        w:add_symlink("near", "hello.txt", {mtime = 10})
        w:add("ñandú/café.txt", "café\n", {mtime = 11})
        w:add("old.txt", "old", {mtime = -5})
        w:add("future.txt", "future", {mtime = 2 ^ 40})
        w:add("big.bin", BIG, {mtime = 12})
        local data = assert(w:finish())
        test.eq(#data % 10240, 0)
        test.eq(contents(tar.reader(data)), {
            {name = "hello.txt", kind = "file", size = 6, mode = "600", mtime = 1700000000, data = "Hello\n"},
            {name = "empty.txt", kind = "file", size = 0, mode = "644", mtime = 0, data = ""},
            {name = "dir/", kind = "dir", size = 0, mode = "755", mtime = 5},
            {name = "dir/sub/", kind = "dir", size = 0, mode = "700", mtime = 6},
            {name = long_dir, kind = "file", size = 1, mode = "644", mtime = 7, data = "a"},
            {name = long_one, kind = "file", size = 1, mode = "644", mtime = 8, data = "b"},
            {name = "link", kind = "symlink", size = 0, mode = "777", mtime = 9, link = ("t"):rep(150)},
            {name = "near", kind = "symlink", size = 0, mode = "777", mtime = 10, link = "hello.txt"},
            {name = "ñandú/café.txt", kind = "file", size = 6, mode = "644", mtime = 11, data = "café\n"},
            {name = "old.txt", kind = "file", size = 3, mode = "644", mtime = -5, data = "old"},
            {name = "future.txt", kind = "file", size = 6, mode = "644", mtime = 2 ^ 40, data = "future"},
            {name = "big.bin", kind = "file", size = #BIG, mode = "644", mtime = 12, data = BIG},
        })
    end)

    test("a reader as data, with its size", function()
        local w = tar.writer()
        w:add("big.bin", stream(BIG, 1000), {size = #BIG, mtime = 1})
        w:add("after.txt", "after", {mtime = 1})
        local got = contents(tar.reader(assert(w:finish())))
        test.eq({got[1].data == BIG, got[2].data}, {true, "after"})
    end)

    test("a reader must give exactly its size, and say it", function()
        test.raises(function() tar.writer():add("x", stream("abc", 10)) end, "size")
        local w = tar.writer()
        local ok, _, code = w:add("short", stream("abc", 10), {size = 5})
        test.eq({ok, code}, {nil, "invalid"})
        w = tar.writer()
        ok, _, code = w:add("long", stream("abcdef", 10), {size = 5})
        test.eq({ok, code}, {nil, "invalid"})
    end)

    test("names that cannot be written raise", function()
        for _, name in ipairs({"/etc/passwd", "../x", "a/../../x", "a\0b", "", "."}) do
            test.raises(function() tar.writer():add(name, "x") end, "name")
        end
    end)

    test("gzip and zstd; the same input gives the same bytes", function()
        for _, compression in ipairs({"none", "gzip", "zstd"}) do
            local function make()
                local w = tar.writer({compression = compression})
                w:add("a.txt", BIG, {mtime = 1})
                w:add_dir("d", {mtime = 1})
                return assert(w:finish())
            end
            local one, two = make(), make()
            test.eq(one, two, compression)
            test.eq(#contents(tar.reader(one)), 2, compression)
            if compression ~= "none" then test.ok(#one < #BIG / 10, compression) end
        end
    end)

    test("to a path (compression from its extension) and to a stream", function()
        local dir = temp_dir()
        local w = assert(tar.writer(dir .. "/out.tar.gz"))
        w:add("a.txt", "a", {mtime = 1})
        test.eq(fs.exists(dir .. "/out.tar.gz"), false)   -- a temporary until finish
        test.eq(w:finish(), true)
        local data = assert(fs.read(dir .. "/out.tar.gz"))
        test.eq(data:sub(1, 2), "\31\139")
        test.eq(contents(assert(tar.open(dir .. "/out.tar.gz")))[1].data, "a")
        local pieces = {}
        local out = {write = function(_, piece) pieces[#pieces + 1] = piece return true end}
        w = tar.writer(out, {compression = "zstd"})
        w:add("a.txt", "a", {mtime = 1})
        test.eq(w:finish(), true)
        test.eq(contents(tar.reader(table.concat(pieces)))[1].data, "a")
        -- an abandoned writer leaves nothing
        w = assert(tar.writer(dir .. "/gone.tar"))
        w:add("a.txt", "a")
        w:close()
        test.eq(fs.list(dir), {"out.tar.gz"})
        assert(fs.remove(dir, {recursive = true}))
    end)

    test("a stream's write error is the writer's", function()
        local out = {write = function() return nil, "net.write: broken pipe", "closed" end}
        local w = tar.writer(out)
        local ok, message, code = w:add("a.txt", ("x"):rep(100000))
        if ok then ok, message, code = w:finish() end
        test.eq({ok, message, code}, {nil, "net.write: broken pipe", "closed"})
    end)

    test("add_file: a file, a directory, a symlink (or what it points to)", function()
        local dir = temp_dir()
        assert(fs.write(dir .. "/f.sh", "#!/bin/sh\n", {mode = "750"}))
        assert(fs.touch(dir .. "/f.sh", {mtime = 1600000000}))
        assert(fs.symlink("f.sh", dir .. "/l"))
        assert(fs.mkdir(dir .. "/d"))
        local w = tar.writer()
        assert(w:add_file("f.sh", dir .. "/f.sh"))
        assert(w:add_file("l", dir .. "/l"))
        assert(w:add_file("lf", dir .. "/l", {follow = true}))
        assert(w:add_file("d", dir .. "/d"))
        local ok, _, code = w:add_file("missing", dir .. "/missing")
        test.eq({ok, code}, {nil, "not_found"})
        local got = contents(tar.reader(assert(w:finish())))
        test.eq({got[1].kind, got[1].mode, got[1].mtime, got[1].data}, {"file", "750", 1600000000, "#!/bin/sh\n"})
        test.eq({got[2].kind, got[2].link}, {"symlink", "f.sh"})
        test.eq({got[3].kind, got[3].data}, {"file", "#!/bin/sh\n"})
        test.eq({got[4].name, got[4].kind}, {"d/", "dir"})
        assert(fs.remove(dir, {recursive = true}))
    end)
end)

-- Little-endian bytes.
local function le(value, n)
    local out = {}
    for i = 1, n do
        out[i] = string.char(value % 256)
        value = math.floor(value / 256)
    end
    return table.concat(out)
end

-- A stored zip made by hand: `entries` of {name, data, at = an offset to
-- point the directory entry at (default: its own local header)}.
local function raw_zip(entries, comment)
    local locals, central, offsets = {}, {}, {}
    local at = 0
    for i, e in ipairs(entries) do
        local crc = hash.crc32(e.data)
        local head = "PK\3\4" .. le(20, 2) .. le(0, 2) .. le(0, 2) .. le(0, 4) .. le(crc, 4) .. le(e.csize or #e.data, 4)
            .. le(#e.data, 4) .. le(#e.name, 2) .. le(0, 2) .. e.name
        offsets[i] = at
        locals[#locals + 1] = (e.raw or head .. e.data)
        at = at + #locals[#locals]
    end
    for i, e in ipairs(entries) do
        central[#central + 1] = "PK\1\2" .. le(e.made_by or 0x031e, 2) .. le(20, 2) .. le(0, 2) .. le(0, 2) .. le(0, 4)
            .. le(hash.crc32(e.data), 4) .. le(e.csize or #e.data, 4) .. le(#e.data, 4) .. le(#e.name, 2)
            .. le(0, 2) .. le(0, 2) .. le(0, 2) .. le(0, 2) .. le((e.attr or 0x81a4) * 65536, 4) .. le(e.at or offsets[i], 4)
            .. e.name
    end
    local cd = table.concat(central)
    comment = comment or ""
    return table.concat(locals) .. cd .. "PK\5\6" .. le(0, 2) .. le(0, 2) .. le(#entries, 2) .. le(#entries, 2)
        .. le(#cd, 4) .. le(at, 4) .. le(#comment, 2) .. comment
end

-- Every entry of a zip reader, keeping only the keys the manifest has.
local function like_manifest(r, want, size)
    local got = {}
    local entries, message, code = entries_of(r, size)
    if not entries then return nil, message, code end
    for i, e in ipairs(entries) do
        local w, g = want[i] or {}, {}
        for k in pairs(w) do g[k] = e[k] end
        g.name, g.kind, g.size = e.name, e.kind, e.size
        got[i] = g
    end
    return got
end

local ZIPS = {"info.zip", "symlinks.zip", "store.zip", "zip64.zip", "stream.zip", "stub.zip",
              "stub_raw.zip", "python.zip", "empty.zip", "backslash.zip", "zip_dotdot.zip", "zip_absolute.zip",
              "zip_backslash_dotdot.zip", "zip_symlink_out.zip", "zip_setuid.zip"}

test.describe("zip reader", function()
    test("every fixture reads as the tools wrote it, from a path and a string", function()
        for _, name in ipairs(ZIPS) do
            local want = MANIFEST[name]
            test.eq(like_manifest(assert(zip.open(DATA .. name)), want), want, name .. " (path)")
            test.eq(like_manifest(assert(zip.reader(read(name))), want, 1000), want, name .. " (string)")
        end
    end)

    test("find, at any time; entries can be read in any order", function()
        local r = assert(zip.open(DATA .. "store.zip"))
        local text, hello = assert(r:find("text.txt")), assert(r:find("hello.txt"))
        test.eq(hello:read(5), "Hello")
        test.ok(#assert(text:read_all()) > 1000)
        test.eq(hello:read_all(), ", archive\n")
        local missing, _, code = r:find("nope")
        test.eq({missing, code}, {nil, "not_found"})
        r:close()
    end)

    test("unsupported: encryption, other methods", function()
        for _, name in ipairs({"encrypted.zip", "lzma.zip", "bzip2.zip"}) do
            local r = assert(zip.open(DATA .. name))
            local entry = assert(r:next())
            local data, _, code = entry:read(100)
            test.eq({data, code}, {nil, "unsupported"}, name)
        end
    end)

    test("a local header that disagrees with the directory", function()
        local r, _, code = zip.reader(read("mismatch.zip"))
        test.eq({r, code}, {nil, "invalid"})
    end)

    test("overlapping entries and duplicate names", function()
        local inner = raw_zip({{name = "b", data = ("B"):rep(100)}})
        local b_local = inner:sub(1, 30 + 1 + 100)
        -- a's data holds b's local header and data; b's entry points inside a
        local data = raw_zip({{name = "a", data = b_local}, {name = "b", data = ("B"):rep(100), at = 30 + 1, raw = ""}})
        local r, _, code = zip.reader(data)
        test.eq({r, code}, {nil, "invalid"})
        r, _, code = zip.reader(raw_zip({{name = "same", data = "1"}, {name = "same", data = "2"}}))
        test.eq({r, code}, {nil, "invalid"})
    end)

    test("a fake end record in the comment is passed over", function()
        local fake = "PK\5\6" .. le(0, 2) .. le(0, 2) .. le(1, 2) .. le(1, 2) .. le(46, 4) .. le(0, 4) .. le(0, 2)
        local r = assert(zip.reader(raw_zip({{name = "real.txt", data = "real"}}, fake)))
        test.eq(assert(r:next()).name, "real.txt")
    end)

    test("damage is an error, never a raise or a hang", function()
        local good = read("store.zip")
        local at = good:find("Hello, archive", 1, true)
        local bad = good:sub(1, at - 1) .. "J" .. good:sub(at + 1)
        local entry = assert(assert(zip.reader(bad)):find("hello.txt"))
        local data, _, code = entry:read_all()
        test.eq({data, code}, {nil, "invalid"})
        local small = read("python.zip")
        for cut = 0, #small - 1 do
            local r, message, c = zip.reader(small:sub(1, cut))
            test.eq(r, nil, "cut at " .. cut)
            test.ok(c == "invalid" or c == "truncated", "cut at " .. cut .. ": " .. tostring(message))
        end
        local r, _, c = zip.reader("not a zip at all, not even close to one")
        test.eq({r, c}, {nil, "invalid"})
        -- zip 3.0 with -fz to a pipe: an end record pointing at no zip64 record
        -- (unzip and Python cannot read it either)
        r, _, c = zip.open(DATA .. "stdin.zip")
        test.eq({r, c}, {nil, "invalid"})
    end)

    test("a deflated entry whose data says more than its sizes", function()
        local info = read("info.zip")
        local r = assert(zip.reader(info))
        local entry = assert(r:find("text.txt"))
        test.ok(entry.size > 1000)
        -- the directory's uncompressed size lowered by one: the data is too long
        local cd = info:find("PK\1\2", 1, true)
        local i = cd
        while true do
            local name_len = info:byte(i + 28) + info:byte(i + 29) * 256
            if info:sub(i + 46, i + 45 + name_len) == "text.txt" then break end
            local extra = info:byte(i + 30) + info:byte(i + 31) * 256
            local comment = info:byte(i + 32) + info:byte(i + 33) * 256
            i = i + 46 + name_len + extra + comment
        end
        local size = info:byte(i + 24) + info:byte(i + 25) * 256 + info:byte(i + 26) * 65536
        local lowered = info:sub(1, i + 23) .. le(size - 1, 4) .. info:sub(i + 28)
        -- and in its local header (where the directory says it is)
        local at = info:byte(i + 42) + info:byte(i + 43) * 256 + info:byte(i + 44) * 65536 + 1
        lowered = lowered:sub(1, at + 21) .. le(size - 1, 4) .. lowered:sub(at + 26)
        entry = assert(assert(zip.reader(lowered)):find("text.txt"))
        local data, _, code = entry:read_all()
        test.eq({data, code}, {nil, "invalid"})
    end)

    test("limits: entries and max", function()
        local r, _, code = zip.open(DATA .. "info.zip", {entries = 3})
        test.eq({r, code}, {nil, "too_long"})
        r = assert(zip.open(DATA .. "store.zip", {max = 10000}))
        local entry = assert(r:find("data.bin"))
        local data
        data, _, code = entry:read(100)
        test.eq({data, code}, {nil, "too_long"})
        data, _, code = assert(r:find("data.bin")):read_all({max = 100})
        test.eq({data, code}, {nil, "too_long"})
    end)

    test("open fails with fs's code; data that is not a zip", function()
        local r, _, code = zip.open(DATA .. "missing.zip")
        test.eq({r, code}, {nil, "not_found"})
    end)
end)

-- An HTTP-like body: `data` given by read(n) in pieces of `size`, no size known.
local RANDOMISH = (function()
    local out, x = {}, 12345
    for i = 1, 30000 do
        x = (x * 16807) % 2147483647                  -- Park-Miller: exact in doubles
        out[i] = string.char(math.floor(x / 256) % 256)
    end
    return table.concat(out)
end)()

test.describe("zip writer", function()
    test("round trips: files, directories, links, modes, times, a reader of unknown size", function()
        local w = zip.writer()
        w:add("hello.txt", "Hello\n", {mode = "600", mtime = 1700000000})
        w:add("empty.txt", "", {mtime = 1700000000})
        w:add_dir("dir", {mtime = 1700000000})
        w:add_symlink("link", "hello.txt", {mtime = 1700000000})
        w:add("ñandú/café.txt", "café\n", {mtime = 0})
        w:add("run.sh", "#!/bin/sh\n", {mode = "755", mtime = -86400})
        w:add("random.bin", RANDOMISH, {mtime = 1700000000})
        w:add("big.bin", stream(BIG, 777), {mtime = 1700000000})
        local data = assert(w:finish())
        test.eq(contents(assert(zip.reader(data))), {
            {name = "hello.txt", kind = "file", size = 6, mode = "600", mtime = 1700000000, data = "Hello\n"},
            {name = "empty.txt", kind = "file", size = 0, mode = "644", mtime = 1700000000, data = ""},
            {name = "dir/", kind = "dir", size = 0, mode = "755", mtime = 1700000000},
            {name = "link", kind = "symlink", size = 0, mode = "777", mtime = 1700000000, link = "hello.txt"},
            {name = "ñandú/café.txt", kind = "file", size = 6, mode = "644", mtime = 0, data = "café\n"},
            {name = "run.sh", kind = "file", size = 10, mode = "755", mtime = -86400, data = "#!/bin/sh\n"},
            {name = "random.bin", kind = "file", size = #RANDOMISH, mode = "644", mtime = 1700000000, data = RANDOMISH},
            {name = "big.bin", kind = "file", size = #BIG, mode = "644", mtime = 1700000000, data = BIG},
        })
    end)

    test("deflate, or store when deflate does not shrink; the UTF-8 flag", function()
        local w = zip.writer()
        w:add("text.txt", ("abc"):rep(1000), {mtime = 1})
        w:add("random.bin", RANDOMISH, {mtime = 1})
        w:add("ñ", "x", {mtime = 1})
        local data = assert(w:finish())
        local function local_at(name)
            local at = 1
            while true do
                at = assert(data:find("PK\3\4", at, true))
                local n = data:byte(at + 26) + data:byte(at + 27) * 256
                if data:sub(at + 30, at + 29 + n) == name then return at end
                at = at + 4
            end
        end
        local function method(name) local at = local_at(name) return data:byte(at + 8) end
        local function flags(name) local at = local_at(name) return data:byte(at + 6) + data:byte(at + 7) * 256 end
        test.eq({method("text.txt"), method("random.bin")}, {8, 0})
        test.eq({math.floor(flags("ñ") / 2048) % 2, math.floor(flags("text.txt") / 2048) % 2}, {1, 0})
    end)

    test("the same input gives the same bytes", function()
        local function make()
            local w = zip.writer({level = 9})
            w:add("a.txt", BIG, {mtime = 1})
            w:add("b.txt", stream("bbb", 1), {mtime = 1})
            w:add_dir("d", {mtime = 1})
            return assert(w:finish())
        end
        test.eq(make(), make())
    end)

    test("zip64 records when needed (forced here: 4 GiB is too slow for a test)", function()
        local w = zip.writer()
        w._zip64 = true
        w:add("a.txt", "a", {mtime = 1})
        w:add("b.txt", stream(BIG, 4096), {mtime = 1})
        local data = assert(w:finish())
        test.ok(data:find("PK\6\6", 1, true) and data:find("PK\6\7", 1, true))
        local got = contents(assert(zip.reader(data)))
        test.eq({got[1].data, got[2].data == BIG}, {"a", true})
    end)

    test("names that cannot be written raise", function()
        for _, name in ipairs({"/etc/passwd", "../x", "a\0b", ""}) do
            test.raises(function() zip.writer():add(name, "x") end, "name")
        end
    end)

    test("to a path and to a stream; an abandoned writer leaves nothing", function()
        local dir = temp_dir()
        local w = assert(zip.writer(dir .. "/out.zip"))
        w:add("a.txt", "a", {mtime = 1})
        test.eq(fs.exists(dir .. "/out.zip"), false)
        test.eq(w:finish(), true)
        test.eq(contents(assert(zip.open(dir .. "/out.zip")))[1].data, "a")
        local pieces = {}
        w = zip.writer({write = function(_, piece) pieces[#pieces + 1] = piece return true end})
        w:add("a.txt", stream(BIG, 5000), {mtime = 1})
        test.eq(w:finish(), true)
        test.eq(contents(assert(zip.reader(table.concat(pieces))))[1].data == BIG, true)
        w = assert(zip.writer(dir .. "/gone.zip"))
        w:add("a.txt", "a")
        w:close()
        test.eq(fs.list(dir), {"out.zip"})
        assert(fs.remove(dir, {recursive = true}))
    end)

    test("add_file: a file, a directory, a symlink", function()
        local dir = temp_dir()
        assert(fs.write(dir .. "/f.sh", "#!/bin/sh\n", {mode = "750"}))
        assert(fs.touch(dir .. "/f.sh", {mtime = 1600000000}))
        assert(fs.symlink("f.sh", dir .. "/l"))
        assert(fs.mkdir(dir .. "/d"))
        local w = zip.writer()
        assert(w:add_file("f.sh", dir .. "/f.sh"))
        assert(w:add_file("l", dir .. "/l"))
        assert(w:add_file("d", dir .. "/d"))
        local got = contents(assert(zip.reader(assert(w:finish()))))
        test.eq({got[1].mode, got[1].mtime, got[1].data}, {"750", 1600000000, "#!/bin/sh\n"})
        test.eq({got[2].kind, got[2].link}, {"symlink", "f.sh"})
        test.eq({got[3].name, got[3].kind}, {"d/", "dir"})
        assert(fs.remove(dir, {recursive = true}))
    end)
end)

-- A destination inside a fresh directory: escapes land in `base`.
local function sandbox()
    local base = temp_dir()
    assert(fs.mkdir(base .. "/dest"))
    return base, base .. "/dest"
end

local function cleanup(base)
    for entry in fs.walk(base) do
        if entry.type == "dir" then fs.chmod(entry.path, "755") end
    end
    fs.chmod(base, "755")
    assert(fs.remove(base, {recursive = true}))
end

local function tar_of(build)
    local w = tar.writer()
    build(w)
    return assert(w:finish())
end

local function save(base, name, data)
    local p = base .. "/" .. name
    assert(fs.write(p, data))
    return p
end

local EVIL = "/tmp/luna-archive-evil.txt"

test.describe("extraction", function()
    test("a tar and a zip land as the tools wrote them", function()
        local base, dest = sandbox()
        local report = assert(tar.extract(DATA .. "gnu.tar", dest))
        test.eq(report.entries, #MANIFEST["gnu.tar"] - 1)        -- "./" has no name left
        test.eq(fs.read(dest .. "/dir/sub/deep.txt"), "deep\n")
        test.eq(hash.crc32(assert(fs.read(dest .. "/data.bin"))), 417862647)
        test.eq(fs.readlink(dest .. "/link"), "hello.txt")
        local info = assert(fs.stat(dest .. "/run.sh"))
        test.eq({info.mode, info.mtime}, {"755", 1700000000})
        test.eq(assert(fs.stat(dest .. "/hard.txt")).inode, assert(fs.stat(dest .. "/hello.txt")).inode)
        test.eq(assert(fs.stat(dest .. "/dir")).mtime, 1700000000)
        local zdest = base .. "/z"
        assert(zip.extract(DATA .. "info.zip", zdest))
        test.eq(fs.read(zdest .. "/ñandú/café.txt"), "café\n")
        test.eq(assert(fs.stat(zdest .. "/run.sh")).mode, "755")
        cleanup(base)
    end)

    test("hostile fixtures are refused and nothing lands outside", function()
        fs.remove(EVIL)
        for _, name in ipairs({"dotdot.tar", "dotdot_inner.tar", "absolute.tar", "symlink_out.tar",
                               "symlink_parent.tar", "symlink_chain.tar", "symlink_abs.tar", "hardlink_out.tar",
                               "hardlink_rel.tar", "zip_dotdot.zip", "zip_absolute.zip", "zip_symlink_out.zip"}) do
            local base, dest = sandbox()
            local extract = name:find("%.zip$") and zip.extract or tar.extract
            local report, message, code = extract(DATA .. name, dest)
            test.eq({report, code}, {nil, "unsafe"}, name .. ": " .. tostring(message))
            test.eq(fs.list(base), {"dest"}, name)
            test.eq(fs.exists(EVIL), false, name)
            cleanup(base)
        end
    end)

    test("links that stay inside are fine; a link through a link is not", function()
        local base, dest = sandbox()
        assert(tar.extract(DATA .. "symlink_in.tar", dest))
        test.eq(fs.read(dest .. "/dir/link"), "inside\n")
        test.eq(fs.read(dest .. "/up/target.txt"), "inside\n")
        cleanup(base)
        -- p -> . then p/l -> ../etc: textually inside, really outside
        base, dest = sandbox()
        local data = tar_of(function(w)
            w:add_symlink("p", ".")
            w:add_symlink("p/l", "../etc")
        end)
        local report, _, code = tar.extract(save(base, "a.tar", data), dest)
        test.eq({report, code}, {nil, "unsafe"})
        cleanup(base)
        -- q -> p/.. before p -> .
        base, dest = sandbox()
        data = tar_of(function(w)
            w:add_symlink("q", "p/..")
            w:add_symlink("p", ".")
        end)
        report, _, code = tar.extract(save(base, "a.tar", data), dest)
        test.eq({report, code}, {nil, "unsafe"})
        test.eq(fs.lstat(dest .. "/q"), nil)
        cleanup(base)
    end)

    test("a hard link only to a regular file of this run", function()
        local base, dest = sandbox()
        assert(tar.extract(DATA .. "hardlink_in.tar", dest))
        test.eq(fs.read(dest .. "/two.txt"), "one\n")
        cleanup(base)
        base, dest = sandbox()
        local data = tar_of(function(w) w:add_symlink("s", "../../x") end)
        -- a hard link to the symlink would copy the link elsewhere: refused
        data = data:sub(1, 512) .. header({name = "a/h", type = "1", link = "s"}) .. END
        local report, _, code = tar.extract(save(base, "a.tar", data), dest)
        test.eq({report, code}, {nil, "unsafe"})
        cleanup(base)
    end)

    test("what is already on disk: links out, dangling links, overwrite", function()
        local base, dest = sandbox()
        assert(fs.symlink("/tmp", dest .. "/cfg"))
        local data = tar_of(function(w) w:add("cfg/x.txt", "x") end)
        local report, _, code = tar.extract(save(base, "a.tar", data), dest)
        test.eq({report, code}, {nil, "unsafe"})
        data = tar_of(function(w) w:add_dir("cfg", {mode = "777"}) end)
        report, _, code = tar.extract(save(base, "b.tar", data), dest)
        test.eq({report, code}, {nil, "exists"})
        assert(tar.extract(save(base, "b.tar", data), dest, {overwrite = true}))
        test.eq({fs.lstat(dest .. "/cfg").type, fs.stat("/tmp").mode ~= "755"}, {"dir", true})
        -- a file over a dangling link: replaced, never written through
        fs.remove(EVIL)
        assert(fs.symlink(EVIL, dest .. "/f"))
        data = tar_of(function(w) w:add("f", "data") end)
        report, _, code = tar.extract(save(base, "c.tar", data), dest)
        test.eq({report, code}, {nil, "exists"})
        assert(tar.extract(save(base, "c.tar", data), dest, {overwrite = true}))
        test.eq({fs.lstat(dest .. "/f").type, fs.exists(EVIL)}, {"file", false})
        -- a file over a directory is never a removal
        assert(fs.mkdir(dest .. "/keep"))
        data = tar_of(function(w) w:add("keep", "x") end)
        report, _, code = tar.extract(save(base, "d.tar", data), dest, {overwrite = true})
        test.eq({report, code}, {nil, "exists"})
        cleanup(base)
    end)

    test("modes without setuid or group/other write; devices skipped and reported", function()
        local base, dest = sandbox()
        assert(tar.extract(DATA .. "setuid.tar", dest))
        test.eq({fs.stat(dest .. "/suid").mode, fs.stat(dest .. "/sticky").mode}, {"755", "755"})
        assert(zip.extract(DATA .. "zip_setuid.zip", base .. "/z"))
        test.eq(fs.stat(base .. "/z/suid").mode, "755")
        local report = assert(tar.extract(DATA .. "device.tar", base .. "/dev"))
        test.eq({report.entries, #report.skipped, report.skipped[1].name}, {1, 3, "null"})
        test.eq(fs.read(base .. "/dev/after.txt"), "after\n")
        local data = tar_of(function(w) w:add("open.txt", "x", {mode = "666"}) end)
        assert(tar.extract(save(base, "a.tar", data), base .. "/m"))
        test.eq(fs.stat(base .. "/m/open.txt").mode, "644")
        cleanup(base)
    end)

    test("strip, './', duplicates, a file then a directory of its name", function()
        local base, dest = sandbox()
        local data = tar_of(function(w)
            w:add_dir("pkg-1.0")
            w:add("pkg-1.0/README", "readme")
            w:add("pkg-1.0/src/./a.lua", "a")
            w:add("top.txt", "stripped away")
        end)
        local report = assert(tar.extract(save(base, "a.tar", data), dest, {strip = 1}))
        test.eq({fs.list(dest), fs.read(dest .. "/src/a.lua"), report.entries}, {{"README", "src"}, "a", 2})
        assert(tar.extract(DATA .. "duplicate.tar", base .. "/dup"))
        test.eq(fs.read(base .. "/dup/same.txt"), "second\n")
        local _, _, code = tar.extract(DATA .. "file_then_dir.tar", base .. "/ftd")
        test.eq(code, "not_dir")
        cleanup(base)
    end)

    test("read-only directories still receive their children", function()
        local base, dest = sandbox()
        local data = tar_of(function(w)
            w:add_dir("ro", {mode = "555", mtime = 1000})
            w:add("ro/x.txt", "x")
        end)
        assert(tar.extract(save(base, "a.tar", data), dest))
        test.eq({fs.read(dest .. "/ro/x.txt"), fs.stat(dest .. "/ro").mode, fs.stat(dest .. "/ro").mtime},
                {"x", "555", 1000})
        cleanup(base)
    end)

    test("skip_unsafe, links, filter", function()
        local base, dest = sandbox()
        local report = assert(tar.extract(DATA .. "dotdot.tar", dest, {skip_unsafe = true}))
        test.eq({fs.list(dest), report.skipped[1].name}, {{"ok.txt"}, "../evil.txt"})
        report = assert(tar.extract(DATA .. "symlink_in.tar", base .. "/nolinks", {links = false}))
        test.eq({fs.list(base .. "/nolinks"), #report.skipped}, {{"dir"}, 2})
        assert(tar.extract(DATA .. "symlink_abs.tar", base .. "/any", {links = "any"}))
        test.eq(fs.readlink(base .. "/any/passwd"), "/etc/passwd")
        assert(tar.extract(DATA .. "gnu.tar", base .. "/some", {filter = function(e) return e.name:find("^dir") end}))
        test.eq(fs.list(base .. "/some"), {"dir"})
        cleanup(base)
    end)

    test("a zip made on DOS: backslashes are separators there, characters elsewhere", function()
        local base, dest = sandbox()
        local unix = raw_zip({{name = "..\\evil.txt", data = "x"}})
        assert(zip.extract(save(base, "u.zip", unix), dest))
        test.eq(fs.list(dest), {"..\\evil.txt"})
        local dos = raw_zip({{name = "..\\evil.txt", data = "x", made_by = 20}})
        local report, _, code = zip.extract(save(base, "d.zip", dos), base .. "/d")
        test.eq({report, code}, {nil, "unsafe"})
        local ok = raw_zip({{name = "dir\\file.txt", data = "x", made_by = 20}})
        assert(zip.extract(save(base, "o.zip", ok), base .. "/o"))
        test.eq(fs.read(base .. "/o/dir/file.txt"), "x")
        cleanup(base)
    end)

    test("limits: a bomb stopped before it writes, max, entries", function()
        local base, dest = sandbox()
        local report, _, code = tar.extract(DATA .. "bomb.tar.zst", dest)
        test.eq({report, code, fs.list(dest)}, {nil, "too_long", {}})
        report, _, code = tar.extract(DATA .. "gnu.tar", base .. "/m", {max = 1000})
        test.eq({report, code}, {nil, "too_long"})
        report, _, code = zip.extract(DATA .. "store.zip", base .. "/z", {max = 1000})
        test.eq({report, code}, {nil, "too_long"})
        report, _, code = tar.extract(DATA .. "gnu.tar", base .. "/e", {entries = 3})
        test.eq({report, code}, {nil, "too_long"})
        cleanup(base)
    end)

    test("list: what each archive holds", function()
        local entries = assert(tar.list(DATA .. "hardlink_in.tar"))
        test.eq({entries[1].name, entries[2].kind, entries[2].link}, {"one.txt", "hardlink", "one.txt"})
        entries = assert(zip.list(DATA .. "python.zip"))
        test.eq({entries[1].name, entries[2].name}, {"a/b.txt", "a/"})
        local list, _, code = tar.list(DATA .. "missing.tar")
        test.eq({list, code}, {nil, "not_found"})
    end)
end)

-- A small tree under `dir`: files, a nested directory, a link.
local function tree(dir)
    assert(fs.mkdir(dir .. "/src/lib", {parents = true}))
    assert(fs.write(dir .. "/src/main.lua", "print('hi')\n"))
    assert(fs.write(dir .. "/src/lib/util.lua", ("-- util\n"):rep(500)))
    assert(fs.write(dir .. "/Luna.toml", "[package]\nname = \"x\"\n"))
    assert(fs.symlink("main.lua", dir .. "/src/entry.lua"))
end

test.describe("@std.archive", function()
    test("the format comes from the content", function()
        for _, name in ipairs({"gnu.tar", "gnu.tar.gz", "pax.tar.zst", "v7.tar", "info.zip", "stub.zip", "python.zip"}) do
            local r = assert(archive.open(DATA .. name), name)
            test.ok(r:next(), name)
            r:close()
        end
        local base = temp_dir()
        local _, _, code = archive.open(save(base, "empty", ""))
        test.eq(code, "invalid")
        _, _, code = archive.open(save(base, "text", "just some text, not an archive\n"))
        test.eq(code, "invalid")
        _, _, code = archive.open(save(base, "b.tar.bz2", "BZh91AY&SY" .. ("\0"):rep(600)))
        test.eq(code, "unsupported")
        cleanup(base)
    end)

    test("extract and list, either format", function()
        local base, dest = sandbox()
        assert(archive.extract(DATA .. "gnu.tar.gz", dest))
        assert(archive.extract(DATA .. "info.zip", base .. "/z"))
        test.eq({fs.read(dest .. "/hello.txt"), fs.read(base .. "/z/hello.txt")}, {"Hello, archive\n", "Hello, archive\n"})
        test.eq(#assert(archive.list(DATA .. "pax.tar.zst")), #MANIFEST["pax.tar"])
        test.eq(#assert(archive.list(DATA .. "store.zip")), 3)
        cleanup(base)
    end)

    test("writer: the format from the extension, or given", function()
        local base = temp_dir()
        for _, name in ipairs({"a.zip", "a.tar", "a.tar.gz", "a.tgz", "a.tar.zst", "a.tzst"}) do
            local w = assert(archive.writer(base .. "/" .. name))
            w:add("x.txt", "x")
            assert(w:finish())
            test.eq(assert(archive.list(base .. "/" .. name))[1].name, "x.txt", name)
        end
        test.raises(function() archive.writer(base .. "/a.rar") end, "format")
        test.raises(function() archive.writer() end, "format")
        local w = archive.writer({format = "tar.zst"})
        w:add("x.txt", "x")
        test.eq(assert(w:finish()):sub(1, 4), "\40\181\47\253")
        cleanup(base)
    end)

    test("create: a tree, in walk order, with links kept", function()
        local base = temp_dir()
        tree(base .. "/proj")
        for _, name in ipairs({"out.tar.gz", "out.zip"}) do
            assert(archive.create(base .. "/" .. name, {base .. "/proj/src", base .. "/proj/Luna.toml"},
                                  {base = base .. "/proj"}))
            local names = {}
            for _, e in ipairs(assert(archive.list(base .. "/" .. name))) do names[#names + 1] = e.name .. ":" .. e.kind end
            test.eq(names, {"src/:dir", "src/entry.lua:symlink", "src/lib/:dir", "src/lib/util.lua:file",
                            "src/main.lua:file", "Luna.toml:file"}, name)
        end
        cleanup(base)
    end)

    test("create is reproducible with mtime, from any path", function()
        local base = temp_dir()
        tree(base .. "/one")
        tree(base .. "/two/deeper")
        for _, name in ipairs({"x.tar.gz", "x.zip", "x.tar.zst"}) do
            assert(archive.create(base .. "/1" .. name, {base .. "/one"}, {base = base .. "/one", mtime = 0}))
            assert(archive.create(base .. "/2" .. name, {base .. "/two/deeper"}, {base = base .. "/two/deeper", mtime = 0}))
            test.eq(fs.read(base .. "/1" .. name), fs.read(base .. "/2" .. name), name)
        end
        cleanup(base)
    end)

    test("create skips its own output; paths outside base raise; failure leaves nothing", function()
        local base = temp_dir()
        tree(base .. "/p")
        assert(archive.create(base .. "/p/self.tar", {base .. "/p"}, {base = base .. "/p"}))
        for _, e in ipairs(assert(archive.list(base .. "/p/self.tar"))) do
            test.ok(not e.name:find("self"), e.name)
        end
        test.raises(function() archive.create(base .. "/o.tar", {base .. "/p"}, {base = base .. "/p/src"}) end, "base")
        local ok, _, code = archive.create(base .. "/o.tar", {base .. "/p/missing"}, {base = base .. "/p"})
        test.eq({ok, code, fs.exists(base .. "/o.tar")}, {nil, "not_found", false})
        test.eq(#fs.list(base), 1)
        local names = {}
        assert(archive.create(base .. "/f.zip", {base .. "/p"}, {base = base .. "/p",
            filter = function(name) return not name:find("lib") end}))
        for _, e in ipairs(assert(archive.list(base .. "/f.zip"))) do names[#names + 1] = e.name end
        test.eq(names, {"Luna.toml", "self.tar", "src/", "src/entry.lua", "src/main.lua"})
        cleanup(base)
    end)
end)

-- What an adversarial review of the code found (each test failed before its fix).
test.describe("review", function()
    test("a zip link target with a NUL is refused (C would cut it to '..')", function()
        local base, dest = sandbox()
        local data = raw_zip({{name = "up", data = "..\0", attr = 0xA1FF}})
        local report, _, code = zip.extract(save(base, "n.zip", data), dest)
        test.eq({report, code}, {nil, "invalid"})
        test.eq(fs.list(dest), {})
        cleanup(base)
    end)

    test("a link on disk to outside: nothing is created through it", function()
        local base, dest = sandbox()
        assert(fs.mkdir(base .. "/outside"))
        assert(fs.symlink("../outside", dest .. "/a"))
        local data = tar_of(function(w) w:add("a/b/c/file", "x") end)
        local report, _, code = tar.extract(save(base, "a.tar", data), dest)
        test.eq({report, code, fs.list(base .. "/outside")}, {nil, "unsafe", {}})
        cleanup(base)
    end)

    test("negative sizes are invalid, in a header or a meta header", function()
        local neg = ("\255"):rep(12)                                   -- base-256: -1
        local entry, _, code = assert(tar.reader(header({size = neg}) .. END)):next()
        test.eq({entry, code}, {nil, "invalid"})
        entry, _, code = assert(tar.reader(header({type = "x", size = neg}) .. END)):next()
        test.eq({entry, code}, {nil, "invalid"})
    end)

    test("pax and GNU long-name data count toward max", function()
        local data = pax({"path=" .. ("p"):rep(3000)}) .. header({}) .. END
        local entry, _, code = assert(tar.reader(data, {max = 1000})):next()
        test.eq({entry, code}, {nil, "too_long"})
    end)

    test("only a few end-record candidates are tried (each may parse a whole directory)", function()
        local real = raw_zip({{name = "real.txt", data = "real"}})
        local fake = "PK\5\6" .. le(0, 2) .. le(0, 2) .. le(1, 2) .. le(1, 2) .. le(46, 4) .. le(0, 4) .. le(0, 2)
        -- the real record behind four fakes (each a candidate ending at the end)
        local fakes = fake:sub(1, 20) .. le(22 * 3, 2) .. fake:sub(1, 20) .. le(22 * 2, 2) .. fake:sub(1, 20)
            .. le(22, 2) .. fake
        local data = real:sub(1, -3) .. le(#fakes, 2) .. fakes
        local r, _, code = zip.reader(data)
        test.eq({r, code}, {nil, "invalid"})
        test.ok(zip.reader(real:sub(1, -3) .. le(#fake * 2, 2) .. fake:sub(1, 20) .. le(22, 2) .. fake))
    end)

    test("a zip's link target is read when asked for, not when the reader opens", function()
        local data = raw_zip({{name = "l", data = "target", attr = 0xA1FF}, {name = "f", data = "x"}})
        local at = data:find("target", 1, true)
        data = data:sub(1, at - 1) .. "TARGET" .. data:sub(at + 6)        -- its CRC no longer matches
        local r = assert(zip.reader(data))
        local link = assert(r:next())
        test.eq({link.kind, link.link}, {"symlink", nil})
        test.eq(assert(r:next()).name, "f")
    end)

    test("names past 240 bytes extract and write", function()
        local base, dest = sandbox()
        local name = ("n"):rep(250)
        local data = tar_of(function(w) w:add(name, "x") end)
        assert(tar.extract(save(base, "a.tar", data), dest))
        test.eq(fs.read(dest .. "/" .. name), "x")
        local w = assert(tar.writer(base .. "/" .. name))
        w:add("x", "x")
        assert(w:finish())
        cleanup(base)
    end)

    test("later entries win over a symlink of the same name", function()
        local base, dest = sandbox()
        local data = tar_of(function(w)
            w:add_symlink("x", "elsewhere")
            w:add_dir("x")
            w:add("x/f", "f")
        end)
        assert(tar.extract(save(base, "a.tar", data), dest))
        test.eq({fs.lstat(dest .. "/x").type, fs.read(dest .. "/x/f")}, {"dir", "f"})
        cleanup(base)
    end)

    test("the UTF-8 flag only for names that are UTF-8", function()
        local w = zip.writer()
        w:add("bad\255name.txt", "x", {mtime = 1})
        local data = assert(w:finish())
        test.eq(math.floor((data:byte(7) + data:byte(8) * 256) / 2048) % 2, 0)
    end)

    test("a file whose size is not what stat said is invalid, in both writers", function()
        -- /proc files say 0 bytes and hold more
        for _, writer in ipairs({tar.writer, zip.writer}) do
            local w = writer()
            local ok, _, code = w:add_file("status", "/proc/self/status")
            test.eq({ok, code}, {nil, "invalid"})
        end
    end)

    test("detection takes a signed checksum, as the tar reader does", function()
        local base = temp_dir()
        local block = header({name = "\200\200\200.txt", checksum = "        "})
        local signed = 0
        for i = 1, 512 do
            local b = block:byte(i)
            signed = signed + (b >= 128 and b - 256 or b)
        end
        block = block:sub(1, 148) .. ("%06o\0 "):format(signed) .. block:sub(157)
        local r = assert(archive.open(save(base, "s.tar", block .. END)))
        test.eq(assert(r:next()).name, "\200\200\200.txt")
        r:close()
        cleanup(base)
    end)

    test("create never holds its output, however its path is spelled", function()
        local base = temp_dir()
        tree(base .. "/src")
        assert(fs.symlink("src", base .. "/alias"))
        assert(archive.create(base .. "/alias/out.tar", {base .. "/src"}, {base = base .. "/src"}))
        for _, e in ipairs(assert(archive.list(base .. "/src/out.tar"))) do
            test.ok(not e.name:find("out%.tar") and not e.name:find("^%."), e.name)
        end
        cleanup(base)
    end)

    test("create leaves nothing when a writer raises", function()
        local base = temp_dir()
        tree(base .. "/p")
        test.raises(function()
            archive.create(base .. "/out.zip", {base .. "/p/src/lib", base .. "/p/src/lib/util.lua"}, {base = base .. "/p"})
        end, "twice")
        test.eq(fs.list(base), {"p"})
        cleanup(base)
    end)
end)
