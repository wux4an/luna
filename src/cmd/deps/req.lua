-- Requirements on a dependency (internals/specs/dependencies.md): what `Luna.toml`'s
-- `[dependencies]` values and a package's own requirements say. A candidate is
-- `{version = tag, commit = hash}`.
local names = require("luna.cmd.deps.names")
local gitver = require("luna.cmd.deps.semver")
local t = require("luna.cmd.lib.i18n")

local req = {}

---Parses a requirement.
---@param value string|{version?: string, commit?: string}
---@return table? requirement `{text, commit?, range?}`
---@return string? message
function req.parse(value)
  if type(value) == "table" then
    local keys = 0
    for _ in pairs(value) do keys = keys + 1 end
    if keys ~= 1 or (value.version == nil and value.commit == nil) then
      return nil, t("a table needs exactly one of version and commit")
    end
    if value.commit ~= nil then
      if type(value.commit) ~= "string" or not names.is_commit(value.commit) then
        return nil, t("commit must be 7 to 40 hexadecimal digits")
      end
      return { text = value.commit:lower(), commit = value.commit:lower() }
    end
    value = value.version
  end
  if type(value) ~= "string" then return nil, t("must be a string") end
  -- (a requirement is written into Luna.toml and Luna.lock as a quoted string)
  if value:find('[%c"\\\127]') then return nil, t("must not contain control characters, quotes or backslashes") end
  local range = gitver.caret(value)
  if not range then return nil, t("must be a version tag such as v1.2.0 (or a table with commit)") end
  return { text = value, range = range }
end

---Does the candidate satisfy the requirement?
---@param r table
---@param candidate {version?: string, commit?: string}
---@return boolean
function req.satisfied(r, candidate)
  if r.commit then return candidate.commit ~= nil and candidate.commit:sub(1, #r.commit) == r.commit end
  return candidate.version ~= nil and gitver.satisfies(candidate.version, r.range)
end

---Minus one, 0 or 1: the order of two candidates.
---@param a {version?: string}
---@param b {version?: string}
---@return integer
function req.compare(a, b)
  return gitver.compare(a.version, b.version)
end

---How a requirement reads in a message.
---@param r table
---@return string
function req.describe(r)
  if r.commit then return "commit " .. r.commit end
  return "^" .. (gitver.version(r.text) or r.text)
end

---The value as `Luna.toml` writes it: a quoted string or an inline table.
---@param r table
---@return string
function req.to_toml(r)
  if r.commit then return ('{ commit = "%s" }'):format(r.commit) end
  return ('"%s"'):format(r.text)
end

return req
