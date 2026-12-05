-- Runs Lua code in a separate Lua state, with limits, and gives the results back as data.
--
-- A *box* is a Lua state of its own: its globals, its `package.loaded` and its memory are its own, and
-- code in it never reaches the program's values. Every value that crosses is copied. A box that runs out
-- of memory, loops forever or raises comes back as `nil, message, code`, and the program goes on. Use it
-- for code you do not trust (plugins, configuration written in Lua, a calculator) or to keep a person's
-- code apart from yours, as luna's REPL does.
--
-- Inside a box there are Lua's base functions, `string`, `table`, `math` and `coroutine`, the `os` and
-- `io` libraries when the box may have them, and `require` for the @std modules the box is given. There is
-- never `debug`, `string.dump`, `os.exit` or a way to load bytecode. The modules of @std that a box
-- requires are real: a box that may require `@std.fs` can write files. Give a box only the modules it
-- needs. In a program built with `luna build`, a module a box requires from a string is there only if the
-- program requires it by name too, because the build finds modules by reading the program's code.
--
-- # Limits
--
-- The `instructions`, `timeout` and `memory` limits, and [`std.sandbox.Box:interrupt`], are looked at
-- between VM instructions (and while a task of the box waits). A single long C call is reached only when
-- it returns: a catastrophic Lua pattern (`("a"):rep(100000):find(".-.-.-.-b")`), a huge `string.rep` or
-- `table.concat` runs to its end, however short the limits are. A program that must stay in control puts
-- the box where it can be ended from outside (`luna repl` ends with a second Ctrl-C). The box has no
-- `newproxy` and no way to a userdata's metatable, because a Lua finalizer runs with the limits off.
--
-- # Examples
--
-- ```lua
-- local sandbox = require("@std.sandbox")
-- local box = sandbox.new({ instructions = 1000000, memory = 64 * 1024 * 1024 })
-- box:run("return 1 + 2") --> 3
-- local ok, message, code = box:run("while true do end")
-- ok --> nil
-- code --> "instructions"
-- box:run("return 'the box is usable still'") --> "the box is usable still"
-- box:close()
-- ```
--
-- # Topics
--
-- ## Making and closing
-- - [`new`]
-- - [`std.sandbox.Box`]
-- - [`std.sandbox.Options`]
-- - [`std.sandbox.Function`]

-- Developer notes: a mixed module. The state, the limits and the copying are in its C core
-- (src/std/sandbox/native.c, @std.sandbox.native); what runs inside a box is internal/boot.lua, sent to the
-- new state as bytecode. The spec is internals/specs/std-sandbox.md.
local int64 = require("@std.int64") -- values of this type cross, so it is loaded (and linked in a binary)
local boot = require("@std.sandbox.internal.boot")
local core = require("@std.sandbox.native")

local boot_bytecode = string.dump(boot)

-- Never called: the box requires @std.async when it waits (pump, wait_readable), and a binary links the
-- modules its program requires by name.
local function linked() return require("@std.async") end
local _ = { int64, linked }

---@class std.sandbox
local sandbox = {}

---What a call of a box can be told to do.
---@class std.sandbox.Options
---@field std? string[] the @std modules code in the box may require, such as `{"json", "fmt"}`; every module when nil
---@field path? boolean `true`: code in the box may require modules from the program's `package.path` (default `false`)
---@field internal? string[] internal parts of @std modules the box may require, such as `{"bridge.internal.server"}`: for @std's own code, which runs a part of itself in a box (default: none); only `<module>.internal.<part>` names are accepted, so the list cannot widen `std`
---@field os? boolean whether the box has `os` and `io` (default: `true` when `path` is `true` or `std` is nil or lists `"fs"`)
---@field memory? number the bytes the box may hold (default: no limit)
---@field instructions? number the VM instructions a call may run (default: no limit)
---@field timeout? number the seconds a call may take (default: no limit)
---@field globals? table<string, any> data copied into the box's globals
---@field name? string the chunk name of the code run in the box (default `"=sandbox"`)

