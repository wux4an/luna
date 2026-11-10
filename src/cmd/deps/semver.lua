-- Versions of git dependencies (internals/specs/dependencies.md): tags that are
-- semantic versions, with or without a leading `v` (`v1.2.0`, `1.2.0`), over
-- @std.semver; a requirement is Cargo's caret (`v1.2.0` is `>= 1.2.0, < 2.0.0`).
local semver = require("@std.semver")

local M = {}

---The semantic version of a tag (`v1.2.0` -> `1.2.0`), or nil when the tag is
---not one.
---@param tag string
---@return string?
function M.version(tag)
  if type(tag) ~= "string" then return nil end
  local text = tag:gsub("^v", "")
  if semver.valid(text) then return text end
  return nil
end

---The caret range of a version written as a tag, or nil, message.
---@param text string `v1.2.0` or `1.2.0`
---@return std.semver.range?
---@return string? message
function M.caret(text)
  local version = M.version(text)
  if not version then return nil, "not a semantic version" end
  local range, message = semver.range("^" .. version)
  return range, message
end

---Is the tag in the range? Pre-releases only through a requirement that names one.
---@param tag string
---@param range std.semver.range
---@return boolean
function M.satisfies(tag, range)
  local version = M.version(tag)
  return version ~= nil and range:test(version)
end

---Minus one, 0 or 1. A tag that is not a version is lower than any that is.
---@param a string?
---@param b string?
---@return integer
function M.compare(a, b)
  local va, vb = a and M.version(a), b and M.version(b)
  if va and vb then return semver.compare(va, vb) end
  if va then return 1 end
  if vb then return -1 end
  return 0
end

return M
