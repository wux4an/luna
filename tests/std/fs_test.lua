-- @std.fs (internals/specs/std-fs.md). Runs with `luna test` and as a built
-- binary (tests/std/binaries.sh), so it only uses @std and the Lua stdlib.
local env = require("@std.env")
local fs = require("@std.fs")
local test = require("@std.test")

-- A fresh directory per test, removed with everything in it at the end.
-- `at(name)` is a path inside it.
local function sandbox(fn)
  return function()
    local dir = assert(fs.temp_dir({ prefix = "luna-fs-test-" }))
    local function at(name)
      return dir .. "/" .. name
    end
    local ok, err = pcall(fn, at, dir)
    -- Directories left without write permission by a test.
    fs.chmod(dir, "700")
    assert(fs.remove(dir, { recursive = true }))
    if not ok then
      error(err, 0)
    end
  end
end

-- Running as root, permission checks do not apply.
local function is_root()
  local probe = "/luna-fs-root-check-" .. tostring(os.time())
  if fs.write(probe, "") then
    os.remove(probe)
    return true
  end
  return false
end

local function sorted_keys(t)
  local keys = {}
  for k in pairs(t) do
    keys[#keys + 1] = k
  end
  table.sort(keys)
  return keys
end

test.describe("read, write, append", function()
  test("round trip of binary data", sandbox(function(at, dir)
    local data = "a\0b\r\n\255" .. ("x"):rep(1024 * 1024)
    test.eq(fs.write(at("data.bin"), data), true)
    test.ok(fs.read(at("data.bin")) == data, "same bytes back")
  end))

  test("an empty file reads as an empty string", sandbox(function(at)
    test.eq(fs.write(at("empty"), "", { parents = true }), true)
    test.eq(fs.read(at("empty")), "")
  end))

  test("write truncates, append adds and creates", sandbox(function(at)
    assert(fs.write(at("f"), "long contents", { parents = true }))
    assert(fs.write(at("f"), "short"))
    test.eq(fs.read(at("f")), "short")
    test.eq(fs.append(at("f"), "+more"), true)
    test.eq(fs.read(at("f")), "short+more")
    test.eq(fs.append(at("new"), "first"), true)
    test.eq(fs.read(at("new")), "first")
  end))

  test("parents creates the missing directories", sandbox(function(at)
    test.eq(fs.write(at("a/b/c.txt"), "deep", { parents = true }), true)
    test.eq(fs.read(at("a/b/c.txt")), "deep")
    test.eq(fs.append(at("a/b/d.txt"), "too", { parents = true }), true)
  end))

  test("atomic replaces the contents, keeps the mode, leaves no temporary", sandbox(function(at, dir)
    assert(fs.write(at("config"), "old", { mode = "640" }))
    test.eq(fs.write(at("config"), "new", { atomic = true }), true)
    test.eq(fs.read(at("config")), "new")
    test.eq(fs.stat(at("config")).mode, "640")
    test.eq(fs.write(at("fresh"), "created", { atomic = true, mode = "600" }), true)
    test.eq(fs.read(at("fresh")), "created")
    test.eq(fs.stat(at("fresh")).mode, "600")
    test.eq(fs.list(dir), { "config", "fresh" })
  end))

  test("mode applies exactly to new files only", sandbox(function(at)
    assert(fs.write(at("secret"), "x", { mode = "600" }))
    test.eq(fs.stat(at("secret")).mode, "600")
    assert(fs.write(at("secret"), "y", { mode = "644" }))
    test.eq(fs.stat(at("secret")).mode, "600")
    assert(fs.append(at("log"), "x", { mode = "640" }))
    test.eq(fs.stat(at("log")).mode, "640")
    assert(fs.write(at("raw"), "x", { mode = 448 })) -- 0700 as an integer
    test.eq(fs.stat(at("raw")).mode, "700")
  end))
end)

test.describe("errors carry their code", function()
  test("a missing file is not_found", sandbox(function(at)
    local path = at("nope.txt")
    test.eq({ fs.read(path) }, { nil, "fs.read: " .. path .. ": no such file or directory", "not_found" })
    test.eq(select(3, fs.write(at("missing/dir/x"), "")), "not_found")
    test.eq(select(3, fs.write(at("missing/dir/y"), "", { atomic = true })), "not_found")
  end))

  test("a directory where a file is expected is is_dir", sandbox(function(at, dir)
    assert(fs.write(at("f"), "", { parents = true }))
    test.eq(select(3, fs.read(dir)), "is_dir")
    test.eq(select(3, fs.write(dir, "x")), "is_dir")
    test.eq(select(3, fs.append(dir, "x")), "is_dir")
  end))

  test("a file where a directory is expected is not_dir", sandbox(function(at)
    assert(fs.write(at("file"), "", { parents = true }))
    test.eq(select(3, fs.read(at("file") .. "/x")), "not_dir")
    test.eq(select(3, fs.write(at("file") .. "/x", "", { parents = true })), "not_dir")
  end))

  test("no permission is permission", sandbox(function(at)
    if is_root() then
      return
    end
    test.eq(select(3, fs.write("/luna-fs-test-" .. tostring(os.time()), "")), "permission")
    assert(fs.mkdir(at("locked")))
    assert(fs.chmod(at("locked"), "500"))
    test.eq(select(3, fs.write(at("locked/x"), "")), "permission")
    test.eq(select(3, fs.mkdir(at("locked/d"))), "permission")
    assert(fs.chmod(at("locked"), "700"))
  end))
end)

test.describe("programming errors raise", function()
  test("bad arguments and options", function()
    test.raises(function() fs.read(nil) end, "bad argument #1")
    test.raises(function() fs.write("x", nil) end, "bad argument #2")
    test.raises(function() fs.write("x", "", { colour = true }) end, "unknown option \"colour\"")
    test.raises(function() fs.write("x", "", { mode = "999" }) end, "invalid mode")
    test.raises(function() fs.append("x", "", { atomic = true }) end, "unknown option \"atomic\"")
    test.raises(function() fs.chmod("x", "rwx") end, "invalid mode")
    test.raises(function() fs.remove("x", { force = true }) end, "unknown option \"force\"")
    test.raises(function() fs.touch("x", { mtime = "now" }) end, "mtime")
  end)
end)

test.describe("open files", function()
  test("w creates and truncates, a appends, read back", sandbox(function(at)
    local f = assert(fs.open(at("f"), "w"))
    test.eq(f:write("x = ", 42, "\n"), true)
    test.eq(f:close(), true)
    f = assert(fs.open(at("f"), "w"))
    assert(f:write("one\n"))
    assert(f:close())
    f = assert(fs.open(at("f"), "a"))
    assert(f:write("two\n"))
    assert(f:close())
    test.eq(fs.read(at("f")), "one\ntwo\n")
    test.eq(fs.read(at("f")), assert(fs.open(at("f"))):read_all())
  end))

  test("x creates a new file only; mode and parents", sandbox(function(at)
    local f = assert(fs.open(at("d/new"), "x", { mode = "600", parents = true }))
    assert(f:close())
    test.eq(fs.stat(at("d/new")).mode, "600")
    test.eq(select(3, fs.open(at("d/new"), "x")), "exists")
  end))

  test("errors when opening", sandbox(function(at, dir)
    local value, err, code = fs.open(at("no"))
    test.eq({ value, code }, { nil, "not_found" })
    test.eq(err, "fs.open: " .. at("no") .. ": no such file or directory")
    test.eq(select(3, fs.open(at("no"), "rw")), "not_found")
    test.eq(select(3, fs.open(dir)), "is_dir")
    test.eq(select(3, fs.open(dir, "w")), "is_dir")
  end))

  test("read(n), read_line, read_all and the end of file", sandbox(function(at)
    assert(fs.write(at("f"), "a\nb\r\nc"))
    local f = assert(fs.open(at("f")))
    test.eq(f:read(1), "a")
    test.eq(f:read_line(), "")
    test.eq(f:read_line(), "b\r")
    test.eq(f:read_line(), "c")
    test.eq({ f:read_line() }, {})
    test.eq({ f:read(4) }, {})
    test.eq(f:read_all(), "")
    assert(f:seek(0))
    test.eq(f:read(100), "a\nb\r\nc")
    assert(f:close())
  end))

  test("lines of a file and of fs.lines; a last line without newline counts", sandbox(function(at)
    assert(fs.write(at("f"), "one\ntwo\n\nfour"))
    local got = {}
    for line in assert(fs.open(at("f"))):lines() do
      got[#got + 1] = line
    end
    test.eq(got, { "one", "two", "", "four" })
    got = {}
    for line in assert(fs.lines(at("f"))) do
      got[#got + 1] = line
    end
    test.eq(got, { "one", "two", "", "four" })
    assert(fs.write(at("empty"), ""))
    for _ in assert(fs.lines(at("empty"))) do
      error("no lines expected")
    end
    test.eq(select(3, fs.lines(at("no"))), "not_found")
  end))

  test("rw reads and writes the same file; seek", sandbox(function(at)
    assert(fs.write(at("f"), "hello world"))
    local f = assert(fs.open(at("f"), "rw"))
    test.eq(f:read(5), "hello")
    assert(f:write("_"))
    test.eq(f:read_all(), "world")
    test.eq(f:seek(0, "end"), 11)
    test.eq(f:seek(-5, "current"), 6)
    test.eq(f:seek(), 0)
    test.eq(f:read_all(), "hello_world")
    test.eq(f:flush(), true)
    test.eq(f:sync(), true)
    test.eq(f:stat().size, 11)
    assert(f:close())
  end))

  test("close twice; closed and wrong-direction use raises", sandbox(function(at)
    assert(fs.write(at("f"), "x"))
    local f = assert(fs.open(at("f")))
    test.eq(f.path, at("f"))
    test.ok(tostring(f):find("^fs%.file %("), tostring(f))
    test.raises(function() f:write("y") end, "not open for writing")
    assert(f:close())
    test.eq(f:close(), true)
    test.raises(function() f:read_all() end, "closed file")
    local w = assert(fs.open(at("g"), "w"))
    test.raises(function() w:read(1) end, "not open for reading")
    test.raises(function() w:write({}) end, "bad argument #1")
    test.raises(function() w:read(0) end, "bad argument #1")
    assert(w:close())
    test.raises(function() fs.open(at("f"), "rwx") end, "invalid how")
    test.raises(function() fs.open(at("f"), "r", { atomic = true }) end, "unknown option")
  end))

  test("standard streams", function()
    test.eq({ fs.stdin.path, fs.stdout.path, fs.stderr.path }, { "<stdin>", "<stdout>", "<stderr>" })
    test.eq(fs.stdout:flush(), true)
    test.eq(type(fs.stdout:is_terminal()), "boolean")
    test.eq(select(3, fs.stdout:close()), "invalid")
    test.eq(select(3, fs.stderr:close()), "invalid")
    test.raises(function() fs.stdin:write("x") end, "not open for writing")
  end)
end)

test.describe("metadata", function()
  test("stat of a file", sandbox(function(at)
    assert(fs.write(at("f"), "12345", { mode = "640" }))
    local info = assert(fs.stat(at("f")))
    test.eq(info.type, "file")
    test.eq(info.size, 5)
    test.eq(info.mode, "640")
    test.eq(info.links, 1)
    test.ok(math.abs(info.mtime - os.time()) < 5, "mtime is now")
    test.eq(sorted_keys(info), { "atime", "ctime", "device", "gid", "inode", "links", "mode", "mtime",
      "size", "type", "uid" })
  end))

  test("stat of a directory, a device and special mode bits", sandbox(function(at, dir)
    test.eq(fs.stat(dir).type, "dir")
    test.eq(fs.stat("/dev/null").type, "char")
    assert(fs.mkdir(at("shared")))
    assert(fs.chmod(at("shared"), "1777"))
    test.eq(fs.stat(at("shared")).mode, "1777")
    assert(fs.write(at("tool"), ""))
    assert(fs.chmod(at("tool"), "4755"))
    test.eq(fs.stat(at("tool")).mode, "4755")
  end))

  test("stat follows links, lstat does not", sandbox(function(at)
    assert(fs.write(at("target"), "abc"))
    assert(fs.symlink("target", at("link")))
    test.eq(fs.stat(at("link")).type, "file")
    test.eq(fs.stat(at("link")).size, 3)
    test.eq(fs.lstat(at("link")).type, "link")
    assert(fs.symlink("missing", at("broken")))
    test.eq(fs.exists(at("broken")), false)
    test.eq(fs.lstat(at("broken")).type, "link")
  end))

  test("exists, is_file, is_dir never fail", sandbox(function(at, dir)
    assert(fs.write(at("f"), ""))
    test.eq({ fs.exists(at("f")), fs.is_file(at("f")), fs.is_dir(at("f")) }, { true, true, false })
    test.eq({ fs.exists(dir), fs.is_file(dir), fs.is_dir(dir) }, { true, false, true })
    test.eq({ fs.exists(at("no")), fs.is_file(at("no")), fs.is_dir(at("no")) }, { false, false, false })
    test.eq(fs.exists(at("f/x")), false)
  end))

  test("stat errors", sandbox(function(at)
    assert(fs.write(at("f"), ""))
    test.eq({ fs.stat(at("no")) }, { nil, "fs.stat: " .. at("no") .. ": no such file or directory", "not_found" })
    test.eq(select(3, fs.lstat(at("f/x"))), "not_dir")
  end))
end)

test.describe("directories", function()
  test("list: names sorted bytewise, without . and ..", sandbox(function(at, dir)
    for _, name in ipairs({ "b", "a", "B", "\195\164", ".hidden" }) do
      assert(fs.write(at(name), ""))
    end
    assert(fs.mkdir(at("sub")))
    test.eq(fs.list(dir), { ".hidden", "B", "a", "b", "sub", "\195\164" })
    test.eq(fs.list(at("sub")), {})
  end))

  test("list errors", sandbox(function(at)
    assert(fs.write(at("f"), ""))
    test.eq(select(3, fs.list(at("no"))), "not_found")
    test.eq(select(3, fs.list(at("f"))), "not_dir")
  end))

  test("mkdir", sandbox(function(at)
    test.eq(fs.mkdir(at("d")), true)
    test.eq(fs.is_dir(at("d")), true)
    test.eq(select(3, fs.mkdir(at("d"))), "exists")
    test.eq(fs.mkdir(at("d"), { parents = true }), true)
    test.eq(select(3, fs.mkdir(at("x/y"))), "not_found")
    test.eq(fs.mkdir(at("x/y/z"), { parents = true, mode = "700" }), true)
    test.eq(fs.stat(at("x/y/z")).mode, "700")
    test.eq(fs.stat(at("x")).mode, "700")
    assert(fs.write(at("f"), ""))
    test.eq(select(3, fs.mkdir(at("f/g"), { parents = true })), "not_dir")
    test.eq(select(3, fs.mkdir(at("f"), { parents = true })), "not_dir")
  end))

  test("remove: a file, a link, an empty directory", sandbox(function(at)
    assert(fs.write(at("f"), ""))
    assert(fs.mkdir(at("d")))
    assert(fs.symlink("d", at("link")))
    test.eq(fs.remove(at("link")), true)
    test.eq(fs.is_dir(at("d")), true)
    test.eq(fs.remove(at("f")), true)
    test.eq(fs.remove(at("d")), true)
    test.eq(fs.exists(at("f")) or fs.exists(at("d")), false)
  end))

  test("remove errors", sandbox(function(at)
    assert(fs.write(at("d/f"), "", { parents = true }))
    test.eq(select(3, fs.remove(at("no"))), "not_found")
    test.eq({ fs.remove(at("d")) }, { nil, "fs.remove: " .. at("d") .. ": directory not empty", "not_empty" })
  end))

  test("remove recursive: a tree, never through links; a missing path is fine", sandbox(function(at)
    assert(fs.write(at("outside/keep.txt"), "keep", { parents = true }))
    assert(fs.write(at("tree/a/b/c.txt"), "", { parents = true }))
    assert(fs.write(at("tree/.hidden"), ""))
    assert(fs.symlink("../outside", at("tree/a/out")))
    test.eq(fs.remove(at("tree"), { recursive = true }), true)
    test.eq(fs.exists(at("tree")), false)
    test.eq(fs.read(at("outside/keep.txt")), "keep")
    test.eq(fs.remove(at("tree"), { recursive = true }), true)
  end))

  test("remove refuses what is never meant", function()
    for _, p in ipairs({ "/", "//", "/.", ".", "./", "..", "a/..", "a/." }) do
      local ok, err, code = fs.remove(p, { recursive = true })
      test.eq({ ok, code }, { nil, "invalid" }, p)
      test.ok(err:find("^fs%.remove: "), err)
    end
    test.eq(select(3, fs.remove("")), "invalid")
  end)
end)

-- A small tree for walk and glob:
--   .hid/z  a/b/y.txt  a/x.txt  c.txt  link -> a
local function tree(at)
  assert(fs.write(at(".hid/z"), "", { parents = true }))
  assert(fs.write(at("a/b/y.txt"), "yy", { parents = true }))
  assert(fs.write(at("a/x.txt"), "x", { parents = true }))
  assert(fs.write(at("c.txt"), ""))
  assert(fs.symlink("a", at("link")))
end

local function walked(dir, opts, on_entry)
  local got = {}
  for entry in fs.walk(dir, opts) do
    if on_entry then
      on_entry(entry)
    end
    local rel = entry.path:sub(#dir + 2)
    got[#got + 1] = entry.err and ("%s!%s"):format(rel, entry.code) or ("%s:%s:%d"):format(rel, entry.type, entry.depth)
  end
  return got
end

test.describe("walk", function()
  test("depth first, sorted, links not followed", sandbox(function(at, dir)
    tree(at)
    test.eq(walked(dir), {
      ".hid:dir:1", ".hid/z:file:2", "a:dir:1", "a/b:dir:2", "a/b/y.txt:file:3",
      "a/x.txt:file:2", "c.txt:file:1", "link:link:1",
    })
  end))

  test("entries carry name, path, type, size and depth", sandbox(function(at, dir)
    tree(at)
    for entry in fs.walk(dir) do
      if entry.name == "y.txt" then
        test.eq({ entry.path, entry.type, entry.size, entry.depth }, { at("a/b/y.txt"), "file", 2, 3 })
      end
    end
  end))

  test("hidden = false, max_depth", sandbox(function(at, dir)
    tree(at)
    test.eq(walked(dir, { hidden = false }), {
      "a:dir:1", "a/b:dir:2", "a/b/y.txt:file:3", "a/x.txt:file:2", "c.txt:file:1", "link:link:1",
    })
    test.eq(walked(dir, { max_depth = 1 }), { ".hid:dir:1", "a:dir:1", "c.txt:file:1", "link:link:1" })
  end))

  test("entry:skip() does not descend", sandbox(function(at, dir)
    tree(at)
    test.eq(walked(dir, { hidden = false }, function(entry)
      if entry.name == "a" then entry:skip() end
    end), { "a:dir:1", "c.txt:file:1", "link:link:1" })
  end))

  test("follow descends into linked directories and reports cycles", sandbox(function(at, dir)
    tree(at)
    assert(fs.symlink("..", at("a/b/up")))
    test.eq(walked(dir, { follow = true, hidden = false }), {
      "a:dir:1", "a/b:dir:2", "a/b/up!loop", "a/b/y.txt:file:3", "a/x.txt:file:2", "c.txt:file:1",
      "link:dir:1", "link/b:dir:2", "link/b/up!loop", "link/b/y.txt:file:3", "link/x.txt:file:2",
    })
  end))

  test("an unreadable directory is an entry with its error; the walk goes on", sandbox(function(at, dir)
    if is_root() then
      return
    end
    tree(at)
    assert(fs.chmod(at("a/b"), "000"))
    local got = walked(dir, { hidden = false })
    assert(fs.chmod(at("a/b"), "700"))
    test.eq(got, { "a:dir:1", "a/b!permission", "a/x.txt:file:2", "c.txt:file:1", "link:link:1" })
  end))

  test("a missing directory is a single entry with its error", sandbox(function(at)
    local entries = {}
    for entry in fs.walk(at("no")) do
      entries[#entries + 1] = entry
    end
    test.eq(#entries, 1)
    test.eq({ entries[1].path, entries[1].code }, { at("no"), "not_found" })
    test.ok(entries[1].err:find("^fs%.walk: "), entries[1].err)
  end))
end)

test.describe("glob", function()
  test("*, ?, [...] within a directory, sorted", sandbox(function(at, dir)
    tree(at)
    assert(fs.write(at("d.lua"), ""))
    test.eq(fs.glob(dir .. "/*.txt"), { at("c.txt") })
    test.eq(fs.glob(dir .. "/?.*"), { at("c.txt"), at("d.lua") })
    test.eq(fs.glob(dir .. "/[cd].*"), { at("c.txt"), at("d.lua") })
    test.eq(fs.glob(dir .. "/*"), { at("a"), at("c.txt"), at("d.lua"), at("link") })
    test.eq(fs.glob(dir .. "/*/x.txt"), { at("a/x.txt"), at("link/x.txt") })
  end))

  test("** matches zero or more directories; at the end, everything below", sandbox(function(at, dir)
    tree(at)
    test.eq(fs.glob(dir .. "/**/*.txt"), { at("a/b/y.txt"), at("a/x.txt"), at("c.txt") })
    test.eq(fs.glob(dir .. "/a/**/y.txt"), { at("a/b/y.txt") })
    test.eq(fs.glob(dir .. "/a/**"), { at("a/b"), at("a/b/y.txt"), at("a/x.txt") })
    test.eq(fs.glob(dir .. "/**/**/*.txt"), { at("a/b/y.txt"), at("a/x.txt"), at("c.txt") })
  end))

  test("dot files only with a leading dot or hidden = true", sandbox(function(at, dir)
    tree(at)
    test.eq(fs.glob(dir .. "/.*"), { at(".hid") })
    test.eq(fs.glob(dir .. "/.hid/*"), { at(".hid/z") })
    test.eq(fs.glob(dir .. "/**/z"), {})
    test.eq(fs.glob(dir .. "/**/z", { hidden = true }), { at(".hid/z") })
  end))

  test("no match is an empty list; an invalid pattern is invalid", sandbox(function(at, dir)
    tree(at)
    test.eq(fs.glob(dir .. "/*.nope"), {})
    test.eq(fs.glob(dir .. "/missing/*"), {})
    test.eq(fs.glob(dir .. "/c.txt/*"), {})
    test.eq(fs.glob(dir .. "/c.txt"), { at("c.txt") })
    for _, bad in ipairs({ dir .. "/[ab", dir .. "/a**", "" }) do
      test.eq(select(3, fs.glob(bad)), "invalid", bad)
    end
  end))

  test("unreadable directories: an error, or skipped with ignore_errors", sandbox(function(at, dir)
    if is_root() then
      return
    end
    tree(at)
    assert(fs.chmod(at("a/b"), "000"))
    local strict = { fs.glob(dir .. "/**/*.txt") }
    local lenient = fs.glob(dir .. "/**/*.txt", { ignore_errors = true })
    assert(fs.chmod(at("a/b"), "700"))
    test.eq(strict[3], "permission")
    test.eq(lenient, { at("a/x.txt"), at("c.txt") })
  end))
end)

test.describe("moving and copying", function()
  test("rename replaces an existing file", sandbox(function(at)
    assert(fs.write(at("a"), "A"))
    assert(fs.write(at("b"), "B"))
    test.eq(fs.rename(at("a"), at("b")), true)
    test.eq({ fs.exists(at("a")), fs.read(at("b")) }, { false, "A" })
    test.eq(select(3, fs.rename(at("a"), at("c"))), "not_found")
  end))

  test("copy a file: contents and mode; to must not exist", sandbox(function(at)
    assert(fs.write(at("src"), "data", { mode = "600" }))
    test.eq(fs.copy(at("src"), at("dst")), true)
    test.eq(fs.read(at("dst")), "data")
    test.eq(fs.stat(at("dst")).mode, "600")
    test.eq(select(3, fs.copy(at("src"), at("dst"))), "exists")
    assert(fs.write(at("src"), "new"))
    test.eq(fs.copy(at("src"), at("dst"), { overwrite = true }), true)
    test.eq(fs.read(at("dst")), "new")
    test.eq(select(3, fs.copy(at("no"), at("x"))), "not_found")
  end))

  test("copy with preserve keeps modification times", sandbox(function(at)
    assert(fs.write(at("src"), "x"))
    assert(fs.touch(at("src"), { mtime = 1000000000.5 }))
    assert(fs.copy(at("src"), at("dst"), { preserve = true }))
    test.eq(fs.stat(at("dst")).mtime, 1000000000.5)
  end))

  test("copy a tree needs recursive; links stay links", sandbox(function(at)
    assert(fs.write(at("tree/a.txt"), "a", { parents = true }))
    assert(fs.write(at("tree/sub/b.txt"), "b", { parents = true }))
    assert(fs.symlink("a.txt", at("tree/link")))
    test.eq(select(3, fs.copy(at("tree"), at("copy"))), "is_dir")
    test.eq(fs.copy(at("tree"), at("copy"), { recursive = true }), true)
    test.eq(fs.read(at("copy/a.txt")), "a")
    test.eq(fs.read(at("copy/sub/b.txt")), "b")
    test.eq(fs.readlink(at("copy/link")), "a.txt")
    test.eq(select(3, fs.copy(at("tree"), at("copy"), { recursive = true })), "exists")
  end))

  test("copy a tree with preserve and overwrite", sandbox(function(at)
    assert(fs.write(at("tree/f"), "1", { parents = true, mode = "640" }))
    assert(fs.chmod(at("tree"), "750"))
    assert(fs.touch(at("tree"), { mtime = 1000000000 }))
    test.eq(fs.copy(at("tree"), at("copy"), { recursive = true, preserve = true }), true)
    test.eq({ fs.stat(at("copy")).mode, fs.stat(at("copy")).mtime }, { "750", 1000000000 })
    test.eq(fs.stat(at("copy/f")).mode, "640")
    assert(fs.write(at("tree/f"), "2"))
    assert(fs.write(at("tree/g"), "3"))
    test.eq(fs.copy(at("tree"), at("copy"), { recursive = true, overwrite = true }), true)
    test.eq({ fs.read(at("copy/f")), fs.read(at("copy/g")) }, { "2", "3" })
  end))

  test("copy a directory into itself is invalid", sandbox(function(at)
    assert(fs.mkdir(at("d")))
    test.eq(select(3, fs.copy(at("d"), at("d/inner"), { recursive = true })), "invalid")
    test.eq(select(3, fs.copy(at("d"), at("d"), { recursive = true })), "invalid")
  end))

  test("symlink, readlink, link", sandbox(function(at)
    assert(fs.write(at("f"), "x"))
    test.eq(fs.symlink("f", at("s")), true)
    test.eq(fs.readlink(at("s")), "f")
    test.eq(select(3, fs.readlink(at("f"))), "invalid")
    test.eq(select(3, fs.symlink("f", at("s"))), "exists")
    test.eq(fs.link(at("f"), at("h")), true)
    test.eq(fs.stat(at("h")).inode, fs.stat(at("f")).inode)
    test.eq(fs.stat(at("f")).links, 2)
  end))

  test("write to a dangling link fails with loop, it does not wait for the target to appear", sandbox(function(at)
    assert(fs.symlink(at("missing"), at("dangling")))
    local ok, message, code = fs.write(at("dangling"), "x")
    test.eq(ok, nil)
    test.eq(code, "loop", tostring(message))
    test.eq(fs.exists(at("missing")), false)
    -- append, and a link that does lead somewhere (followed, as ever)
    test.eq(select(3, fs.append(at("dangling"), "x")), "loop")
    assert(fs.write(at("real"), "old"))
    assert(fs.symlink(at("real"), at("live")))
    test.eq(fs.write(at("live"), "new"), true)
    test.eq(fs.read(at("real")), "new")
  end))

  test("chmod and touch", sandbox(function(at)
    assert(fs.write(at("f"), "keep"))
    test.eq(fs.chmod(at("f"), "600"), true)
    test.eq(fs.stat(at("f")).mode, "600")
    test.eq(select(3, fs.chmod(at("no"), "600")), "not_found")
    test.eq(fs.touch(at("f"), { mtime = 1000000000 }), true)
    test.eq(fs.stat(at("f")).mtime, 1000000000)
    test.eq(fs.read(at("f")), "keep")
    test.eq(fs.touch(at("new")), true)
    test.eq(fs.read(at("new")), "")
    test.ok(math.abs(fs.stat(at("new")).mtime - os.time()) < 5, "now")
  end))
end)

test.describe("paths on disk", function()
  test("absolute", function()
    local cwd = fs.absolute(".")
    local drive = env.os == "windows" and cwd:match("^%a:") or "" -- (a Windows path starts with its drive)
    test.eq(cwd:sub(#drive + 1, #drive + 1), "/")
    test.eq(fs.absolute("a/../b"), (cwd:sub(-1) == "/" and cwd or cwd .. "/") .. "b")
    test.eq(fs.absolute("/x/../y"), "/y")
  end)

  test("realpath resolves links and must exist", sandbox(function(at, dir)
    assert(fs.mkdir(at("real")))
    assert(fs.symlink("real", at("link")))
    local real = assert(fs.realpath(dir))
    test.eq(fs.realpath(at("link")), real .. "/real")
    test.eq(fs.realpath(at("link/../real")), real .. "/real")
    test.eq(select(3, fs.realpath(at("no"))), "not_found")
  end))

  test("temp_file and temp_dir", sandbox(function(at, dir)
    local file = assert(fs.temp_file({ dir = dir, prefix = "pre-", suffix = ".txt" }))
    test.ok(file:find("^" .. dir:gsub("%p", "%%%0") .. "/pre%-[%w]+%.txt$"), file)
    test.eq({ fs.read(file), fs.stat(file).mode }, { "", "600" })
    local sub = assert(fs.temp_dir({ dir = dir, prefix = "d-", suffix = ".tmp" }))
    test.ok(sub:find("/d%-[%w]+%.tmp$"), sub)
    test.eq({ fs.stat(sub).type, fs.stat(sub).mode }, { "dir", "700" })
    test.ok(fs.temp_dir({ dir = dir }) ~= fs.temp_dir({ dir = dir }), "unique")
    test.eq(select(3, fs.temp_file({ dir = at("no") })), "not_found")
  end))
end)

-- fs.watch, with every backend: the same changes must give the same events.
-- ("native" is the system's own: inotify on Linux, ReadDirectoryChangesW on Windows, where the backend is named
-- `notify`; macOS has none and polls)
local NATIVE = env.os == "linux" and "inotify" or "notify"
local WATCH_BACKENDS = {
  { name = "poll", backend = "poll", opts = { poll = 0.02 } },
  { name = "native", backend = NATIVE, opts = {} },
}

-- The next batch of events, as "kind path-relative-to-dir" strings.
local function next_batch(watcher, dir, timeout)
  local events = assert(watcher:wait(timeout or 5))
  local out = {}
  for _, event in ipairs(events) do
    out[#out + 1] = event.kind .. " " .. (event.path:sub(1, #dir + 1) == dir .. "/"
      and event.path:sub(#dir + 2) or event.path)
  end
  return out
end

for _, backend in ipairs(WATCH_BACKENDS) do
  local function watch(paths, extra)
    local opts = {}
    for k, v in pairs(backend.opts) do opts[k] = v end
    for k, v in pairs(extra or {}) do opts[k] = v end
    return assert(fs.watch(paths, opts))
  end

  test.describe("watch (" .. backend.name .. ")", function()
    test("the backend", sandbox(function(at, dir)
      local w = watch(dir)
      test.eq(w.backend, backend.backend)
      w:close()
    end))

    test("a file: modify, remove, create (watched before it exists)", sandbox(function(at, dir)
      assert(fs.write(at("f.txt"), "1"))
      local w = watch(at("f.txt"))
      assert(fs.write(at("f.txt"), "22"))
      test.eq(next_batch(w, dir), { "modify f.txt" })
      assert(fs.remove(at("f.txt")))
      test.eq(next_batch(w, dir), { "remove f.txt" })
      assert(fs.write(at("f.txt"), "333"))
      test.eq(next_batch(w, dir), { "create f.txt" })
      w:close()
    end))

    test("only the watched file, not its neighbours", sandbox(function(at, dir)
      assert(fs.write(at("f.txt"), "1"))
      local w = watch(at("f.txt"))
      assert(fs.write(at("other.txt"), "x"))
      test.eq(w:wait(0.3), {})
      w:close()
    end))

    test("an atomic save is one modify", sandbox(function(at, dir)
      assert(fs.write(at("f.txt"), "old"))
      local w = watch(at("f.txt"))
      assert(fs.write(at(".f.txt.tmp"), "new contents"))
      assert(fs.rename(at(".f.txt.tmp"), at("f.txt")))
      test.eq(next_batch(w, dir), { "modify f.txt" })
      w:close()
    end))

    test("remove and create in one batch is a modify; a burst is one event", sandbox(function(at, dir)
      assert(fs.write(at("f.txt"), "1"))
      local w = watch(at("f.txt"))
      assert(fs.remove(at("f.txt")))
      assert(fs.write(at("f.txt"), "2"))
      test.eq(next_batch(w, dir), { "modify f.txt" })
      for i = 1, 20 do
        assert(fs.append(at("f.txt"), tostring(i)))
      end
      test.eq(next_batch(w, dir), { "modify f.txt" })
      w:close()
    end))

    test("a directory: its entries, sorted; a subdirectory is never modified", sandbox(function(at, dir)
      assert(fs.write(at("b.txt"), "b"))
      assert(fs.write(at("c.txt"), "c"))
      assert(fs.mkdir(at("sub")))
      local w = watch(dir)
      assert(fs.write(at("a.txt"), "a"))
      assert(fs.write(at("b.txt"), "bb"))
      assert(fs.remove(at("c.txt")))
      assert(fs.write(at("sub/inner.txt"), "not watched: not recursive"))
      test.eq(next_batch(w, dir), { "create a.txt", "modify b.txt", "remove c.txt" })
      w:close()
    end))

    test("recursive: new subdirectories and what is created in them", sandbox(function(at, dir)
      local w = watch(dir, { recursive = true })
      assert(fs.mkdir(at("new/deeper"), { parents = true }))
      assert(fs.write(at("new/deeper/file.txt"), "x"))
      test.eq(next_batch(w, dir), { "create new", "create new/deeper", "create new/deeper/file.txt" })
      assert(fs.write(at("new/deeper/file.txt"), "xy"))
      test.eq(next_batch(w, dir), { "modify new/deeper/file.txt" })
      w:close()
    end))

    test("a removed directory reports its entries and is no longer watched", sandbox(function(at, dir)
      assert(fs.write(at("d/x.txt"), "x", { parents = true }))
      local w = watch(at("d"))
      assert(fs.remove(at("d"), { recursive = true }))
      test.eq(next_batch(w, dir), { "remove d", "remove d/x.txt" })
      assert(fs.write(at("d/y.txt"), "y", { parents = true }))
      test.eq(w:wait(0.3), {})
      w:close()
    end))

    test("add, remove; wait with a timeout and nothing changed", sandbox(function(at, dir)
      assert(fs.write(at("a.txt"), "a"))
      assert(fs.write(at("b.txt"), "b"))
      local w = watch()
      test.eq(w:add(at("a.txt")), true)
      test.eq(w:add(at("b.txt")), true)
      test.eq(w:remove(at("b.txt")), true)
      test.eq(w:remove(at("never-added")), true)
      test.eq(w:wait(0.2), {})
      assert(fs.write(at("b.txt"), "bb"))
      assert(fs.write(at("a.txt"), "aa"))
      test.eq(next_batch(w, dir), { "modify a.txt" })
      test.eq(w:close(), true)
      test.eq(w:close(), true)
      test.raises(function() w:wait(0.1) end, "closed watcher")
    end))

    test("a change before add or remove is not lost", sandbox(function(at, dir)
      assert(fs.write(at("a.txt"), "a"))
      assert(fs.write(at("b.txt"), "b"))
      local w = watch(dir)
      assert(fs.remove(at("a.txt"))) -- happens before the next wait...
      assert(w:add(at("b.txt"))) -- ...and an add must not hide it
      assert(w:remove(at("never-added")))
      test.eq(next_batch(w, dir), { "remove a.txt" })
      w:close()
    end))

    test("events() yields one event at a time", sandbox(function(at, dir)
      local w = watch(dir)
      assert(fs.write(at("a.txt"), "a"))
      assert(fs.write(at("b.txt"), "b"))
      local next_event = w:events()
      local first, second = next_event(), next_event()
      test.eq({ first.kind, first.path, second.kind, second.path }, { "create", at("a.txt"), "create", at("b.txt") })
      w:close()
    end))

    test("errors: a missing directory; bad arguments", sandbox(function(at)
      test.eq(select(3, fs.watch(at("missing/f.txt"), backend.opts)), "not_found")
      local w = watch()
      test.eq(select(3, w:add(at("missing/dir"))), "not_found")
      test.raises(function() w:add(42) end, "bad argument #1 to 'add'")
      test.raises(function() fs.watch(nil, { colour = 1 }) end, 'unknown option "colour"')
      w:close()
    end))
  end)
end

test("std.fs alias", function()
  test.ok(require("std.fs") == fs)
end)

test.describe("named pipes", function()
  test("mkfifo makes a pipe, fifo opens it and never blocks", sandbox(function(at)
    test.eq(fs.mkfifo(at("p")), true)
    test.eq(fs.stat(at("p")).type, "fifo")
    test.eq(fs.stat(at("p")).mode, "600")
    local pipe = assert(fs.fifo(at("p")))
    test.eq(pipe:read(16), "")
    test.eq(pipe:write("hello"), 5)
    test.eq(pipe:write(""), 0)
    test.eq(pipe:read(2), "he")
    test.eq(pipe:read(16), "llo")
    test.eq(type(pipe:fd()), "number")
    test.eq(pipe:close(), true)
    test.eq(pipe:close(), true)
    test.raises(function() pipe:read(1) end, "closed fifo")
  end))

  test("a full pipe takes nothing more, and the other end sees what was written", sandbox(function(at)
    assert(fs.mkfifo(at("p"), "640"))
    test.eq(fs.stat(at("p")).mode, "640")
    local writer, reader = assert(fs.fifo(at("p"))), assert(fs.fifo(at("p")))
    local total = 0
    while true do
      local n = assert(writer:write(("x"):rep(65536)))
      if n == 0 then break end
      total = total + n
    end
    test.ok(total >= 4096, "the pipe filled")
    local got = 0
    while true do
      local chunk = assert(reader:read(65536))
      if chunk == "" then break end
      got = got + #chunk
    end
    test.eq(got, total)
    writer:close()
    reader:close()
  end))

  test("errors", sandbox(function(at)
    assert(fs.write(at("plain"), ""))
    test.eq(select(3, fs.mkfifo(at("plain"))), "exists")
    test.eq(select(3, fs.mkfifo(at("missing/p"))), "not_found")
    test.eq(select(3, fs.fifo(at("missing"))), "not_found")
    test.eq(select(3, fs.fifo(at("plain"))), "invalid")
    test.raises(function() fs.mkfifo(1) end, "bad argument #1 to 'mkfifo'")
    test.raises(function() fs.mkfifo(at("q"), "99") end, "invalid mode")
  end))
end)
