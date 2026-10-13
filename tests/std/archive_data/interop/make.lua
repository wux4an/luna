-- Writes archives with @std.archive for interop.sh: every format, through
-- every writer path (memory, a path, a stream, create), from one tree.
local archive = require("@std.archive")
local fs = require("@std.fs")
local out = assert(arg[1], "usage: make.lua <dir>")

-- The tree: what every archive holds (interop.sh compares the tools' view).
local tree = out .. "/tree"
assert(fs.mkdir(tree .. "/dir/sub", {parents = true}))
assert(fs.mkdir(tree .. "/emptydir"))
assert(fs.write(tree .. "/hello.txt", "Hello, archive\n"))
assert(fs.write(tree .. "/empty.txt", ""))
assert(fs.write(tree .. "/dir/sub/deep.txt", "deep\n"))
assert(fs.write(tree .. "/ñandú.txt", "café\n"))
assert(fs.write(tree .. "/run.sh", "#!/bin/sh\necho hi\n", {mode = "755"}))
local long = tree .. "/dir/" .. ("n"):rep(150) .. ".txt"
assert(fs.write(long, "long name\n"))
local words, x = {}, 7
for i = 1, 200000 do
    x = (x * 16807) % 2147483647
    words[i] = string.char(math.floor(x / 256) % 256)
end
assert(fs.write(tree .. "/random.bin", table.concat(words)))
assert(fs.write(tree .. "/text.txt", ("luna tar zip entry header\n"):rep(20000)))
assert(fs.symlink("hello.txt", tree .. "/link"))

for _, name in ipairs({"create.tar", "create.tar.gz", "create.tar.zst", "create.zip"}) do
    assert(archive.create(out .. "/" .. name, {tree}, {base = tree, mtime = 1700000000}))
end
-- A writer to a stream (the zip one uses data descriptors).
for _, name in ipairs({"stream.tar.gz", "stream.zip"}) do
    local file = assert(fs.open(out .. "/" .. name, "w"))
    local w = archive.writer(file, {format = name:match("%.(.+)$") == "tar.gz" and "tar.gz" or "zip"})
    w:add("hello.txt", "Hello, archive\n", {mtime = 1700000000})
    local data = assert(fs.open(tree .. "/random.bin"))
    w:add("random.bin", data, {size = 200000, mtime = 1700000000})
    data:close()
    assert(w:finish())
    file:close()
end
