-- The stamps of the build: small files in build/ that say what a tool or a
-- container produced, so that build.lua (which cannot hash 510 MB at every
-- run) and the tasks can tell when it changed.
local crypto = require("@std.crypto")
local fs = require("@std.fs")

local stamp = {}

---The sha256 of a file, read in chunks.
---@param path string
---@return string? hex
---@return string? message
function stamp.sha256_file(path)
  local file, err = fs.open(path)
  if not file then return nil, err end
  local hasher = crypto.hasher("sha256")
  while true do
    local chunk = file:read(1024 * 1024)
    if not chunk then break end
    hasher:update(chunk)
  end
  file:close()
  return hasher:digest()
end

---The host bundle's directory under lib/luna/host (its only entry).
---@return string? dir
function stamp.host_bundle()
  local found = fs.glob("lib/luna/host/*")
  table.sort(found)
  return found[1]
end

---Writes build/gen0.stamp: the sha256 of what defines gen 0 (the lock, the
---Dockerfile, the build script) and of the backend archive it produced.
function stamp.write_gen0()
  local parts = {}
  for _, file in ipairs({ "scripts/alpine.lock", "scripts/gen0/Dockerfile", "scripts/gen0/build.sh" }) do
    parts[#parts + 1] = file .. " " .. assert(stamp.sha256_file(file))
  end
  local bundle = assert(stamp.host_bundle(), "no host bundle in lib/luna/host: gen 0 did not finish")
  parts[#parts + 1] = "libluna_backend.a " .. assert(stamp.sha256_file(bundle .. "/libluna_backend.a"))
  assert(fs.mkdir("build", { parents = true }))
  assert(fs.write("build/gen0.stamp", table.concat(parts, "\n") .. "\n", { atomic = true }))
end

return stamp
