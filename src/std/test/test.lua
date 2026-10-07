-- @std.test: tests in Lua (docs/specs/luna-test.md). Each test runs when
-- it is called and its result is written right away; `luna test` adds the
-- summary and the exit code.

---@class std.test
---@overload fun(name: string, fn: fun())
local test = setmetatable({}, {
    __call = function(self, name, fn) return self.run(name, fn) end,
})

-- State used by `luna test` (src/cmd/test/): counters, filter, whether the
-- file uses test.only (found before it runs), snapshot updates and the
-- file's path. Internal and unstable: not part of the API.
test._state = {passed = 0, failed = 0, skipped = 0, todo = 0, filter = nil, failures = {}, only = false,
               only_used = false, not_run = 0, update_snapshots = false, file = nil}

local groups = {}   -- names of the open describes
local running = 0   -- > 0 while a test or a describe runs

-- One scope per open describe, and the file's at the bottom: its hooks,
-- whether its before_all hooks ran (and their error), and what to undo when
-- it ends (mocks and fake time made outside a test).
local function new_scope()
    return {before_all = {}, after_all = {}, before_each = {}, after_each = {}, started = false, failure = nil,
            cleanups = {}}
end
local scopes = {new_scope()}
local current_test -- {name, cleanups, snapshots} while a test runs

local out = io.stdout

-- Assertion error inside a test: the location is already in the message
-- and it carries no traceback. Outside a test it is a plain string, so
-- the error looks like any other (luna run, file level).
local Failure = {}
Failure.__index = Failure
Failure.__tostring = function(self) return self.message end

-- level: that of the function that called the assertion, counted from the
-- caller of raise (as in error()).
local function raise(message, level)
    local info = debug.getinfo(level + 1, "Sl")
    if info and info.currentline > 0 then
        message = ("%s:%d: %s"):format(info.short_src, info.currentline, message)
    end
    if running > 0 then
        error(setmetatable({message = message}, Failure), 0)
    end
    error(message, 0)
end

local function show(value)
    if type(value) == "string" then
        return ("%q"):format(value)
    end
    if type(value) == "table" and getmetatable(value) == nil then
        return "table"
    end
    return tostring(value)
end

local function key_path(path, key)
    if type(key) == "string" and key:match("^[%a_][%w_]*$") then
        return path .. "." .. key
    end
    return ("%s[%s]"):format(path, show(key))
end

-- First difference between a and b: nil if they are equal, or (path, a, b).
-- seen avoids walking the same pair twice (tables with cycles).
local function diff(a, b, path, seen)
    if a == b then
        return nil
    end
    if type(a) ~= "table" or type(b) ~= "table" then
        return path, a, b
    end
    seen[a] = seen[a] or {}
    if seen[a][b] then
        return nil
    end
    seen[a][b] = true
    for key, value in pairs(b) do
        local where, got, expected = diff(a[key], value, key_path(path, key), seen)
        if where then
            return where, got, expected
        end
    end
    for key, value in pairs(a) do
        if b[key] == nil then
            return key_path(path, key), value, nil
        end
    end
    return nil
end

local function with_message(message, detail)
    return message and (message .. ": " .. detail) or detail
end

--- Fails if `got` and `expected` are not equal. Tables are compared in
--- depth and the error points at where they differ.
---
--- ```lua
--- test.eq({a = {1, 2}}, {a = {1, 3}})  --> at .a[2]: expected 3, got 2
--- ```
---@param got any
---@param expected any
---@param message? string prepended to the detail
function test.eq(got, expected, message)
    local where, a, b = diff(got, expected, "", {})
    if where then
        local detail = ("expected %s, got %s"):format(show(b), show(a))
        if where ~= "" then
            detail = ("at %s: %s"):format(where, detail)
        end
        raise(with_message(message, detail), 2)
    end
end

