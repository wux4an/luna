-- The runtime's yield pass-through (docs/specs/std-async.md): waits (yields
-- marked with registry["luna.yield"].mark) cross pcall, xpcall and user
-- coroutines, up to the coroutine around or, in the main thread, to the
-- registered pump. A fake pump stands in for @std.async here.
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")

local LUNA = os.getenv("LUNA") or assert(env.executable())
local state = debug.getregistry()["luna.yield"]
local MARK = state.mark

-- A wait as @std.async does it: a marked yield with what is awaited.
local function wait(what)
    return coroutine.yield(MARK, what)
end

-- The fake loop: answers every wait with "<what>!", and counts them.
local pumped
local function with_pump(fn)
    pumped = {}
    state.pump = function(what)
        pumped[#pumped + 1] = what
        return what .. "!"
    end
    local ok, err = pcall(fn)   -- the main thread: the native pcall
    state.pump = nil
    assert(ok, err)
end

test("in the main thread, pcall and xpcall are the native ones", function()
    test.eq({pcall(function(a, b) return a + b end, 1, 2)}, {true, 3})
    local ok, err = pcall(error, {code = 1})
    test.eq({ok, err}, {false, {code = 1}})
    test.eq({xpcall(function() error("x", 0) end, function(m) return "handled " .. m end)}, {false, "handled x"})
end)

test("a wait crosses pcall inside a coroutine", function()
    with_pump(function()
        local co = coroutine.create(function()
            local ok, value = pcall(function() return wait("a") end)
            return ok, value
        end)
        test.eq({coroutine.resume(co)}, {true, true, "a!"})
    end)
    test.eq(pumped, {"a"})
end)

test("waits cross several levels: pcall in xpcall in pcall", function()
    with_pump(function()
        local co = coroutine.create(function()
            return pcall(function()
                return xpcall(function()
                    return pcall(function() return wait("b"), wait("c") end)
                end, debug.traceback)
            end)
        end)
        test.eq({coroutine.resume(co)}, {true, true, true, true, "b!", "c!"})
    end)
end)

test("a user's generator can wait in the middle of its own yields", function()
    with_pump(function()
        local gen = coroutine.wrap(function()
            coroutine.yield(1)
            coroutine.yield(wait("d"))
            coroutine.yield(3)
        end)
        local co = coroutine.create(function() return gen(), gen(), gen() end)
        test.eq({coroutine.resume(co)}, {true, 1, "d!", 3})
    end)
end)

test("errors keep their value; xpcall's handler gets the error", function()
    with_pump(function()
        local co = coroutine.create(function()
            local a = {pcall(function() wait("e") error({code = "x"}) end)}
            local b = {xpcall(function() error("boom", 0) end, function(m) return "handled " .. m end)}
            local c = {pcall(setmetatable({}, {__call = function(_, v) return v end}), 7)}
            return a, b, c
        end)
        local _, a, b, c = coroutine.resume(co)
        test.eq({a, b, c}, {{false, {code = "x"}}, {false, "handled boom"}, {true, 7}})
    end)
end)

test("coroutine.wrap raises the coroutine's error object", function()
    local gen = coroutine.wrap(function() error({code = "y"}) end)
    local ok, err = pcall(gen)
    test.eq({ok, err}, {false, {code = "y"}})
end)

test("in a coroutine, pcall and xpcall take C functions and callable tables", function()
    local co = coroutine.create(function()
        local callable = setmetatable({}, {__call = function(_, v) return v * 2 end})
        return {pcall(tonumber, "12")}, {xpcall(error, function(m) return "got " .. tostring(m) end)},
               {pcall(callable, 4)}
    end)
    local _, a, b, c = coroutine.resume(co)
    test.eq({a, b, c}, {{true, 12}, {false, "got nil"}, {true, 8}})
end)

test("a coroutine's own yield inside pcall reaches whoever resumed it", function()
    local gen = coroutine.wrap(function()
        for i = 1, 2 do
            local ok, back = pcall(function() return coroutine.yield(i) end)
            coroutine.yield(ok and back)
        end
    end)
    test.eq({gen(), gen("a"), gen(), gen("b")}, {1, "a", 2, "b"})
end)

test("in a coroutine, xpcall's traceback is where the error happened", function()
    local function failing() error("deep", 0) end
    local co = coroutine.create(function() return xpcall(failing, debug.traceback) end)
    local _, ok, trace = coroutine.resume(co)
    test.eq(ok, false)
    local at = ("async_yield_test.lua:%d"):format(debug.getinfo(failing, "S").linedefined)
    assert(trace:find("^deep\nstack traceback:") and trace:find(at, 1, true), trace)
end)

test("in a coroutine, an error in xpcall's handler is 'error in error handling'", function()
    local co = coroutine.create(function()
        return xpcall(function() error("x") end, function() error("handler broke") end)
    end)
    test.eq({coroutine.resume(co)}, {true, false, "error in error handling"})
end)

test("other yields behave as always", function()
    local co = coroutine.create(function(a)
        local b = coroutine.yield(a + 1)
        return b * 2
    end)
    test.eq({coroutine.resume(co, 1)}, {true, 2})
    test.eq({coroutine.resume(co, 5)}, {true, 10})
    test.eq(coroutine.status(co), "dead")
end)

test("a wait in the main thread without an event loop raises", function()
    local co = coroutine.create(function() return wait("f") end)
    test.raises(function() coroutine.resume(co) end, "a wait outside a task, and no event loop to run it")
end)

test("the exit hook runs after the main chunk, with whether it failed", function()
    local dir = assert(fs.temp_dir())
    assert(fs.write(dir .. "/ok.lua", [[
debug.getregistry()["luna.yield"].on_exit = function(failed) io.write("exit failed=", tostring(failed), "\n") end
io.write("main\n")
]]))
    assert(fs.write(dir .. "/fail.lua", [[
debug.getregistry()["luna.yield"].on_exit = function(failed) io.stderr:write("exit failed=", tostring(failed), "\n") end
error("boom", 0)
]]))
    test.eq(assert(process.run({LUNA, "run", dir .. "/ok.lua"})).stdout, "main\nexit failed=false\n")
    local r = assert(process.run({LUNA, "run", dir .. "/fail.lua"}))
    test.eq(r.code, 1)
    assert(r.stderr:find("error[E0299]: boom\n", 1, true) and r.stderr:find("\nexit failed=true\n$"), r.stderr)
    fs.remove(dir, {recursive = true})
end)
