-- luna test --watch (docs/specs/test-watch.md).
local drive = require("drive")
local test = require("@std.test")

-- A project with two modules and a test file for each.
local PROJECT = {
    ["Luna.toml"] = '[package]\nname = "w"\nversion = "0.1.0"\n',
    ["src/a.lua"] = 'return {value = 1}\n',
    ["src/b.lua"] = 'return {value = 1}\n',
    ["src/other.lua"] = 'return {}\n',
    ["tests/a_test.lua"] = 'local test = require("@std.test")\n'
        .. 'test("a", function() test.eq(require("a").value, 1) end)\n',
    ["tests/b_test.lua"] = 'local test = require("@std.test")\n'
        .. 'test("b", function() test.eq(require("b").value, 1) end)\n',
}

local function with_session(fn)
    drive.project(PROJECT, function(dir, write)
        local session = drive.start({"test", "--watch"}, dir)
        local ok, err = pcall(fn, session, write, dir)
        session:close()
        if not ok then
            error(err, 0)
        end
    end)
end

test("the first run is everything, then only the affected test files", function()
    with_session(function(session, write)
        session:expect("2 test(s) in 2 file(s): 2 passed, 0 failed")
        session:expect("── watching ")
        write("src/a.lua", 'return {value = 1, more = true}\n')
        local run = session:expect("1 test(s) in 1 file(s): 1 passed, 0 failed")
        test.ok(run:find("src/a.lua changed: 1 test file", 1, true), run)
        test.ok(run:find("tests/a_test.lua (", 1, true) and not run:find("tests/b_test.lua (", 1, true), run)
    end)
end)

test("a changed test file runs itself; a new one runs; a removed one is dropped", function()
    with_session(function(session, write, dir)
        session:expect("── watching ")
        write("tests/b_test.lua", 'local test = require("@std.test")\n'
            .. 'test("b again", function() test.eq(require("b").value, 1) end)\n')
        local run = session:expect("1 passed, 0 failed")
        test.ok(run:find("tests/b_test.lua changed: 1 test file", 1, true) and run:find("✓ b again", 1, true), run)
        write("tests/c_test.lua", 'local test = require("@std.test")\ntest("c", function() end)\n')
        run = session:expect("1 passed, 0 failed")
        test.ok(run:find("tests/c_test.lua created: 1 test file", 1, true) and run:find("✓ c", 1, true), run)
        assert(require("@std.fs").remove(dir .. "/tests/c_test.lua"))
        session:expect("tests/c_test.lua removed: nothing to run")
    end)
end)

test("a change nothing depends on runs nothing", function()
    with_session(function(session, write)
        session:expect("── watching ")
        write("src/other.lua", 'return {changed = true}\n')
        session:expect("src/other.lua changed: nothing to run")
    end)
end)

test("Luna.toml re-runs everything", function()
    with_session(function(session, write)
        session:expect("── watching ")
        write("Luna.toml", '[package]\nname = "w"\nversion = "0.2.0"\n')
        local run = session:expect("2 test(s) in 2 file(s)")
        test.ok(run:find("Luna.toml changed: 2 test files", 1, true), run)
    end)
end)

test("a failing run keeps watching", function()
    with_session(function(session, write)
        session:expect("── watching ")
        write("src/a.lua", 'return {value = 2}\n')
        session:expect("1 test(s) in 1 file(s): 0 passed, 1 failed")
        session:expect("── watching ")
        write("src/a.lua", 'return {value = 1}\n')
        session:expect("1 test(s) in 1 file(s): 1 passed, 0 failed")
    end)
end)

test("Ctrl-C ends it", function()
    with_session(function(session)
        session:expect("── watching ")
        test.eq(session:interrupt().signal, "INT")
    end)
end)
