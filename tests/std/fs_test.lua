-- @std.fs (docs/specs/std-fs.md). Runs with `luna test` and as a built
-- binary (tests/std/binaries.sh), so it only uses @std and the Lua stdlib.
local fs = require("@std.fs")
local test = require("@std.test")

-- A fresh directory per test and everything created in it, removed at the
-- end of the test (in reverse order, so directories are empty by then).
local function sandbox(fn)
    return function()
        local dir = os.tmpname()
        os.remove(dir)
        local created = {dir}
        local function at(name)
            local path = dir .. "/" .. name
            created[#created + 1] = path
            return path
        end
        local ok, err = pcall(fn, at, dir)
        for i = #created, 1, -1 do
            os.remove(created[i])
        end
        if not ok then
            error(err, 0)
        end
    end
end

test.describe("read, write, append", function()
    test("round trip of binary data", sandbox(function(at, dir)
        assert(fs.write(dir .. "/.keep", "", {parents = true}))
        at(".keep")
        local data = "a\0b\r\n\255" .. ("x"):rep(1024 * 1024)
        test.eq(fs.write(at("data.bin"), data), true)
        test.ok(fs.read(at("data.bin")) == data, "same bytes back")
    end))

    test("an empty file reads as an empty string", sandbox(function(at)
        test.eq(fs.write(at("empty"), "", {parents = true}), true)
        test.eq(fs.read(at("empty")), "")
    end))

    test("write truncates, append adds and creates", sandbox(function(at)
        assert(fs.write(at("f"), "long contents", {parents = true}))
        assert(fs.write(at("f"), "short"))
        test.eq(fs.read(at("f")), "short")
        test.eq(fs.append(at("f"), "+more"), true)
        test.eq(fs.read(at("f")), "short+more")
        test.eq(fs.append(at("new"), "first"), true)
        test.eq(fs.read(at("new")), "first")
    end))

    test("parents creates the missing directories", sandbox(function(at)
        at("a")
        at("a/b")
        test.eq(fs.write(at("a/b/c.txt"), "deep", {parents = true}), true)
        test.eq(fs.read(at("a/b/c.txt")), "deep")
        test.eq(fs.append(at("a/b/d.txt"), "too", {parents = true}), true)
    end))

    test("atomic replaces the contents", sandbox(function(at)
        assert(fs.write(at("config"), "old", {parents = true}))
        test.eq(fs.write(at("config"), "new", {atomic = true}), true)
        test.eq(fs.read(at("config")), "new")
        test.eq(fs.write(at("fresh"), "created", {atomic = true}), true)
        test.eq(fs.read(at("fresh")), "created")
    end))
end)

test.describe("errors carry their code", function()
    test("a missing file is not_found", sandbox(function(at)
        local path = at("nope.txt")
        test.eq({fs.read(path)}, {nil, "fs.read: " .. path .. ": no such file or directory", "not_found"})
        test.eq(select(3, fs.write(at("missing/dir/x"), "")), "not_found")
        test.eq(select(3, fs.write(at("missing/dir/y"), "", {atomic = true})), "not_found")
    end))

    test("a directory where a file is expected is is_dir", sandbox(function(at, dir)
        assert(fs.write(at("f"), "", {parents = true}))
        test.eq(select(3, fs.read(dir)), "is_dir")
        test.eq(select(3, fs.write(dir, "x")), "is_dir")
        test.eq(select(3, fs.append(dir, "x")), "is_dir")
    end))

    test("a file where a directory is expected is not_dir", sandbox(function(at)
        assert(fs.write(at("file"), "", {parents = true}))
        test.eq(select(3, fs.read(at("file") .. "/x")), "not_dir")
        test.eq(select(3, fs.write(at("file") .. "/x", "", {parents = true})), "not_dir")
    end))

    test("no permission is permission", function()
        local path = "/luna-fs-test-" .. tostring(os.time())
        if fs.write(path, "") then
            os.remove(path) -- running as root: nothing to check
            return
        end
        test.eq(select(3, fs.write(path, "")), "permission")
    end)
end)

test.describe("programming errors raise", function()
    test("bad arguments and options", function()
        test.raises(function() fs.read(nil) end, "bad argument #1")
        test.raises(function() fs.write("x", nil) end, "bad argument #2")
        test.raises(function() fs.write("x", "", {colour = true}) end, "unknown option \"colour\"")
        test.raises(function() fs.write("x", "", {mode = "999"}) end, "invalid mode")
        test.raises(function() fs.append("x", "", {atomic = true}) end, "unknown option \"atomic\"")
    end)
end)

test("std.fs alias", function()
    test.ok(require("std.fs") == fs)
end)
