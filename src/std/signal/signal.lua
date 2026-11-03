-- Runs Lua functions when Unix signals arrive, and sends signals to this
-- process.
--
-- A handler runs at the next safe point of the main thread, so it may do
-- anything Lua code may. An error it raises propagates from the code it
-- interrupted. A signal that arrives during a sleep or a read runs its
-- handler when that call returns, and the read is not broken. In a
-- coroutine, a handler runs when the main thread runs again, or when
-- [`dispatch`] runs it there. `KILL` and `STOP` cannot be handled.
--
-- # Examples
--
-- ```lua
-- local signal = require("@std.signal")
-- local running = true
-- signal.on("INT", function() running = false end) -- Ctrl-C ends the loop
-- local steps = 0
-- while running do
--   steps = steps + 1
--   if steps == 3 then signal.raise("INT") end -- what Ctrl-C does
-- end
-- steps --> 3
-- # signal.default("INT")
-- ```
--
-- # Topics
--
-- ## Handling signals
-- - [`on`]
-- - [`ignore`]
-- - [`default`]
-- - [`restore`]
--
-- ## Sending and running
-- - [`raise`]
-- - [`dispatch`]
--
-- ## Names and dispositions
-- - [`names`]
-- - [`std.signal.name`]
-- - [`std.signal.disposition`]

-- Developer notes: a mixed module. Its C core (src/std/signal/native.c,
-- @std.signal.native) records the signals and sets the hook; the spec is
-- internals/specs/std-signal.md.
local core = require("@std.signal.native")

---@class std.signal
local signal = {}

---A signal name, with or without the `SIG` prefix.
---@alias std.signal.name
---| "INT"   # interrupt from the keyboard (Ctrl-C)
---| "TERM"  # termination request
---| "HUP"   # hangup, or a reload request by convention
---| "QUIT"  # quit from the keyboard, with a core dump
---| "USR1"  # signal for the program's own use
---| "USR2"  # signal for the program's own use
---| "WINCH" # change of the terminal's window size
---| "PIPE"  # write to a pipe with no reader
---| "ALRM"  # expiry of a timer
---| "CHLD"  # change of state in a child process
---| "CONT"  # continuation of a stopped process
---| "TSTP"  # stop request from the keyboard (Ctrl-Z)

---A signal's disposition: what [`on`], [`ignore`] and [`default`] return.
---
---[`restore`] sets a signal back to one.
---@alias std.signal.disposition
---| fun(name: string) # the handler that [`on`] installed
---| "ignore" # the ignored signal
---| "default" # the system's default action

-- The Lua handler of each signal this module installed.
local handlers = {}