--- Fails if `got` and `other` are equal (in depth, like `eq`).
---
--- ```lua
--- test.neq(json.encode({}), "[]")
--- ```
---@param got any
---@param other any
---@param message? string
function test.neq(got, other, message)
    if diff(got, other, "", {}) == nil then
        raise(with_message(message, ("did not expect %s"):format(show(other))), 2)
    end
end

--- Fails if `value` is `nil` or `false`.
---
--- ```lua
--- test.ok(file_exists("out.txt"), "out.txt is missing")
--- ```
---@param value any
---@param message? string
function test.ok(value, message)
    if not value then
        raise(with_message(message, ("expected a truthy value, got %s"):format(show(value))), 2)
    end
end

--- Always fails.
---
--- ```lua
--- if not ready then test.fail("it never got ready") end
--- ```
---@param message? string
function test.fail(message)
    raise(message or "test.fail", 2)
end

--- Fails if `fn` does not raise an error, or if the message does not
--- contain `text` (literal search). Returns the error message.
---
--- ```lua
--- local message = test.raises(function() json.encode(math.huge) end, "NaN")
--- ```
---@param fn fun()
---@param text? string
---@return string message
function test.raises(fn, text)
    local ok, err = pcall(fn)
    if ok then
        raise("expected an error", 2)
    end
    local message = tostring(err)
    if text and not message:find(text, 1, true) then
        raise(("the error does not contain %s: %s"):format(show(text), message), 2)
    end
    return message
end

local function indent(text)
    return "      " .. text:gsub("\n", "\n      ")
end

-- Traceback of an error of the test itself, without the frames of
-- @std.test (everything after the xpcall that runs the test).
local function handler(err)
    if getmetatable(err) == Failure then
        return err.message
    end
    local trace = debug.traceback(tostring(err), 2)
    return (trace:gsub("\n%s*%[C%]: in function 'xpcall'.*$", ""))
end

