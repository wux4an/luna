-- @std.process (docs/specs/std-process.md). The child programs are luna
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
        local dir = assert(fs.temp_dir({prefix = "luna-process-test-"}))
        local function script(name, source)
            local path = dir .. "/" .. name
            assert(fs.write(path, source))
            return function(...)
                return {LUNA, "run", path, ...}
            end
        end
        local ok, err = pcall(fn, script, dir)
        fs.remove(dir, {recursive = true})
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
        local args = {"a b", "'single'", '"double"', "$HOME", "", "*", "a\\b", "ü"}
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
        test.eq({r.ok, r.code, r.signal, r.timed_out, r.stdout, r.stderr}, {false, 3, nil, false, "out", "err"})
        test.ok(r.duration >= 0 and r.pid > 0, "duration and pid")
        r = assert(process.run(exit("0")))
        test.eq({r.ok, r.code}, {true, 0})
    end))

    test("a program killed by a signal", sandbox(function(script)
        local suicide = script("kill.lua", [[
            local env = require("@std.env")
            require("@std.process").kill(env.pid(), "KILL")
        ]])
        local r = assert(process.run(suicide()))
        test.eq({r.ok, r.code, r.signal}, {false, nil, "KILL"})
    end))

    test("10 MB through stdin and back through stdout and stderr (no deadlock)", sandbox(function(script)
        local cat = script("cat.lua", [[
            local data = io.read("*a")
            io.stdout:write(data)
            io.stderr:write(data)
        ]])
        local data = ("0123456789abcdef"):rep(10 * 1024 * 1024 / 16)
        local r = assert(process.run(cat(), {stdin = data}))
        test.ok(r.ok, r.stderr:sub(1, 200))
        test.ok(r.stdout == data, "stdout: " .. #r.stdout .. " bytes")
        test.ok(r.stderr == data, "stderr: " .. #r.stderr .. " bytes")
    end))

    test("stdin is empty by default; inherit and null outputs are not captured", sandbox(function(script)
        local read = script("read.lua", 'io.write("<", io.read("*a"), ">")')
        test.eq(assert(process.run(read())).stdout, "<>")
        test.eq(assert(process.run(read(), {stdout = "null"})).stdout, "")
    end))

    test("stderr merged into stdout", sandbox(function(script)
        local both = script("both.lua", 'io.stdout:write("a") io.stdout:flush() io.stderr:write("b")')
        local r = assert(process.run(both(), {stderr = "stdout"}))
        test.eq({r.stdout, r.stderr}, {"ab", ""})
    end))

    test("cwd", sandbox(function(script, dir)
        local pwd = script("pwd.lua", 'io.write(require("@std.env").cwd())')
        test.eq(assert(process.run(pwd(), {cwd = dir})).stdout, fs.realpath(dir))
        test.eq(select(3, process.run(pwd(), {cwd = dir .. "/missing"})), "not_found")
    end))

    test("env merges over the current environment; false removes; clear_env", sandbox(function(script)
        local show = script("show.lua", 'io.write(tostring(os.getenv("LUNA_A")), ",", tostring(os.getenv("LUNA_P")))')
        assert(env.set("LUNA_P", "parent"))
        test.eq(assert(process.run(show())).stdout, "nil,parent")
        test.eq(assert(process.run(show(), {env = {LUNA_A = "1"}})).stdout, "1,parent")
        test.eq(assert(process.run(show(), {env = {LUNA_A = "1", LUNA_P = false}})).stdout, "1,nil")
        test.eq(assert(process.run(show(), {clear_env = true, env = {LUNA_A = "2"}})).stdout, "2,nil")
        assert(env.unset("LUNA_P"))
    end))
end)

test.describe("programs and PATH", function()
    test("PATH lookup and which", sandbox(function(_, dir)
        assert(fs.symlink(LUNA, dir .. "/mytool"))
        assert(fs.write(dir .. "/plain", ""))
        local r = assert(process.run({"mytool", "--version"}, {env = {PATH = dir}}))
        test.ok(r.ok and r.stdout:find("^luna "), r.stdout .. r.stderr)
        local saved = os.getenv("PATH")
        assert(env.set("PATH", "/nonexistent:" .. dir))
        local found = process.which("mytool")
        local missing = {process.which("plain")}
        if saved then env.set("PATH", saved) else env.unset("PATH") end
        test.eq(found, dir .. "/mytool")
        test.eq(missing[3], "not_found")
    end))

    test("a missing program is not_found; a file that is not executable, permission", sandbox(function(_, dir)
        local value, err, code = process.run({"luna-no-such-program"}, {env = {PATH = dir}})
        test.eq({value, code}, {nil, "not_found"})
        test.ok(err:find("^process%.run: luna%-no%-such%-program: "), err)
        assert(fs.write(dir .. "/plain", "", {mode = "644"}))
        test.eq(select(3, process.run({dir .. "/plain"})), "permission")
        test.eq(select(3, process.run({dir .. "/missing"})), "not_found")
    end))

    test("an empty command or a NUL in an argument is invalid", function()
        test.eq(select(3, process.run({})), "invalid")
        test.eq(select(3, process.run({LUNA, "a\0b"})), "invalid")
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
        test.eq({value, code}, {nil, "exit"})
        test.ok(err:find("exited with code 2", 1, true) and err:find("bad thing", 1, true), err)
    end))

    test("a timeout is timeout", sandbox(function(script)
        local slow = script("slow.lua", 'require("@std.time").sleep(5)')
        test.eq(select(3, process.output(slow(), {timeout = 0.2})), "timeout")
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
        local r = assert(process.run(parent(LUNA, dir .. "/sleeper.lua", pidfile), {timeout = 0.5, grace = 0.2}))
        local took = time.monotonic() - started
        test.eq({r.ok, r.timed_out, r.signal}, {false, true, "TERM"})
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
        local cc = assert(process.run({LUNA, "cc", dir .. "/stubborn.c", "-o", dir .. "/stubborn"}))
        test.ok(cc.ok, cc.stderr)
        local started = time.monotonic()
        local r = assert(process.run({dir .. "/stubborn"}, {timeout = 0.2, grace = 0.3}))
        local took = time.monotonic() - started
        test.eq({r.timed_out, r.signal}, {true, "KILL"})
        test.ok(took >= 0.5 and took < 3, "TERM, grace, then KILL: " .. took)
    end))
end)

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
    test.eq({value, code}, {nil, "not_found"})
end)

test("programming errors raise; the alias", function()
    test.raises(function() process.run("ls") end, "bad argument #1 to 'run'")
    test.raises(function() process.run({LUNA, 1}) end, "arguments must be strings")
    test.raises(function() process.run({LUNA}, {colour = true}) end, 'unknown option "colour"')
    test.raises(function() process.run({LUNA}, {stdin = "pipe"}) end, "stdin")
    test.raises(function() process.run({LUNA}, {stdout = "file"}) end, "stdout")
    test.raises(function() process.run({LUNA}, {timeout = -1}) end, "timeout")
    test.raises(function() process.kill(1, "NOPE") end, "unknown signal")
    test.ok(require("std.process") == process)
end)
