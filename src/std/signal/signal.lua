-- @std.signal: Unix signals handled from Lua (docs/specs/std-signal.md).
-- The C core only records a signal; its Lua handler runs at the next safe
-- point of the main thread (a debug hook, as lua.c does for SIGINT), so a
-- handler may do anything Lua code may.
local core = require("@std.signal.native")

---@class std.signal
local signal = {}

---@alias std.signal.name "INT"|"TERM"|"HUP"|"QUIT"|"USR1"|"USR2"|"WINCH"|"PIPE"|"ALRM"|"CHLD"|"CONT"|"TSTP"
---@alias std.signal.disposition fun(name: string)|"ignore"|"default"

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

---Installs `fn` as the handler of a signal and returns the previous
---disposition (a function, `"ignore"` or `"default"`). `fn` receives the
---signal's name and runs at the next safe point of the main thread; an
---error it raises propagates from the code it interrupted.
---
---```lua
---signal.on("INT", function() print("bye"); os.exit(130) end)
---```
---@param name std.signal.name a name, with or without "SIG"
---@param fn fun(name: string)
---@return std.signal.disposition previous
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
---```lua
---signal.ignore("PIPE") -- writes to a closed pipe fail instead of killing
---```
---@param name std.signal.name
---@return std.signal.disposition previous
function signal.ignore(name)
    local previous = current(name)
    core.ignore(name)
    return previous
end

---Restores the system's default action; returns the previous disposition.
---
---```lua
---signal.default("INT")
---```
---@param name std.signal.name
---@return std.signal.disposition previous
function signal.default(name)
    local previous = current(name)
    core.default(name)
    return previous
end

---Sets a disposition returned by `on`, `ignore` or `default`.
---
---```lua
---local previous = signal.on("INT", cleanup)
---signal.restore("INT", previous)
---```
---@param name std.signal.name
---@param disposition std.signal.disposition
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

---Sends a signal to this process. A handled one runs before the next
---statement.
---
---```lua
---signal.raise("USR1")
---```
---@param name std.signal.name
function signal.raise(name)
    core.raise(name)
end

---Runs the handlers of the signals received so far, now. Handlers run by
---themselves on the main thread; code that runs a long time inside a
---coroutine calls this to receive them there.
---
---```lua
---while working do step(); signal.dispatch() end
---```
function signal.dispatch()
    core.dispatch()
end

---The names `@std.signal` handles.
---
---```lua
---print(table.concat(signal.names(), " ")) --> INT TERM HUP ...
---```
---@return string[]
function signal.names()
    return core.names()
end

return signal
