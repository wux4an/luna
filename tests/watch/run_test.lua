-- luna run --watch (internals/specs/run-watch.md).
local fs = require("@std.fs")
local test = require("@std.test")
local drive = require("drive")

local function with_session(files, args, fn)
  drive.project(files, function(dir, write)
    local session = drive.start(args, dir)
    local ok, err = pcall(fn, session, write, dir)
    session:close()
    if not ok then
      error(err, 0)
    end
  end)
end

local GREET = {
  ["main.lua"] = 'print(require("greet").message)\n',
  ["greet.lua"] = 'return {message = "hello 1"}\n',
  ["notes.txt"] = "not loaded\n",
}

test("a change to a loaded module restarts; other files do not", function()
  with_session(GREET, { "run", "--watch", "main.lua" }, function(session, write)
    session:expect("hello 1")
    session:expect("exited with code 0 · watching 2 files")
    write("notes.txt", "changed, but nobody loads it\n")
    session:expect_none("restarting")
    write("greet.lua", 'return {message = "hello 2"}\n')
    session:expect("restarting: greet.lua changed")
    session:expect("hello 2")
  end)
end)

test("an atomic save restarts once", function()
  with_session(GREET, { "run", "--watch", "main.lua" }, function(session, write, dir)
    session:expect("exited with code 0")
    write(".greet.lua.tmp", 'return {message = "saved atomically"}\n')
    assert(fs.rename(dir .. "/.greet.lua.tmp", dir .. "/greet.lua"))
    session:expect("restarting: greet.lua changed")
    session:expect("saved atomically")
    session:expect_none("restarting")
  end)
end)

local SERVER = {
  ["server.lua"] = [[
        local version = require("version")
        print("up " .. version .. " " .. require("@std.env").pid())
        io.stdout:flush()
        while true do require("@std.time").sleep(0.05) end
    ]],
  ["version.lua"] = 'return "v1"\n',
}

test("a server is stopped and restarted; the old one is gone", function()
  with_session(SERVER, { "run", "--watch", "server.lua" }, function(session, write)
    session:expect("up v1 ")
    local first = tonumber(session:expect("\n"):match("^(%d+)"))
    write("version.lua", 'return "v2"\n')
    session:expect("restarting: version.lua changed")
    session:expect("up v2")
    test.ok(drive.gone(first), "the previous server is gone")
  end)
end)

test("a module required late is watched once loaded", function()
  with_session({
    ["main.lua"] = [[
            print("ready") io.stdout:flush()
            require("@std.time").sleep(0.3)
            print(require("late").value) io.stdout:flush()
            while true do require("@std.time").sleep(0.05) end
        ]],
    ["late.lua"] = 'return {value = "late 1"}\n',
  }, { "run", "--watch", "main.lua" }, function(session, write)
    session:expect("late 1")
    write("late.lua", 'return {value = "late 2"}\n') -- right away: before or after it is watched
    session:expect("restarting: late.lua changed")
    session:expect("late 2")
  end)
end)

test("a syntax error at the first start is fixed by saving", function()
  with_session({ ["main.lua"] = 'print("broken"\n' }, { "run", "--watch", "main.lua" }, function(session, write)
    session:expect("exited with code 1")
    write("main.lua", 'print("fixed")\n')
    session:expect("restarting: main.lua changed")
    session:expect("fixed")
  end)
end)

test("arguments after the file reach the program; --clear clears the screen", function()
  with_session({ ["main.lua"] = "print(arg[1], arg[2])\n" }, { "run", "--watch", "--clear", "main.lua", "a", "b" },
    function(session)
      session:expect("\27[2J")
      session:expect("a\tb")
    end)
end)

test("project mode: the entry of Luna.toml", function()
  drive.project({}, function(dir)
    local init = assert(require("@std.process").run({ drive.LUNA, "init", "app" }, { cwd = dir }))
    test.ok(init.ok, init.stderr)
    local session = drive.start({ "run", "--watch", "--", "Luna" }, dir .. "/app")
    local ok, err = pcall(function()
      session:expect("Hello, Luna!")
      assert(fs.write(dir .. "/app/src/greet.lua", 'return {hello = function(n) return "Hi, " .. n end}\n'))
      session:expect("restarting: src/greet.lua changed")
      session:expect("Hi, Luna")
    end)
    session:close()
    if not ok then
      error(err, 0)
    end
  end)
end)

test("Ctrl-C ends the watcher and the program", function()
  with_session(SERVER, { "run", "--watch", "server.lua" }, function(session)
    session:expect("up v1 ")
    local pid = tonumber(session:expect("\n"):match("^(%d+)"))
    local result = session:interrupt()
    test.eq(result.signal, "INT")
    test.ok(drive.gone(pid), "the program is gone")
  end)
end)

test("--clear without --watch is an error", function()
  drive.project({ ["main.lua"] = "" }, function(dir)
    local r = assert(require("@std.process").run({ drive.LUNA, "run", "--clear", "main.lua" }, { cwd = dir }))
    test.eq(r.ok, false)
    test.ok(r.stderr:find("--clear needs --watch", 1, true), r.stderr)
  end)
end)

-- build.lua (internals/specs/build-script.md) --------------------------------------------

local BUILD = {
  ["Luna.toml"] = '[package]\nname = "w"\nversion = "0.1.0"\n',
  ["build.lua"] = 'local build = require("@std.build")\nlocal fs = require("@std.fs")\n'
    .. 'build.module("version", ("return %q"):format(fs.read("version.txt")))\n',
  ["version.txt"] = "v1",
  ["data/keep.md"] = "not a match",
  ["src/main.lua"] = 'print("main", require("version"))\n',
}

test("build.lua and what it read restart `luna run --watch`", function()
  local cache = assert(fs.temp_dir({ prefix = "luna-watch-cache-" }))
  drive.project(BUILD, function(dir, write)
    local session = drive.start({ "run", "--watch" }, dir, { LUNA_CACHE_DIR = cache })
    local ok, err = pcall(function()
      session:expect("main\tv1")
      write("version.txt", "v2")
      session:expect("restarting: version.txt changed")
      session:expect("main\tv2")
      write("build.lua", BUILD["build.lua"] .. 'build.module("other", "return 1")\n')
      session:expect("restarting: build.lua changed")
      session:expect("main\tv2")
      -- a pattern: a new file that matches it
      write("build.lua", 'local build = require("@std.build")\nlocal fs = require("@std.fs")\n'
        .. 'build.module("version", ("return %q"):format(#fs.glob("data/*.txt")))\n')
      session:expect("main\t0")
      session:expect("watching 5 files")
      write("data/a.txt", "x")
      session:expect("main\t1")
    end)
    session:close()
    if not ok then error(err, 0) end
  end)
  fs.remove(cache, { recursive = true })
end)
