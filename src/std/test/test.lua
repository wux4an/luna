-- @std.test: tests in Lua (docs/specs/luna-test.md). Each test runs when
-- it is called and its result is written right away; `luna test` adds the
-- summary and the exit code.

---@class std.test
---@overload fun(name: string, fn: fun())
local test = setmetatable({}, {
    __call = function(self, name, fn) return self.run(name, fn) end,
})

-- State used by `luna test` (src/test/): counters and filter. Internal and
-- unstable: not part of the API.
test._state = {passed = 0, failed = 0, filter = nil, failures = {}}

local groups = {}   -- names of the open describes
local running = 0   -- > 0 while a test or a describe runs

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

--- Runs a test. It can also be called as `test(name, fn)`.
---
--- ```lua
--- test("sum", function() test.eq(1 + 1, 2) end)
--- ```
---@param name string
---@param fn fun()
function test.run(name, fn)
    local full = full_name(name)
    local filter = test._state.filter
    if filter and not full:find(filter) then
        return
    end
    running = running + 1
    local ok, message = xpcall(fn, handler)
    running = running - 1
    report(full, ok, message)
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
    running = running + 1
    local ok, message = xpcall(fn, handler)
    running = running - 1
    groups[#groups] = nil
    if not ok then
        report(full_name(name), false, message)
    end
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

return test
