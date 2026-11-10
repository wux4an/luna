-- What `luna build` does with the files a build script installed
-- (internals/specs/repo-build.md, decision 18): a file whose content and mode
-- are already at the destination is not written again (the mtimes and the
-- cache keys of what reads it stay), and a file that an earlier run installed
-- in the same directory and this one does not is removed. luna removes only
-- what luna installed: the list of the earlier run is its own, in luna's cache.
local fs = require("@std.fs")
local internal = require("luna.internal")

local installs = {}

local CHUNK = 1024 * 1024

---Whether the file at `destination` has the content and the permissions of
---`source`. A link or anything but a regular file is never the same.
---@param source string
---@param destination string
---@return boolean same
function installs.same(source, destination)
  local want = fs.stat(source)
  local have = fs.lstat(destination)
  if not (want and have and have.type == "file" and want.type == "file") then return false end
  if want.size ~= have.size or want.mode ~= have.mode then return false end
  local a = fs.open(source)
  local b = fs.open(destination)
  if not (a and b) then
    if a then a:close() end
    if b then b:close() end
    return false
  end
  local same = true
  while same do
    local x, y = a:read(CHUNK), b:read(CHUNK)
    same = x == y
    if not x or not y then break end
  end
  a:close()
  b:close()
  return same
end

---The file where the destinations of the last run in `base` are listed.
---@param results string the project's results file (luna.cmd.build.script)
---@param base string the output directory
---@return string path
function installs.manifest_path(results, base)
  return ("%s/installed-%s.txt"):format(results:match("^(.*)/[^/]*$") or ".", internal.sha256(base):sub(1, 16))
end

---The destinations an earlier run installed.
---@param path string
---@return string[] destinations
function installs.load(path)
  local list = {}
  for line in (fs.read(path) or ""):gmatch("[^\n]+") do list[#list + 1] = line end
  return list
end

---Writes the destinations of this run.
---@param path string
---@param destinations string[]
function installs.save(path, destinations)
  local sorted = { unpack(destinations) }
  table.sort(sorted)
  fs.write(path, table.concat(sorted, "\n") .. "\n")
end

---What an earlier run installed and this one does not.
---@param earlier string[]
---@param now string[]
---@return string[] stale
function installs.stale(earlier, now)
  local kept, stale = {}, {}
  for _, dest in ipairs(now) do kept[dest] = true end
  for _, dest in ipairs(earlier) do
    if not kept[dest] then stale[#stale + 1] = dest end
  end
  return stale
end

return installs