---A function of a box. Calling it runs it inside the box, under the box's limits; its results are copied
---out. A call that fails returns `nil, message, code`, as [`std.sandbox.Box:run`] does. A function that
---returns a function returns another `std.sandbox.Function`.
---
---A `Function` keeps its box alive. When its box is closed, calling it returns `nil, message, "closed"`.
---@class std.sandbox.Function
---@overload fun(...: any): any, ...
local Function = {}
local _ = Function

local OPTIONS = {
  std = true, internal = true, path = true, os = true, memory = true, instructions = true, timeout = true, globals = true, name = true,
}

local function check_options(opts)
  if opts == nil then return {} end
  if type(opts) ~= "table" then
    error(("bad argument #1 to 'new' (table expected, got %s)"):format(type(opts)), 3)
  end
  for key in pairs(opts) do
    if not OPTIONS[key] then error(("sandbox.new: unknown option '%s'"):format(tostring(key)), 3) end
  end
  for _, key in ipairs({ "memory", "instructions", "timeout" }) do
    local value = opts[key]
    if value ~= nil and (type(value) ~= "number" or value ~= value or value <= 0) then
      error(("sandbox.new: option '%s' must be a positive number"):format(key), 3)
    end
  end
  if opts.std ~= nil then
    if type(opts.std) ~= "table" then error("sandbox.new: option 'std' must be a list of module names", 3) end
    for _, name in ipairs(opts.std) do
      if type(name) ~= "string" then error("sandbox.new: option 'std' must be a list of module names", 3) end
    end
  end
  if opts.internal ~= nil then
    if type(opts.internal) ~= "table" then error("sandbox.new: option 'internal' must be a list of module names", 3) end
    for _, name in ipairs(opts.internal) do
      if type(name) ~= "string" then error("sandbox.new: option 'internal' must be a list of module names", 3) end
      if not name:gsub("^@?std%.", ""):match("^[%w_]+%.internal%.[%w_.]+$") then
        error(
          ("sandbox.new: option 'internal' lists only internal parts of @std modules (such as 'bridge.internal.server'), not '%s'")
          :format(name), 3)
      end
    end
  end
  for _, key in ipairs({ "path", "os" }) do
    if opts[key] ~= nil and type(opts[key]) ~= "boolean" then
      error(("sandbox.new: option '%s' must be a boolean"):format(key), 3)
    end
  end
  if opts.globals ~= nil and type(opts.globals) ~= "table" then
    error("sandbox.new: option 'globals' must be a table", 3)
  end
  if opts.name ~= nil and type(opts.name) ~= "string" then error("sandbox.new: option 'name' must be a string", 3) end
  return opts
end

-- Does a box with this list of modules get `os` and `io` by default?
local function wants_files(opts)
  if opts.path then return true end
  if opts.std == nil then return true end
  for _, name in ipairs(opts.std) do
    if name:gsub("^@?std%.", "") == "fs" then return true end
  end
  return false
end

---A box: a Lua state of its own that runs code under limits.
---@class std.sandbox.Box
---@field private handle std.sandbox.Handle
---@field private name string
local Box = {}
Box.__index = Box

