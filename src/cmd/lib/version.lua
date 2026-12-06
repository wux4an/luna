-- How luna says its version (internals/specs/build-info.md): the short line of
-- `luna version`, and the whole list of `luna version --verbose`. The fields come from
-- the generated header through luna.cmd.native.build.
local version = {}

---The short form: `0.2.0 creciente (3f9c2a1)`, `0.2.0 (3f9c2a1)` for a release, `0.2.0` without a commit.
---@param build {base: string, channel: string, commit: string}
---@return string line
function version.line(build)
  local parts = { build.base }
  if build.channel ~= "" then parts[#parts + 1] = build.channel end
  if build.commit ~= "" then parts[#parts + 1] = "(" .. build.commit:sub(1, 7) .. ")" end
  return table.concat(parts, " ")
end

---Every field, one per line, as `name: value` (the names are not translated: scripts read them).
---@param build {version: string, base: string, channel: string, commit: string, lua: string, llvm: string, target: string}
---@param backend_api integer
---@return string text
function version.verbose(build, backend_api)
  local function shown(value) return value ~= "" and value or "-" end
  local rows = {
    { "luna", version.line(build) },
    { "version", build.version },
    { "base", build.base },
    { "channel", shown(build.channel) },
    { "commit", shown(build.commit) },
    { "lua", build.lua },
    { "llvm", build.llvm },
    { "target", build.target },
    { "backend api", tostring(backend_api) },
  }
  local lines = {}
  for _, row in ipairs(rows) do lines[#lines + 1] = ("%-12s %s"):format(row[1] .. ":", row[2]) end
  return table.concat(lines, "\n")
end

return version