local function report(name, ok, message)
    local state = test._state
    if ok then
        state.passed = state.passed + 1
        out:write("  ✓ ", name, "\n")
    else
        state.failed = state.failed + 1
        state.failures[#state.failures + 1] = {name = name, message = message}
        out:write("  ✗ ", name, "\n", indent(message), "\n")
    end
    out:flush()
end
test._report = report

local function full_name(name)
    if #groups == 0 then
        return name
    end
    return table.concat(groups, " > ") .. " > " .. name
end

local function selected(full)
    local filter = test._state.filter
    return not filter or full:find(filter) ~= nil
end

-- Runs fns in order (or reversed), all of them; -> the first error or nil.
local function run_all(fns, reversed)
    local first
    local from, to, step = 1, #fns, 1
    if reversed then from, to, step = #fns, 1, -1 end
    for i = from, to, step do
        local ok, message = xpcall(fns[i], handler)
        if not ok and not first then first = message end
    end
    return first
end

-- The before_all hooks of every open scope that has not started yet.
local function start_scopes()
    for _, scope in ipairs(scopes) do
        if not scope.started then
            scope.started = true
            local failure = run_all(scope.before_all)
            if failure then scope.failure = "before_all: " .. failure end
        end
        if scope.failure then
            return scope.failure
        end
    end
    return nil
end

local function run_test(full, fn)
    running = running + 1
    current_test = {name = full, cleanups = {}, snapshots = 0}
    local message = start_scopes()
    if not message then
        local hooks = {}
        for _, scope in ipairs(scopes) do
            for _, hook in ipairs(scope.before_each) do hooks[#hooks + 1] = hook end
        end
        message = run_all(hooks)
        if not message then
            local ok, err = xpcall(fn, handler)
            if not ok then message = err end
        end
        local after = {}
        for i = #scopes, 1, -1 do
            local list = scopes[i].after_each
            for j = #list, 1, -1 do after[#after + 1] = list[j] end
        end
        local after_failure = run_all(after) -- even when the test failed
        message = message or after_failure
    end
    local cleanup_failure = run_all(current_test.cleanups, true)
    message = message or cleanup_failure
    current_test = nil
    running = running - 1
    report(full, message == nil, message)
end

--- Runs a test. It can also be called as `test(name, fn)`.
---
--- ```lua
--- test("sum", function() test.eq(1 + 1, 2) end)
--- ```
---@param name string
---@param fn fun()
function test.run(name, fn)
    local full = full_name(name)
    if not selected(full) then
        return
    end
    if test._state.only then
        test._state.not_run = test._state.not_run + 1
        test._state.skipped = test._state.skipped + 1
        return
    end
    run_test(full, fn)
end

--- Runs only this test, and the other `only` ones, of the file: `luna
--- test` finds `only` before the file runs and skips every other test
--- (the file's report says how many). Remove it before committing.
---
--- ```lua
--- test.only("the one being debugged", function() … end)
--- ```
---@param name string
---@param fn fun()
function test.only(name, fn)
    test._state.only_used = true
    local full = full_name(name)
    if selected(full) then
        run_test(full, fn)
    end
end

local function mark(name, kind)
    local full = full_name(name)
    if not selected(full) then
        return
    end
    local state = test._state
    state[kind] = state[kind] + 1
    out:write("  - ", full, " (", kind, ")\n")
    out:flush()
end

--- A test that is not run (reported as skipped; it does not fail).
---
--- ```lua
--- test.skip("slow migration", function() … end)
--- ```
---@param name string
---@param fn? fun()
function test.skip(name, fn)
    mark(name, "skipped")
end

--- A test still to write (reported as todo; it does not fail).
---
--- ```lua
--- test.todo("handles conflicts")
--- ```
---@param name string
function test.todo(name)
    mark(name, "todo")
end

local function add_hook(kind, fn)
    if type(fn) ~= "function" then
        error(("bad argument #1 to '%s' (function expected, got %s)"):format(kind, type(fn)), 3)
    end
    if current_test then
        error(("test.%s: hooks go in a describe or the file, not in a test"):format(kind), 3)
    end
    local list = scopes[#scopes][kind]
    list[#list + 1] = fn
end

--- Runs `fn` once before the first test of this describe (or file).
---@param fn fun()
function test.before_all(fn) add_hook("before_all", fn) end
--- Runs `fn` once after the describe (or the file) ends, if one of its
--- tests ran.
---@param fn fun()
function test.after_all(fn) add_hook("after_all", fn) end
--- Runs `fn` before each test of this describe (or file), outer ones first.
---
--- ```lua
--- test.before_each(function() db = open_temp() end)
--- ```
---@param fn fun()
function test.before_each(fn) add_hook("before_each", fn) end
--- Runs `fn` after each test of this describe (or file), even when it
--- fails; inner ones first.
---@param fn fun()
function test.after_each(fn) add_hook("after_each", fn) end

-- Ends a scope: its after_all hooks (when it started) and its cleanups.
local function close_scope(scope, name)
    local message
    if scope.started then
        message = run_all(scope.after_all, true)
    end
    local cleanup_failure = run_all(scope.cleanups, true)
    message = message or cleanup_failure
    if message then
        report(name, false, "after_all: " .. message)
    end
end

--- Groups tests; it can be nested. Names become "group > test". An
--- error outside a test counts as a failed test of the group.
---
--- ```lua
--- test.describe("json", function()
---     test("empty", function() test.eq(json.encode({}), "{}") end)
--- end)
--- ```
---@param name string
---@param fn fun()
function test.describe(name, fn)
    groups[#groups + 1] = name
    scopes[#scopes + 1] = new_scope()
    running = running + 1
    local ok, message = xpcall(fn, handler)
    running = running - 1
    groups[#groups] = nil
    local full = full_name(name)
    if not ok then
        report(full, false, message)
    end
    close_scope(table.remove(scopes), full)
end

--- One test per case, named `case.name` or "case N".
---
--- ```lua
--- test.each({{name = "zero", n = 0}, {n = 1}}, function(case)
---     test.ok(case.n >= 0)
--- end)
--- ```
---@generic T: table
---@param cases T[]
---@param fn fun(case: T)
function test.each(cases, fn)
    for index, case in ipairs(cases) do
        test.run(case.name or ("case " .. index), function() fn(case) end)
    end
end

-- What to undo at the end of the current test, describe or file.
local function on_cleanup(fn)
    local list = current_test and current_test.cleanups or scopes[#scopes].cleanups
    list[#list + 1] = fn
end

---@class std.test.spy
---@field calls integer how many times it was called
---@field args table[] the arguments of each call (with `n`)

--- A function that records its calls (`calls`, `args`) and calls `fn`
--- (if given) with the same arguments.
---
--- ```lua
--- local send = test.spy(function() return nil, "down" end)
--- retry(send)
--- test.eq(send.calls, 3)
--- ```
---@param fn? function
---@return std.test.spy
function test.spy(fn)
    if fn ~= nil and type(fn) ~= "function" then
        error(("bad argument #1 to 'spy' (function expected, got %s)"):format(type(fn)), 2)
    end
    return setmetatable({calls = 0, args = {}}, {__call = function(self, ...)
        self.calls = self.calls + 1
        self.args[self.calls] = {n = select("#", ...), ...}
        if fn then
            return fn(...)
        end
    end})
end

--- Replaces `t[key]` with `value` until the test (or the describe) ends.
--- Returns the original value.
---
--- ```lua
--- test.mock(net, "send", test.spy())
--- ```
---@param t table
---@param key any
---@param value any
---@return any original
function test.mock(t, key, value)
    if type(t) ~= "table" then
        error(("bad argument #1 to 'mock' (table expected, got %s)"):format(type(t)), 2)
    end
    local original = t[key]
    t[key] = value
    on_cleanup(function() t[key] = original end)
    return original
end

---@class std.test.clock
---@field now number the fake time.now()
---@field monotonic number the fake time.monotonic()
local Clock = {}
Clock.__index = Clock

--- Moves both clocks forward.
---@param seconds number
function Clock:advance(seconds)
    self.now = self.now + seconds
    self.monotonic = self.monotonic + seconds
end

--- Sets the wall clock (time.now); the monotonic one does not move.
---@param t number
function Clock:set(t)
    self.now = t
end

--- Replaces @std.time's `now`, `monotonic` and `sleep` until the test (or
--- the describe) ends: the clock starts at `start` (default: the real
--- time) and only moves with `sleep`, `advance` and `set`. Code that copied
--- `time.now` into a local before keeps the real one.
---
--- ```lua
--- local clock = test.fake_time()
--- cache:set("k", 1, {ttl = 60})
--- clock:advance(61)
--- test.eq(cache:get("k"), nil)
--- ```
---@param start? number
---@return std.test.clock
function test.fake_time(start)
    local time = require("@std.time")
    local clock = setmetatable({now = start or time.now(), monotonic = time.monotonic()}, Clock)
    local real = {now = time.now, monotonic = time.monotonic, sleep = time.sleep}
    time.now = function() return clock.now end
    time.monotonic = function() return clock.monotonic end
    time.sleep = function(seconds)
        if type(seconds) ~= "number" or seconds < 0 then
            error("time.sleep: seconds must be a number, 0 or more", 2)
        end
        clock:advance(seconds)
    end
    on_cleanup(function()
        time.now, time.monotonic, time.sleep = real.now, real.monotonic, real.sleep
    end)
    return clock
end

-- Snapshots ---------------------------------------------------------------------

local snapshot_files = {} -- path -> {entries = {key = text}, dirty}

local function snapshot_path()
    local file = test._state.file or (arg and arg[0]) or "test"
    local dir, base = file:match("^(.*)/([^/]*)$")
    if not dir then dir, base = ".", file end
    return dir .. "/__snapshots__/" .. base:gsub("%.lua$", "") .. ".snap", file
end

local function long_bracket(text)
    local level = 0
    while text:find("]" .. ("="):rep(level) .. "]", 1, true) do level = level + 1 end
    local eq = ("="):rep(level)
    -- A long string drops a first newline: add one so the text keeps its own.
    return "[" .. eq .. "[\n" .. text .. "]" .. eq .. "]"
end

local function load_snapshots(path)
    local fs = require("@std.fs")
    local entries = {}
    local source = fs.read(path)
    if source then
        local chunk, err = loadstring(source, "@" .. path)
        if not chunk then error("test.snapshot: " .. err, 0) end
        setfenv(chunk, {})
        local ok, result = pcall(chunk)
        if not ok or type(result) ~= "table" then
            error("test.snapshot: " .. path .. " is not a snapshot file", 0)
        end
        entries = result
    end
    return {entries = entries}
end

local function save_snapshots(path, source_file, data)
    local fs = require("@std.fs")
    local keys = {}
    for key in pairs(data.entries) do keys[#keys + 1] = key end
    table.sort(keys)
    -- The file's name only: snapshots are committed, paths differ.
    local lines = {("-- Snapshots of %s (@std.test): compared on every run;"):format(source_file:match("[^/]*$")),
                   "-- `luna test --update-snapshots` rewrites them.", "return {"}
    for _, key in ipairs(keys) do
        lines[#lines + 1] = ("[%q] = %s,"):format(key, long_bracket(data.entries[key]))
    end
    lines[#lines + 1] = "}"
    assert(fs.write(path, table.concat(lines, "\n") .. "\n", {parents = true}))
end

--- Compares `value` with its stored snapshot (`__snapshots__/<file>.snap`
--- next to the test file), written the first time; `luna test
--- --update-snapshots` rewrites the ones that differ. The text is
--- `@std.serialize`'s pretty dump: deterministic and readable. Several
--- snapshots in a test are numbered, or named with `name`.
---
--- ```lua
--- test("report", function() test.snapshot(render_report(db)) end)
--- ```
---@param value any
---@param name? string
function test.snapshot(value, name)
    if not current_test then
        error("test.snapshot: only inside a test", 2)
    end
    local serialize = require("@std.serialize")
    current_test.snapshots = current_test.snapshots + 1
    local key = current_test.name .. (name and (" : " .. name)
        or (current_test.snapshots > 1 and (" #" .. current_test.snapshots) or ""))
    local ok, dumped = pcall(serialize.dump, value, {pretty = true})
    if not ok then
        raise("test.snapshot: " .. tostring(dumped), 2)
    end
    local text = dumped:gsub("^return ", "") .. "\n"
    local path, source_file = snapshot_path()
    local data = snapshot_files[path]
    if not data then
        data = load_snapshots(path)
        snapshot_files[path] = data
    end
    local stored = data.entries[key]
    if stored == text then
        return
    end
    if stored == nil or test._state.update_snapshots then
        data.entries[key] = text
        save_snapshots(path, source_file, data)
        return
    end
    local diff = require("@std.text").diff(stored, text, {from = "snapshot", to = "value"})
    raise(("snapshot %q differs (luna test --update-snapshots accepts it):\n%s"):format(key, diff:gsub("\n$", "")), 2)
end

-- Called by `luna test` after the file ran: the file's after_all hooks and
-- cleanups, and the line about `only`.
function test._finish()
    close_scope(scopes[1], test._state.file or "file")
    local state = test._state
    if state.not_run > 0 then
        out:write(("  only: %d other test(s) not run\n"):format(state.not_run))
    elseif state.only_used and not state.only then
        out:write("  note: test.only was not found before the file ran (it is called through another name): "
                  .. "every test ran\n")
    end
    out:flush()
end

return test