---Makes a new box.
---
---A bad option raises. `nil, message, "memory"` is returned when the state cannot be made.
---
---# Examples
---
---```lua
---local box = sandbox.new({ std = { "json" }, globals = { name = "luna" } })
---box:run("return name, require('@std.json').encode({1, 2})") --> "luna"
---box:close()
---```
---
---# Errors
---
---Returns `nil, message, code`:
---
---- `memory`: the state could not be made (or the options' `memory` is smaller than a new box).
---- `invalid`: a value of `globals` cannot be copied into the box.
---@param opts? std.sandbox.Options
---@return std.sandbox.Box|nil box
---@return string? message
---@return string? code
function sandbox.new(opts)
  opts = check_options(opts)
  local use_os = opts.os
  if use_os == nil then use_os = wants_files(opts) end
  local handle, message, code = core.new(boot_bytecode, {
    memory = opts.memory,
    instructions = opts.instructions,
    timeout = opts.timeout,
  }, { std = opts.std, internal = opts.internal, path = opts.path or false, os = use_os })
  if not handle then return nil, message, code end
  local box = setmetatable({ handle = handle, name = opts.name or "=sandbox" }, Box)
  if opts.globals then
    for key, value in pairs(opts.globals) do
      local ok, set_message, set_code = box:set(key, value)
      if not ok then
        box:close()
        return nil, set_message, set_code
      end
    end
  end
  return box
end

---Compiles `code` as a chunk and calls it with `...`. Returns its results, copied out.
---
---Failures return `nil, message, code`:
---
---- `syntax`: the code does not compile.
---- `runtime`: the code raised; the message is the error with its traceback inside the box. An error
---  that is a table comes out as that table (as `message`) when it can cross.
---- `memory`, `instructions`, `timeout`, `interrupted`: a limit stopped the call (see [`sandbox.new`]).
---  The box stays usable.
---- `invalid`: a value could not cross.
---
---# Examples
---
---```lua
---local box = sandbox.new()
---box:run("return ... * 2", 21) --> 42
---box:run("x = (x or 0) + 1") -- the box's globals stay between calls
---box:run("return x") --> 1
---local ok, message, code = box:run("error('boom')")
---ok --> nil
---code --> "runtime"
---box:close()
---```
---@param code string Lua source text
---@param ... any arguments for the chunk, copied in
---@return any ... the results, or `nil, message, code`
function Box:run(code, ...)
  if type(code) ~= "string" then
    error(("bad argument #1 to 'run' (string expected, got %s)"):format(type(code)), 2)
  end
  return self.handle:call("run", code, self.name, ...)
end

---Compiles `code` and returns it as a [`std.sandbox.Function`]: each call of that object runs inside
---the box, under the box's limits.
---
---Returns `nil, message, "syntax"` when the code does not compile.
---
---# Examples
---
---```lua
---local box = sandbox.new()
---local fn = box:load("local a, b = ... return a + b")
---fn(2, 3) --> 5
---box:close()
---```
---@param code string Lua source text
---@param name? string the chunk's name (default: the box's)
---@return std.sandbox.Function|nil fn
---@return string? message
---@return string? code
function Box:load(code, name)
  if type(code) ~= "string" then
    error(("bad argument #1 to 'load' (string expected, got %s)"):format(type(code)), 2)
  end
  return self.handle:call("load", code, name or self.name)
end

---Sets a global of the box. The value is copied in.
---
---Returns `true`, or `nil, message, "invalid"` when the value cannot cross.
---
---# Examples
---
---```lua
---local box = sandbox.new()
---box:set("config", { debug = true })
---box:run("return config.debug") --> true
---box:close()
---```
---@param name string the global's name
---@param value any
---@return true|nil ok
---@return string? message
---@return string? code
function Box:set(name, value)
  if type(name) ~= "string" then
    error(("bad argument #1 to 'set' (string expected, got %s)"):format(type(name)), 2)
  end
  local ok, message, code = self.handle:call("set", name, value)
  if ok == nil and code then return nil, message, code end
  return true
end

---Reads a global of the box. The value is copied out; a function comes out as a
---[`std.sandbox.Function`].
---
---# Examples
---
---```lua
---local box = sandbox.new()
---box:run("answer = {42}")
---box:get("answer")[1] --> 42
---box:close()
---```
---@param name string the global's name
---@return any value
---@return string? message
---@return string? code
function Box:get(name)
  if type(name) ~= "string" then
    error(("bad argument #1 to 'get' (string expected, got %s)"):format(type(name)), 2)
  end
  return self.handle:call("get", name)
end

