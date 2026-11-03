-- Tests in Lua: assertions, groups, hooks, spies and mocks, a fake clock and
-- snapshots. A test runs when it is declared, and its result is written at
-- once. `luna test` runs the files and adds the summary and the exit code.
--
-- # Examples
--
-- ```lua
-- test.eq({ 1, 2 }, { 1, 2 })
-- test.raises(function() error("boom") end, "boom")
-- ```
--
-- A test file declares its tests with `test(name, fn)`:
--
-- ```lua no-run
-- test("sums", function()
--   test.eq(1 + 1, 2)
-- end)
-- ```
--
-- # Topics
--
-- ## Assertions
-- - [`eq`]
-- - [`neq`]
-- - [`ok`]
-- - [`fail`]
-- - [`raises`]
--
-- ## Tests and groups
-- - [`run`]
-- - [`describe`]
-- - [`each`]
-- - [`only`]
-- - [`skip`]
-- - [`todo`]
--
-- ## Hooks
-- - [`before_all`]
-- - [`after_all`]
-- - [`before_each`]
-- - [`after_each`]
--
-- ## Doubles, time and snapshots
-- - [`spy`]
-- - [`mock`]
-- - [`fake_time`]
-- - [`snapshot`]

-- (Developer notes: `luna test` (src/cmd/test/) runs each file in a child
-- process and reads test._state; test._report and test._finish are its hooks.
-- internals/specs/luna-test.md.)

---@class std.test
---@overload fun(name: string, fn: fun())
local test = setmetatable({}, {
  __call = function(self, name, fn) return self.run(name, fn) end,
})

-- State used by `luna test` (src/cmd/test/): counters, filter, whether the
-- file uses test.only (found before it runs), snapshot updates and the
-- file's path. Internal and unstable: not part of the API.
--- The state `luna test` reads and writes. It is internal: not part of the API.
test._state = {
  --- How many tests passed.
  passed = 0,
  --- How many tests failed.
  failed = 0,
  --- How many tests were skipped, by `test.skip` or left out by `test.only`.
  skipped = 0,
  --- How many tests are todo: declared with `test.todo`.
  todo = 0,
  --- The `--filter` pattern, or `nil` to run every test.
  filter = nil,
  --- The failures, as `{name, message}` pairs.
  failures = {},
  --- Whether `luna test` found a `test.only` in the file before it ran.
  only = false,
  --- Whether the file calls `test.only`.
  only_used = false,
  --- How many tests `test.only` left out.
  not_run = 0,
  --- Whether `--update-snapshots` was given.
  update_snapshots = false,
  --- The path of the file that runs.
  file = nil,
}

local groups = {} -- names of the open describes
local running = 0 -- > 0 while a test or a describe runs

-- One scope per open describe, and the file's at the bottom: its hooks,
-- whether its before_all hooks ran (and their error), and what to undo when
-- it ends (mocks and fake time made outside a test).
local function new_scope()
  return {
    before_all = {},
    after_all = {},
    before_each = {},
    after_each = {},
    started = false,
    failure = nil,
    cleanups = {},
  }
end
local scopes = { new_scope() }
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
    error(setmetatable({ message = message }, Failure), 0)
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

--- Fails if `got` and `expected` are not equal. Tables are compared in depth,
--- and the failure names the first place where they differ.
---
--- # Examples
---
--- ```lua
--- test.eq({ a = { 1, 2 } }, { a = { 1, 2 } })
--- ```
---
--- A difference fails, with its path:
---
--- ```lua
--- test.eq({ a = { 1, 2 } }, { a = { 1, 3 } }) --> error: at .a[2]: expected 3, got 2
--- ```
---@param got any the value under test
---@param expected any the value it must equal
---@param message? string the text put before the detail of a failure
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

--- Fails if `got` and `other` are equal, in depth, as [`eq`] compares them.
---
--- # Examples
---
--- ```lua
--- test.neq({ 1 }, { 2 })
--- ```
---@param got any the value under test
---@param other any the value it must differ from
---@param message? string the text put before the detail of a failure
function test.neq(got, other, message)
  if diff(got, other, "", {}) == nil then
    raise(with_message(message, ("did not expect %s"):format(show(other))), 2)
  end
end

--- Fails if `value` is `nil` or `false`.
---
--- # Examples
---
--- ```lua
--- test.ok(#"abc" == 3, "the length")
--- ```
---@param value any the value that must be true
---@param message? string the text put before the detail of a failure
function test.ok(value, message)
  if not value then
    raise(with_message(message, ("expected a truthy value, got %s"):format(show(value))), 2)
  end
end

--- Always fails, with `message`.
---
--- # Examples
---
--- ```lua should-raise
--- test.fail("the server did not start")
--- ```
---@param message? string the failure's message; `test.fail` when omitted
function test.fail(message)
  raise(message or "test.fail", 2)
