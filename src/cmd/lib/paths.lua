-- Paths as the user sees them: absolute paths shown relative to the current
-- directory (reports, test headers, diagnostics).
local fs = require("@std.fs")

local paths = {}

-- absolute path -> path relative to the current directory ("." for it,
-- "../x" above it)
function paths.from_cwd(path)
  local cwd = assert(fs.realpath("."))
  if path == cwd then
    return "."
  end
  if path:sub(1, #cwd + 1) == cwd .. "/" then
    return path:sub(#cwd + 2)
  end
  -- (Windows: the same directory may be spelled with its 8.3 names, RUNNER~1: the file system's own spelling is compared)
  local real = package.config:sub(1, 1) == "\\" and fs.realpath(path)
  if real and real ~= path then return paths.from_cwd(real) end
  local up, base = "", cwd
  while true do
    -- (an ancestor of the current directory is `..`s only; a path on another drive has no relative spelling)
    if path == base then return (up:gsub("/$", "")) end
    if path:sub(1, #base + 1) == base .. "/" or (base == "/" and path:sub(1, 1) == "/") then break end
    local parent = base:match("^(.*)/[^/]*$")
    if not parent or base:find("^%a:/?$") then return path end
    base = parent == "" and "/" or parent
    if base:find("^%a:$") then base = base .. "/" end
    up = up .. "../"
  end
  return up .. path:sub(base == "/" and 2 or (base:sub(-1) == "/" and #base + 1 or #base + 2))
end

---The first directory on the way from `base` down `relative` that is not
---a real directory: a link (to anywhere) or a file. What does not exist yet
---is fine (the caller makes it), and so is `base` itself: a command that
---writes under a path writes through none of the links of the path below.
---@param base string a directory
---@param relative string a path under it, `/`-separated
---@return string? path the first component that is a link or not a directory
function paths.link_in(base, relative)
  local current = base
  for part in relative:gmatch("[^/]+") do
    if part ~= "." then
      current = current .. "/" .. part
      local info = fs.lstat(current)
      if not info then return nil end
      if info.type ~= "dir" then return current end
    end
  end
  return nil
end

---The first link on the way from `base` down `relative`, or nil. A component
---that does not exist yet is not one, and neither is a file or a directory:
---this is the check of a write that must not go through a link, whatever
---it leads to.
---@param base string a directory
---@param relative string a path under it, `/`-separated
---@return string? path the first component that is a link
function paths.link_below(base, relative)
  local current = base
  for part in relative:gmatch("[^/]+") do
    if part ~= "." then
      current = current .. "/" .. part
      local info = fs.lstat(current)
      if not info then return nil end
      if info.type == "link" then return current end
    end
  end
  return nil
end

return paths