local function current(name)
  local disposition = core.disposition(name)
  if disposition == "handler" then
    return handlers[name:gsub("^SIG", "")]
  end
  -- A disposition set elsewhere (another module's C handler) counts as
  -- the default: it is what restoring it would bring back.
  return disposition == "ignore" and "ignore" or "default"
end

---Installs `fn` as the handler of a signal; returns the previous disposition.
---
---`fn` gets the signal's name without `SIG`, such as `"INT"`, and runs at the next safe point of
---the main thread. A disposition that another module's C handler set reads as `"default"`.
---
---# Examples
---
---```lua
---local got
---signal.on("USR1", function(name) got = name end)
---signal.raise("USR1")
---got --> "USR1"
---# signal.default("USR1")
---```
---
---A second call returns the handler that it replaced:
---
---```lua
---signal.on("USR1", function() end) --> "default"
---type(signal.on("USR1", function() end)) --> "function"
---# signal.default("USR1")
---```
---
---# Raises
---
---Raises if `fn` is not a function, or if `name` is `KILL`, `STOP` or not a signal name.
---
---# Notes
---
---- Raises inside an `async.thread`: signals belong to the program's main state.
---@param name std.signal.name a name, with or without `SIG`
---@param fn fun(name: string) the function to run when the signal arrives, with its name
---@return std.signal.disposition previous what the signal was set to before
function signal.on(name, fn)
  if type(fn) ~= "function" then
    error(("bad argument #2 to 'on' (function expected, got %s)"):format(type(fn)), 2)
  end
  local previous = current(name)
  core.handle(name, fn)
  handlers[(name:gsub("^SIG", ""))] = fn
  return previous
end

---Ignores a signal; returns the previous disposition.
---
---An ignored signal has no effect. With `PIPE` ignored, a write to a closed pipe fails with an error
---instead of ending the program.
---
---# Examples
---
---```lua
---signal.ignore("PIPE") --> "default"
---# signal.default("PIPE")
---```
---
---# Raises
---
---Raises if `name` is `KILL`, `STOP` or not a signal name.
---
---# Notes
---
---- Raises inside an `async.thread`: signals belong to the program's main state.
---@param name std.signal.name a name, with or without `SIG`
---@return std.signal.disposition previous what the signal was set to before
function signal.ignore(name)
  local previous = current(name)
  core.ignore(name)
  return previous
end

---Restores the default action of a signal; returns the previous disposition.
---
---The default action of `INT`, `TERM` and `USR1` ends the program. After this call, the signal ends the
---program again, unless it is ignored or handled.
---
---# Examples
---
---```lua
---signal.on("USR1", function() end)
---type(signal.default("USR1")) --> "function"
---```
---
---# Raises
---
---Raises if `name` is `KILL`, `STOP` or not a signal name.
---
---# Notes
---
---- Raises inside an `async.thread`: signals belong to the program's main state.
---@param name std.signal.name a name, with or without `SIG`
---@return std.signal.disposition previous what the signal was set to before
function signal.default(name)
  local previous = current(name)
  core.default(name)
  return previous
end

---Sets a signal to a disposition that [`on`], [`ignore`] or [`default`] returned.
---
---A function is installed as the signal's handler. `"ignore"` and `"default"` set the signal's action.
---
---# Examples
---
---A handler that [`on`] replaced comes back with `restore`:
---
---```lua
---local hits = 0
---signal.on("USR1", function() hits = hits + 1 end)
---local previous = signal.on("USR1", function() hits = hits + 100 end)
---signal.restore("USR1", previous)
---signal.raise("USR1")
---hits --> 1
---# signal.default("USR1")
---```
---
---# Raises
---
---Raises if `disposition` is not a function, `"ignore"` or `"default"`, or if `name` is `KILL`, `STOP`
---or not a signal name.
---
---# Notes
---
---- Raises inside an `async.thread`: signals belong to the program's main state.
---@param name std.signal.name a name, with or without `SIG`
---@param disposition std.signal.disposition what [`on`], [`ignore`] or [`default`] returned
function signal.restore(name, disposition)
  if type(disposition) == "function" then
    signal.on(name, disposition)
  elseif disposition == "ignore" then
    core.ignore(name)
  elseif disposition == "default" then
    core.default(name)
  else
    error(("bad argument #2 to 'restore' (function, \"ignore\" or \"default\" expected, got %s)"):format(
      tostring(disposition)), 2)
  end
end

---Sends a signal to this process; a handler for it runs before the next statement.
---
---Without a handler, the default action of the signal applies: `TERM` ends the program.
---
---# Examples
---
---```lua
---local seen = 0
---signal.on("USR2", function() seen = seen + 1 end)
---signal.raise("USR2")
---signal.raise("USR2")
---seen --> 2
---# signal.default("USR2")
---```
---
---# Raises
---
---Raises if `name` is `KILL`, `STOP` or not a signal name.
---@param name std.signal.name a name, with or without `SIG`
function signal.raise(name)
  core.raise(name)
end

---Runs the handlers of the signals received so far, now.
---
---Handlers normally run on the main thread by themselves. A coroutine that runs for a long time calls
---this to run its pending handlers inside itself.
---
---# Examples
---
---```lua
---local got
---signal.on("USR1", function(name) got = name end)
---coroutine.wrap(function()
---  signal.raise("USR1")
---  signal.dispatch()
---  got --> "USR1"
---end)()
---# signal.default("USR1")
---```
---
---# Notes
---
---- Signals run in the order of [`names`]; one received twice before its handler runs runs it once.
---- Raises inside an `async.thread`: signals belong to the program's main state.
function signal.dispatch()
  core.dispatch()
end

---Returns the names of the signals this module handles, in the order their handlers run.
---
---Each call returns a fresh table, so changing it does not change the module.
---
---# Examples
---
---```lua
---table.concat(signal.names(), " ") --> "INT TERM HUP QUIT USR1 USR2 WINCH PIPE ALRM CHLD CONT TSTP"
---```
---@return string[] names
function signal.names()
  return core.names()
end

return signal
