-- What each system's binaries cannot do yet (internals/specs/release-pipeline.md, phase 3b). Linux is the reference:
-- every native @std module runs there. The module names are those of the native cores a program requires (the first
-- part of `fs.native` is `fs`); a Lua module that needs an unsupported one is refused through it. The reasons are
-- data that `luna build` quotes (E0413) and the spec's table lists.
local platforms = {}

---Per system, the native modules a program for it cannot use yet, with the reason.
---@type table<string, table<string, string>>
platforms.UNSUPPORTED = {
  macos = {
    sandbox = "build.lua's sandbox is not ported (luna's host port, phase 5b)",
  },
  windows = {
    net = "sockets are the host port's next step: Winsock is not wired into @std.net yet (phase 5b)",
    sandbox = "build.lua's sandbox is not ported (luna's host port, phase 5b)",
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