---Stops the call that is running, at its next instruction, with the code `"interrupted"`.
---
---It is safe to call from a handler of [`@std.signal`], which runs while a call of the box runs, and
---from anywhere else the program runs code at the same time. Without a running call it does nothing.
---
---# Examples
---
---```lua no-run
---local signal = require("@std.signal")
---# local box ---@type std.sandbox.Box
---signal.on("INT", function() box:interrupt() end)
---local ok, message, code = box:run("while true do end") --> nil, ..., "interrupted"
---```
function Box:interrupt()
  self.handle:interrupt()
end

---Returns the bytes the box's state holds.
---
---# Examples
---
---```lua
---local box = sandbox.new()
---box:memory() > 0 --> true
---box:close()
---```
---@return number bytes
function Box:memory()
  return self.handle:memory()
end

---Runs the box's tasks (see [`@std.async`]) that are ready, and returns how many tasks are still alive.
---
---A task a call of the box left behind runs when the box waits. `pump` makes it wait for you: with
---`timeout` it also waits for tasks that sleep or wait for descriptors, up to `timeout` seconds or until
---no task is alive. The box's `timeout` limit does not count this wait; its other limits do, and
---[`std.sandbox.Box:interrupt`] stops it. A program that keeps the box's tasks running while it waits
---for something else (a prompt) uses this and [`std.sandbox.Box:wait_readable`].
---
---Returns `nil, message, code` as [`std.sandbox.Box:run`] does when a limit stops it.
---
---# Examples
---
---```lua
---local box = sandbox.new()
---box:run([[
---  local async = require("@std.async")
---  done = false
---  async.spawn(function() async.sleep(0.01) done = true end)
---]])
---box:pump(1) --> 0
---box:get("done") --> true
---box:close()
---```
---@param timeout? number seconds to wait for tasks that are not ready (default 0: only the ready ones)
---@return number|nil alive the tasks still alive
---@return string? message
---@return string? code
function Box:pump(timeout)
  if timeout == nil then timeout = 0 end
  if type(timeout) ~= "number" or timeout ~= timeout or timeout < 0 then
    error(("bad argument #1 to 'pump' (seconds expected, got %s)"):format(tostring(timeout)), 2)
  end
  return self.handle:wait_call("pump", timeout)
end

---Runs the box's tasks until the descriptor `fd` can be read, and returns `true`.
---
---The tasks keep running while the program waits for `fd`, so what they print or do goes on while the
---program waits for a key or for a socket. The box's `timeout` limit does not count this wait.
---
---Returns `nil, message, "timeout"` when `fd` is not readable in `timeout` seconds,
---`nil, message, "interrupted"` when [`std.sandbox.Box:interrupt`] stops it, and the other codes of
---[`std.sandbox.Box:run`] when a limit stops it.
---
---# Examples
---
---```lua no-run
---# local box ---@type std.sandbox.Box
---local ok, message, code = box:wait_readable(0, 0.1) -- standard input
---```
---@param fd integer the descriptor of a socket or a pipe
---@param timeout? number seconds to wait; waits without a limit when nil
---@return true|nil ok
---@return string? message
---@return string? code
function Box:wait_readable(fd, timeout)
  if type(fd) ~= "number" then
    error(("bad argument #1 to 'wait_readable' (a descriptor expected, got %s)"):format(type(fd)), 2)
  end
  if timeout ~= nil and (type(timeout) ~= "number" or timeout ~= timeout or timeout < 0) then
    error(("bad argument #2 to 'wait_readable' (seconds expected, got %s)"):format(tostring(timeout)), 2)
  end
  return self.handle:wait_call("wait_readable", fd, timeout)
end

---Frees the box's state. Calling its methods raises afterwards; closing again does nothing. A box is
---closed when it is collected too.
---
---# Examples
---
---```lua
---local box = sandbox.new()
---box:close()
---box:close() -- nothing happens
---```
function Box:close()
  self.handle:close()
end

return sandbox
