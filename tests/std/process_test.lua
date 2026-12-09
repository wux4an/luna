-- binaries.sh: skip-on macos (the tests start luna, which a macOS binary test has not: quick-macos runs this file with `luna test`)
-- @std.process (internals/specs/std-process.md). The child programs are luna
-- itself running small scripts (`luna run`), so nothing comes from the
-- host: under `luna test` luna is env.executable(); a built binary gets it
-- in $LUNA (tests/std/binaries.sh).
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")
local time = require("@std.time")

local LUNA = os.getenv("LUNA") or assert(env.executable())

-- A fresh directory per test (removed at the end) and a helper that writes
-- a script into it and returns the command that runs it.
local function sandbox(fn)
  return function()
    local dir = assert(fs.temp_dir({ prefix = "luna-process-test-" }))
    local function script(name, source)
      local path = dir .. "/" .. name
      assert(fs.write(path, source))
      return function(...)
        return { LUNA, "run", path, ... }
      end
    end
    local ok, err = pcall(fn, script, dir)
    fs.remove(dir, { recursive = true })
    if not ok then
      error(err, 0)
    end
  end
end

local function alive(pid)
  return process.kill(pid, 0) == true
end

test.describe("run", function()
  test("arguments arrive exactly as given (no shell)", sandbox(function(script)
    local echo = script("echo.lua", 'for i = 1, #arg do io.write("[", arg[i], "]\\n") end')
    local args = { "a b", "'single'", '"double"', "$HOME", "", "*", "a\\b", "ü" }
    local r = assert(process.run(echo(unpack(args))))
    local want = {}
    for _, a in ipairs(args) do
      want[#want + 1] = "[" .. a .. "]\n"
    end
    test.eq(r.stdout, table.concat(want))
  end))

  test("the result: exit code, ok, streams, duration, pid", sandbox(function(script)
    local exit = script("exit.lua", 'io.write("out") io.stderr:write("err") os.exit(tonumber(arg[1]))')
    local r = assert(process.run(exit("3")))
    test.eq({ r.ok, r.code, r.signal, r.timed_out, r.stdout, r.stderr }, { false, 3, nil, false, "out", "err" })
    test.ok(r.duration >= 0 and r.pid > 0, "duration and pid")
    r = assert(process.run(exit("0")))
    test.eq({ r.ok, r.code }, { true, 0 })
  end))

  test("the result: the CPU time a program used, which a wait does not spend", sandbox(function(script)
    local busy = assert(process.run(script("busy.lua", "local at = os.clock() while os.clock() - at < 0.4 do end")()))
    local asleep = assert(process.run(script("asleep.lua", 'require("@std.time").sleep(0.4)')()))
    local message = ("a spinning program used %.3f s, a sleeping one %.3f s"):format(busy.cpu, asleep.cpu)
    test.ok(busy.cpu >= 0.3 and asleep.duration >= 0.3, message)
    test.ok(busy.cpu - asleep.cpu > 0.2, message)
  end))

  test("a program killed by a signal", sandbox(function(script)
    local suicide = script("kill.lua", [[
            local env = require("@std.env")
            require("@std.process").kill(env.pid(), "KILL")
        ]])
    local r = assert(process.run(suicide()))
    test.eq({ r.ok, r.code, r.signal, r.signal_number }, { false, nil, "KILL", 9 })
  end))

  test("10 MB through stdin and back through stdout and stderr (no deadlock)", sandbox(function(script)
    local cat = script("cat.lua", [[
            local data = io.read("*a")
            io.stdout:write(data)
            io.stderr:write(data)
        ]])
    local data = ("0123456789abcdef"):rep(10 * 1024 * 1024 / 16)
    local r = assert(process.run(cat(), { stdin = data }))
    test.ok(r.ok, r.stderr:sub(1, 200))
    test.ok(r.stdout == data, "stdout: " .. #r.stdout .. " bytes")
    test.ok(r.stderr == data, "stderr: " .. #r.stderr .. " bytes")
  end))

  test("stdin is empty by default; inherit and null outputs are not captured", sandbox(function(script)
    local read = script("read.lua", 'io.write("<", io.read("*a"), ">")')
    test.eq(assert(process.run(read())).stdout, "<>")
    test.eq(assert(process.run(read(), { stdout = "null" })).stdout, "")
  end))

  test("stderr merged into stdout", sandbox(function(script)
    local both = script("both.lua", 'io.stdout:write("a") io.stdout:flush() io.stderr:write("b")')
    local r = assert(process.run(both(), { stderr = "stdout" }))
    test.eq({ r.stdout, r.stderr }, { "ab", "" })
  end))

  test("cwd", sandbox(function(script, dir)
    local pwd = script("pwd.lua", 'io.write(require("@std.env").cwd())')
    test.eq(assert(process.run(pwd(), { cwd = dir })).stdout, fs.realpath(dir))
    test.eq(select(3, process.run(pwd(), { cwd = dir .. "/missing" })), "not_found")
  end))

  test("env merges over the current environment; false removes; clear_env", sandbox(function(script)
    local show = script("show.lua", 'io.write(tostring(os.getenv("LUNA_A")), ",", tostring(os.getenv("LUNA_P")))')
    assert(env.set("LUNA_P", "parent"))
    test.eq(assert(process.run(show())).stdout, "nil,parent")
    test.eq(assert(process.run(show(), { env = { LUNA_A = "1" } })).stdout, "1,parent")
    test.eq(assert(process.run(show(), { env = { LUNA_A = "1", LUNA_P = false } })).stdout, "1,nil")
    test.eq(assert(process.run(show(), { clear_env = true, env = { LUNA_A = "2" } })).stdout, "2,nil")
    assert(env.unset("LUNA_P"))
  end))
end)

test.describe("programs and PATH", function()
  test("PATH lookup and which", sandbox(function(_, dir)
    assert(fs.symlink(LUNA, dir .. "/mytool"))
    assert(fs.write(dir .. "/plain", ""))
    local r = assert(process.run({ "mytool", "--version" }, { env = { PATH = dir } }))
    test.ok(r.ok and r.stdout:find("^luna "), r.stdout .. r.stderr)
    local saved = os.getenv("PATH")
    assert(env.set("PATH", "/nonexistent:" .. dir))
    local found = process.which("mytool")
    local missing = { process.which("plain") }
    if saved then env.set("PATH", saved) else env.unset("PATH") end
    test.eq(found, dir .. "/mytool")
    test.eq(missing[3], "not_found")
  end))

  test("a missing program is not_found; a file that is not executable, permission", sandbox(function(_, dir)
    local value, err, code = process.run({ "luna-no-such-program" }, { env = { PATH = dir } })
    test.eq({ value, code }, { nil, "not_found" })
    test.ok(err:find("^process%.run: luna%-no%-such%-program: "), err)
    assert(fs.write(dir .. "/plain", "", { mode = "644" }))
    test.eq(select(3, process.run({ dir .. "/plain" })), "permission")
    test.eq(select(3, process.run({ dir .. "/missing" })), "not_found")
  end))

  test("an empty command or a NUL in an argument is invalid", function()
    test.eq(select(3, process.run({})), "invalid")
    test.eq(select(3, process.run({ LUNA, "a\0b" })), "invalid")
  end)
end)

test.describe("output", function()
  test("stdout when it exits with 0", sandbox(function(script)
    local hello = script("hello.lua", 'print("hello")')
    test.eq(process.output(hello()), "hello\n")
  end))

  test("a failure is exit, with the first lines of stderr", sandbox(function(script)
    local fail = script("fail.lua", 'io.stderr:write("bad thing\\nmore detail\\n") os.exit(2)')
    local value, err, code = process.output(fail())
    test.eq({ value, code }, { nil, "exit" })
    test.ok(err:find("exited with code 2", 1, true) and err:find("bad thing", 1, true), err)
  end))

  test("a timeout is timeout", sandbox(function(script)
    local slow = script("slow.lua", 'require("@std.time").sleep(5)')
    test.eq(select(3, process.output(slow(), { timeout = 0.2 })), "timeout")
  end))
end)

test.describe("timeouts", function()
  test("stop the program and everything it started", sandbox(function(script, dir)
    script("sleeper.lua", [[
            require("@std.fs").write(arg[1], tostring(require("@std.env").pid()))
            require("@std.time").sleep(30)
        ]])
    local parent = script("parent.lua", [[
            local process = require("@std.process")
            -- Kept in a local: a collected handle stops its program.
            local child = assert(process.spawn({arg[1], "run", arg[2], arg[3]}, {stdout = "null", stderr = "null"}))
            require("@std.time").sleep(30)
            print(child.pid)
        ]])
    local pidfile = dir .. "/grandchild.pid"
    local started = time.monotonic()
    local r = assert(process.run(parent(LUNA, dir .. "/sleeper.lua", pidfile), { timeout = 0.5, grace = 0.2 }))
    local took = time.monotonic() - started
    test.eq({ r.ok, r.timed_out, r.signal }, { false, true, "TERM" })
    test.ok(took < 3, "stopped in time: " .. took)
    local grandchild = tonumber(fs.read(pidfile))
    test.ok(grandchild, "the grandchild started")
    time.sleep(0.1)
    test.eq(alive(grandchild), false)
  end))

  test("grace: KILL after TERM is ignored", sandbox(function(_, dir)
    assert(fs.write(dir .. "/stubborn.c", [[
            #include <signal.h>
            #include <unistd.h>
            int main(void) { signal(SIGTERM, SIG_IGN); for (;;) pause(); }
        ]]))
    local cc = assert(process.run({ LUNA, "cc", dir .. "/stubborn.c", "-o", dir .. "/stubborn" }))
    test.ok(cc.ok, cc.stderr)
    local started = time.monotonic()
    local r = assert(process.run({ dir .. "/stubborn" }, { timeout = 0.2, grace = 0.3 }))
    local took = time.monotonic() - started
    test.eq({ r.timed_out, r.signal }, { true, "KILL" })
    test.ok(took >= 0.5 and took < 3, "TERM, grace, then KILL: " .. took)
  end))
end)

-- Waits until a child wrote its pid to `path`, for up to 5 s. The file
-- exists before its content is written: wait for a whole number.
local function wait_for(path)
  local deadline = time.monotonic() + 5
  while true do
    local pid = tonumber(fs.read(path) or "")
    if pid then
      return pid
    end
    if time.monotonic() > deadline then
      error("timed out waiting for " .. path, 2)
    end
    time.sleep(0.01)
  end
end

-- Waits until the process `pid` is gone, for up to 5 s.
local function gone(pid)
  local deadline = time.monotonic() + 5
  while alive(pid) and time.monotonic() < deadline do
    time.sleep(0.01)
  end
  return not alive(pid)
end

test.describe("spawn", function()
  test("write, close_stdin, lines, wait", sandbox(function(script)
    local sort = script("sort.lua", [[
            local lines = {}
            for line in io.lines() do lines[#lines + 1] = line end
            table.sort(lines)
            print(table.concat(lines, "\n"))
        ]])
    local child = assert(process.spawn(sort(), { stdin = "pipe", stdout = "pipe" }))
    test.eq(type(child.pid), "number")
    test.eq(child:write("pear\napple\n"), true)
    test.eq(child:write("fig\n"), true)
    test.eq(child:close_stdin(), true)
    local got = {}
    for line in child:lines() do
      got[#got + 1] = line
    end
    test.eq(got, { "apple", "fig", "pear" })
    local r = assert(child:wait())
    test.eq({ r.ok, r.code, r.stdout }, { true, 0, "" })
  end))

  test("read: what is available, then nil at the end", sandbox(function(script)
    local hello = script("hello.lua", 'io.write("hello world")')
    local child = assert(process.spawn(hello(), { stdout = "pipe" }))
    local data = ""
    while true do
      local chunk = child:read(4)
      if not chunk then break end
      test.ok(#chunk >= 1 and #chunk <= 4, chunk)
      data = data .. chunk
    end
    test.eq(data, "hello world")
    assert(child:wait())
  end))

  test("read with a timeout: what arrived, or timeout", sandbox(function(script)
    local slow = script("slow.lua", [[
            io.write("first") io.flush()
            require("@std.time").sleep(0.5)
            io.write("second")
        ]])
    local child = assert(process.spawn(slow(), { stdout = "pipe" }))
    test.eq(child:read(nil, 5), "first")
    local value, err, code = child:read(nil, 0.05)
    test.eq({ value, code }, { nil, "timeout" })
    test.ok(err:find("^child:read: "), err)
    test.eq(child:read(nil, 5), "second")
    test.eq({ child:read(nil, 5) }, {})
    assert(child:wait())
  end))

  test("captured output is in the result of wait", sandbox(function(script)
    local both = script("both.lua", 'io.write("out") io.stderr:write("err")')
    local r = assert(assert(process.spawn(both())):wait())
    test.eq({ r.stdout, r.stderr }, { "out", "err" })
  end))

  test("wait with a timeout; running; kill", sandbox(function(script)
    local slow = script("slow.lua", 'require("@std.time").sleep(30)')
    local child = assert(process.spawn(slow()))
    local value, err, code = child:wait(0.1)
    test.eq({ value, code }, { nil, "timeout" })
    test.ok(err:find("still running", 1, true), err)
    -- 0 asks without waiting, as read's does.
    test.eq(select(3, child:wait(0)), "timeout")
    test.eq(child:running(), true)
    test.eq(child:kill(), true)
    local r = assert(child:wait())
    test.eq({ r.ok, r.signal }, { false, "TERM" })
    test.eq(child:running(), false)
    test.eq(select(3, child:kill()), "not_found")
  end))

  test("a collected handle stops its program; a detached one does not", sandbox(function(script, dir)
    local sleeper = script("sleeper.lua", [[
            require("@std.fs").write(arg[1], tostring(require("@std.env").pid()))
            require("@std.time").sleep(30)
        ]])
    local child = assert(process.spawn(sleeper(dir .. "/a.pid")))
    local a = wait_for(dir .. "/a.pid")
    child = nil -- luacheck: ignore
    collectgarbage("collect")
    test.ok(gone(a), "the collected child was stopped")

    local detached = assert(process.spawn(sleeper(dir .. "/b.pid"), {
      detach = true,
      stdout = "null",
      stderr = "null",
    }))
    local b = wait_for(dir .. "/b.pid")
    detached = nil -- luacheck: ignore
    collectgarbage("collect")
    time.sleep(0.1)
    test.ok(alive(b), "the detached child keeps running")
    assert(process.kill(b, "KILL"))
  end))

  test("group: kill reaches everything the program started", sandbox(function(script, dir)
    local sleeper = script("sleeper.lua", [[
            require("@std.fs").write(arg[1], tostring(require("@std.env").pid()))
            require("@std.time").sleep(30)
        ]])
    local parent = script("parent.lua", [[
            local child = assert(require("@std.process").spawn({arg[1], "run", arg[2], arg[3]}))
            require("@std.time").sleep(30)
            print(child.pid)
        ]])
    local child = assert(process.spawn(parent(LUNA, sleeper()[3], dir .. "/grandchild.pid"), { group = true }))
    local grandchild = wait_for(dir .. "/grandchild.pid")
    test.eq(child:kill("KILL"), true)
    local r = assert(child:wait(5))
    test.eq(r.signal, "KILL")
    test.ok(gone(grandchild), "the grandchild went with the group")
  end))

  test("signal_number: any signal, also those without a name in a table", sandbox(function(script)
    local sys = script("sys.lua", 'require("@std.process").kill(require("@std.env").pid(), "SYS")')
    local child = assert(process.spawn(sys(), { group = true }))
    local r = assert(child:wait(10))
    -- (the number of a signal is the system's: SIGSYS is 31 on Linux, 12 on macOS)
    test.eq({ r.signal, r.signal_number }, { "SYS", env.os == "macos" and 12 or 31 })
    local ok = assert(process.run(script("ok.lua", "")()))
    test.eq({ ok.code, ok.signal_number }, { 0, nil })
  end))

  test("foreground needs group, and does nothing without a terminal", sandbox(function(script)
    local hello = script("hello.lua", 'io.write("x")')
    test.raises(function() process.spawn(hello(), { foreground = true }) end, "foreground needs group")
    test.raises(function() process.spawn(hello(), { group = true, foreground = 1 }) end, "foreground")
    local child = assert(process.spawn(hello(), { group = true, foreground = true, stdin = "inherit" }))
    test.eq(assert(child:wait(10)).code, 0)
    -- the terminal is for a program that reads it: without stdin = "inherit" it is a mistake
    test.raises(function() process.spawn(hello(), { group = true, foreground = true }) end, "foreground needs stdin")
    test.raises(function() process.spawn(hello(), { group = true, foreground = true, stdin = "pipe" }) end,
      "foreground needs stdin")
  end))

  test("pipe streams need spawn; the wrong direction raises", sandbox(function(script)
    local hello = script("hello.lua", 'io.write("x")')
    local child = assert(process.spawn(hello()))
    test.raises(function() child:write("x") end, "stdin is not a pipe")
    test.raises(function() child:read(1) end, "stdout is not a pipe")
    test.raises(function() process.spawn(hello(), { stdin = "text to feed" }) end, "process.run to feed")
    assert(child:wait())
  end))
end)

test("Ctrl-C ends Luna and every child, with or without a timeout", sandbox(function(script, dir)
  local sleeper = script("sleeper.lua", [[
        require("@std.fs").write(arg[1], tostring(require("@std.env").pid()))
        require("@std.time").sleep(30)
    ]])
  -- A program like a user's: one child in its own group (no timeout), one
  -- in a group of its own (timeout), then it blocks on the second.
  local parent = script("parent.lua", [[
        local process = require("@std.process")
        local same_group = assert(process.spawn({arg[1], "run", arg[2], arg[3]}))
        process.run({arg[1], "run", arg[2], arg[4]}, {timeout = 30})
        print("not reached", same_group.pid)
    ]])
  local sleeper_path = sleeper()[3]
  -- Detached: its own session and group, like a program in a terminal.
  local child = assert(process.spawn(parent(LUNA, sleeper_path, dir .. "/a.pid", dir .. "/b.pid"),
    { detach = true }))
  local a, b = wait_for(dir .. "/a.pid"), wait_for(dir .. "/b.pid")
  assert(process.kill(-child.pid, "INT")) -- what Ctrl-C does: the whole foreground group
  local r = assert(child:wait(5))
  test.eq({ r.ok, r.signal }, { false, "INT" })
  test.ok(gone(a), "the child in the same group is gone")
  test.ok(gone(b), "the child with a timeout (its own group) is gone")
end))

test("exec replaces the current program", sandbox(function(script)
  local second = script("second.lua", 'print("replaced", arg[1])')
  local first = script("first.lua", [[
        print("before")
        require("@std.process").exec({arg[1], "run", arg[2], "x"})
        print("after")
    ]])
  test.eq(assert(process.output(first(LUNA, second()[3]))), "before\nreplaced\tx\n")
end))

test("kill of a process that does not exist is not_found", function()
  local value, _, code = process.kill(2 ^ 22 + 12345, 0)
  test.eq({ value, code }, { nil, "not_found" })
end)

test("programming errors raise; the alias", function()
  test.raises(function() process.run("ls") end, "bad argument #1 to 'run'")
  test.raises(function() process.run({ LUNA, 1 }) end, "arguments must be strings")
  test.raises(function() process.run({ LUNA }, { colour = true }) end, 'unknown option "colour"')
  test.raises(function() process.run({ LUNA }, { stdin = "pipe" }) end, "stdin")
  test.raises(function() process.run({ LUNA }, { stdout = "file" }) end, "stdout")
  test.raises(function() process.run({ LUNA }, { timeout = -1 }) end, "timeout")
  test.raises(function() process.kill(1, "NOPE") end, "unknown signal")
  test.ok(require("std.process") == process)
end)

test.describe("passed descriptors", function()
  test("files: the child has them as 3, 4…", function()
    local dir = assert(fs.temp_dir())
    local a = assert(fs.open(dir .. "/a.txt", "w"))
    local b = assert(fs.open(dir .. "/b.txt", "w"))
    assert(fs.write(dir .. "/c.lua", [[
local env = require("@std.env")
-- write to 3 and 4 through /dev/fd (Linux's is /proc/self/fd, macOS has no /proc)
local fs = require("@std.fs")
assert(fs.append("/dev/fd/3", "to a"))
assert(fs.append("/dev/fd/4", "to b"))
]]))
    local child = assert(process.spawn({ LUNA, "run", dir .. "/c.lua" }, { files = { b:fd(), a:fd() }, stdout = "null" }))
    test.eq(assert(child:wait(10)).code, 0)
    a:close()
    b:close()
    test.eq({ fs.read(dir .. "/b.txt"), fs.read(dir .. "/a.txt") }, { "to a", "to b" })
    test.raises(function() process.spawn({ LUNA }, { files = { "x" } }) end, "files")
    fs.remove(dir, { recursive = true })
  end)
end)
