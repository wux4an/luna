-- What each system's binaries cannot do yet (internals/specs/release-pipeline.md, phase 3b). Linux is the reference:
-- every native @std module runs there. The module names are those of the native cores a program requires (the first
-- part of `fs.native` is `fs`); a Lua module that needs an unsupported one is refused through it. The reasons are
-- data that `luna build` quotes (E0413) and the spec's table lists.
local platforms = {}

local EPOLL = "its event loop is epoll's (macOS has kqueue: the host port, phase 5b)"

---Per system, the native modules a program for it cannot use yet, with the reason.
---@type table<string, table<string, string>>
platforms.UNSUPPORTED = {
  macos = {
    async = EPOLL,
    net = "it waits through @std.async, which has no event loop here yet",
    sandbox = "build.lua's sandbox is not ported (luna's host port, phase 5b)",
  },
  windows = {
    signal = "Windows has no POSIX signals (the console's events are the host port, phase 5b)",
    process = "it spawns with posix_spawn and waits on pidfds; CreateProcess is the host port (phase 5b)",
    tty = "it needs termios; the console API is the host port (phase 5b)",
    sandbox = "build.lua's sandbox is not ported (luna's host port, phase 5b)",
    async = "its event loop is epoll's (IOCP is the host port, phase 5b)",
    net = "it waits through @std.async, which has no event loop here yet",
  },
}

---Why a native module cannot be used by programs for `system` (nil when it can).
---@param system string? `linux`, `macos` or `windows`; nil is Linux
---@param module string the name of a native core, as the resolver lists it (`fs.native`, `net`)
---@return string? reason
function platforms.unsupported(system, module)
  local list = platforms.UNSUPPORTED[system or "linux"]
  return list and list[module:match("^[^.]+")] or nil
end

return platforms