end

--- Fails if `fn` does not raise, or if its error does not contain `text`. The
--- search for `text` is literal, not a pattern. Returns the error message.
---
--- # Examples
---
--- ```lua
--- local message = test.raises(function() error("disk full") end, "disk")
--- message:find("disk full") ~= nil --> true
--- ```
---@param fn fun() the function that must raise
---@param text? string the text the error must contain
---@return string message the error message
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
    state.failures[#state.failures + 1] = { name = name, message = message }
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
  current_test = { name = full, cleanups = {}, snapshots = 0 }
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

--- Runs a test now and writes its result at once. `test(name, fn)` does the
--- same. A test whose name does not match `luna test --filter` is not run.
---
--- # Examples
---
--- ```lua no-run
--- test.run("sum", function() test.eq(1 + 1, 2) end)
--- ```
---@param name string the test's name; the names of its groups come before it
---@param fn fun() the test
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

--- Runs only this test and the other `only` tests of the file. `luna test` finds
--- every `only` before the file runs, and skips the other tests. The file's
--- report says how many were not run. Remove it before committing.
---
--- # Examples
---
--- ```lua no-run
--- test.only("the one being debugged", function() test.ok(true) end)
--- ```
---@param name string the test's name
---@param fn fun() the test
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

--- Reports a test as skipped, without running it. A skipped test does not fail.
---
--- # Examples
---
--- ```lua no-run
--- test.skip("slow migration", function() test.ok(true) end)
--- ```
---@param name string the test's name
---@param fn? fun() the test, which is not run
function test.skip(name, fn)
  mark(name, "skipped")
end

--- Reports a test that is still to be written, as todo. It does not fail.
---
--- # Examples
---
--- ```lua no-run
--- test.todo("handles conflicts")
--- ```
---@param name string the test's name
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

--- Runs `fn` once, before the first test of this describe, or of the file.
---
--- # Examples
---
--- ```lua no-run
--- # local open_database ---@type any
--- # local db ---@type any
--- test.before_all(function() db = open_database() end)
--- ```
---@param fn fun() the setup
function test.before_all(fn) add_hook("before_all", fn) end

--- Runs `fn` once, after this describe, or the file, ends, if one of its tests
--- ran.
---
--- # Examples
---
--- ```lua no-run
--- # local db ---@type any
--- test.after_all(function() db:close() end)
--- ```
---@param fn fun() the teardown
function test.after_all(fn) add_hook("after_all", fn) end

--- Runs `fn` before each test of this describe, or of the file. The hooks of the
--- outer scopes run first.
---
--- # Examples
---
--- ```lua no-run
--- # local open_temp ---@type any
--- # local db ---@type any
--- test.before_each(function() db = open_temp() end)
--- ```
---@param fn fun() the setup of each test
function test.before_each(fn) add_hook("before_each", fn) end

--- Runs `fn` after each test of this describe, or of the file, even when the test
--- failed. The hooks of the inner scopes run first.
---
--- # Examples
---
--- ```lua no-run
--- # local db ---@type any
--- test.after_each(function() db:rollback() end)
--- ```
---@param fn fun() the teardown of each test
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

--- Groups tests. Groups can be nested: a test in a group is named `group > test`.
--- An error outside a test counts as a failed test of the group.
---
--- # Examples
---
--- ```lua no-run
--- # local json = require("@std.json")
--- test.describe("json", function()
---   test("empty", function() test.eq(json.encode({}), "{}") end)
--- end)
--- ```
---@param name string the group's name
---@param fn fun() the tests and hooks of the group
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

--- Runs `fn` once for each case, as a test named `case.name`, or `case N`.
---
--- # Examples
---
--- ```lua no-run
--- test.each({ { name = "zero", n = 0 }, { n = 1 } }, function(case)
---   test.ok(case.n >= 0)
--- end)
--- ```
---@generic T: table
---@param cases T[] the cases, one table each
---@param fn fun(case: T) the test of one case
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

--- A spy made by [`spy`]: it records its calls, and it is called like a function.
---
--- # Examples
---
--- ```lua
--- local log = test.spy()
--- log("a", "b")
--- log.args[1].n --> 2
--- ```
---@class std.test.spy
---@field calls integer how many times it was called
---@field args table[] the arguments of each call, with `n`

--- Makes a spy: a function that records each call in `calls` and `args`, and
--- calls `fn` (when it is given) with the same arguments.
---
--- # Examples
---
--- ```lua
--- local send = test.spy(function() return nil, "down" end)
--- send("hello")
--- send.calls --> 1
--- send.args[1][1] --> "hello"
--- ```
---@param fn? function the function the spy calls; the spy returns nothing when it is omitted
---@return std.test.spy spy the spy
function test.spy(fn)
  if fn ~= nil and type(fn) ~= "function" then
    error(("bad argument #1 to 'spy' (function expected, got %s)"):format(type(fn)), 2)
  end
  return setmetatable({ calls = 0, args = {} }, {
    __call = function(self, ...)
      self.calls = self.calls + 1
      self.args[self.calls] = { n = select("#", ...), ... }
      if fn then
        return fn(...)
      end
    end,
  })
end

--- Replaces `t[key]` with `value` until the test, or the describe, ends. Returns
--- the original value.
---
--- # Examples
---
--- ```lua
--- local net = { send = function() return "sent" end }
--- test.mock(net, "send", test.spy(function() return "fake" end))
--- net.send() --> "fake"
--- ```
---@param t table the table to change
---@param key any the key to replace
---@param value any the value to put in its place
---@return any original the value that was there
function test.mock(t, key, value)
  if type(t) ~= "table" then
    error(("bad argument #1 to 'mock' (table expected, got %s)"):format(type(t)), 2)
  end
  local original = t[key]
  t[key] = value
  on_cleanup(function() t[key] = original end)
  return original
end

--- The fake clock made by [`fake_time`]: its two times, in seconds.
---
--- # Examples
---
--- ```lua no-run
--- # local clock = test.fake_time(100)
--- assert(clock.now == 100)
--- clock:advance(5)
--- assert(clock.now == 105)
--- ```
---@class std.test.clock
---@field now number the fake time.now()
---@field monotonic number the fake time.monotonic()
local Clock = {}
Clock.__index = Clock

--- Moves both clocks forward by `seconds`.
---
--- # Examples
---
--- ```lua no-run
--- # local clock ---@type std.test.clock
--- clock:advance(60)
--- ```
---@param seconds number how far both clocks move
function Clock:advance(seconds)
  self.now = self.now + seconds
  self.monotonic = self.monotonic + seconds
end

--- Sets the wall clock (`time.now`). The monotonic clock does not move.
---
--- # Examples
---
--- ```lua no-run
--- # local clock ---@type std.test.clock
--- clock:set(1000)
--- ```
---@param t number the wall time, in seconds
function Clock:set(t)
  self.now = t
end

--- Replaces the `now`, `monotonic` and `sleep` of @std.time until the test, or the
--- describe, ends. The clock starts at `start` (the real time by default), and it
--- moves only with `sleep`, `advance` and `set`. Code that copied `time.now` into a
--- local before keeps the real one.
---
--- # Examples
---
--- ```lua no-run
--- # local cache ---@type any
--- local clock = test.fake_time(0)
--- cache:set("k", 1, { ttl = 60 })
--- clock:advance(61)
--- test.eq(cache:get("k"), nil)
--- ```
---@param start? number the starting time, in seconds; the real time when omitted
---@return std.test.clock clock the fake clock
function test.fake_time(start)
  local time = require("@std.time")
  local clock = setmetatable({ now = start or time.now(), monotonic = time.monotonic() }, Clock)
  local real = { now = time.now, monotonic = time.monotonic, sleep = time.sleep }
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
  return { entries = entries }
end

local function save_snapshots(path, source_file, data)
  local fs = require("@std.fs")
  local keys = {}
  for key in pairs(data.entries) do keys[#keys + 1] = key end
  table.sort(keys)
  -- The file's name only: snapshots are committed, paths differ.
  local lines = { ("-- Snapshots of %s (@std.test): compared on every run;"):format(source_file:match("[^/]*$")),
    "-- `luna test --update-snapshots` rewrites them.", "return {" }
  for _, key in ipairs(keys) do
    lines[#lines + 1] = ("[%q] = %s,"):format(key, long_bracket(data.entries[key]))
  end
  lines[#lines + 1] = "}"
  assert(fs.write(path, table.concat(lines, "\n") .. "\n", { parents = true }))
end

--- Compares `value` with its stored snapshot, in `__snapshots__/` next to the
--- test file. The first run stores it, and `luna test --update-snapshots`
--- rewrites the snapshots that differ. The text is the pretty dump of
--- @std.serialize: deterministic and readable. A test with several snapshots
--- numbers them, or names them with `name`.
---
--- # Examples
---
--- ```lua no-run
--- # local render_report, db ---@type any
--- test("report", function() test.snapshot(render_report(db)) end)
--- ```
---@param value any the value to compare
---@param name? string the snapshot's name, when a test has several
function test.snapshot(value, name)
  if not current_test then
    error("test.snapshot: only inside a test", 2)
  end
  local serialize = require("@std.serialize")
  current_test.snapshots = current_test.snapshots + 1
  local key = current_test.name .. (name and (" : " .. name)
    or (current_test.snapshots > 1 and (" #" .. current_test.snapshots) or ""))
  local ok, dumped = pcall(serialize.dump, value, { pretty = true })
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
  local diff = require("@std.text").diff(stored, text, { from = "snapshot", to = "value" })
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
