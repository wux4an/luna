-- The seed (internals/specs/release-pipeline.md, phase 5): the release every later luna is built from, pinned in
-- scripts/seed.lock by sha256. gen 0 is the seed plus `luna task backend`: the seed's luna is the compiler, and the
-- backend luna links is made from Alpine's packages and LLVM's sources by that compiler (no docker). scripts/xmake/seed.lua
-- is this file's twin for xmake, which has no luna before gen 0.
local archive = require("@std.archive")
local env = require("@std.env")
local fs = require("@std.fs")
local backend = require("scripts.lib.backend")
local run = require("scripts.lib.run")
local stamp = require("scripts.lib.stamp")

local seed = {}

---scripts/seed.lock -> `{version, name, commit, arch = {[arch] = {url, sha256, bytes}}}`.
---@return table
function seed.lock()
  local result = { arch = {} }
  for line in assert(fs.lines("scripts/seed.lock")) do
    local f = {}
    for field in line:gsub("#.*", ""):gmatch("%S+") do f[#f + 1] = field end
    if f[1] == "version" or f[1] == "name" or f[1] == "commit" then
      result[f[1]] = f[2]
    elseif f[1] and f[4] then
      result.arch[f[1]] = { url = f[2], sha256 = f[3], bytes = tonumber(f[4]) }
    end
  end
  assert(result.version and next(result.arch), "scripts/seed.lock is incomplete")
  return result
end

---The seed's name for this machine's architecture (`amd64`, `arm64`, `rv64`).
---@return string
function seed.arch() return env.arch end

---Downloads the seed for this machine (checked by sha256) and unpacks it into `build/seed/`, unless that is current.
---@return string dir
function seed.fetch()
  local lock = seed.lock()
  local info = lock.arch[seed.arch()]
  if not info then run.die(("scripts/seed.lock has no seed for %s"):format(seed.arch())) end
  local dir = "build/seed"
  local mark = dir .. "/seed.stamp"
  local want = info.sha256 .. "\n"
  if fs.is_file(mark) and fs.is_file(dir .. "/luna") and fs.read(mark) == want then return dir end
  local file = ".downloads/seed/" .. info.url:match("[^/]*$")
  backend.download(info.url, info.sha256, file,
    "the seed " .. lock.name .. " (" .. lock.version .. ", " .. seed.arch() .. ")")
  assert(fs.remove(dir, { recursive = true }))
  -- (the tarball holds one directory)
  local report, err = archive.extract(file, dir, { strip = 1, max = 8 * 1024 * 1024 * 1024 })
  if not report then run.die("the seed does not unpack: " .. tostring(err)) end
  assert(fs.is_file(dir .. "/luna"), "the seed holds no luna")
  assert(fs.write(mark, want))
  print(("seed: %s %s in %s"):format(lock.name, lock.version, dir))
  return dir
end

---gen 0 from the seed: `build/gen0/{luna,clang,clang++}` (the seed's luna, which finds this tree's `lib/luna` from
---there) with the seed's target bundles and Clang's files in `lib/`, then the backend with `luna task backend`.
---@param opts? {jobs: integer?}
function seed.gen0(opts)
  opts = opts or {}
  local dir = seed.fetch()
  assert(fs.mkdir("build/gen0", { parents = true }))
  local want = assert(stamp.sha256_file(dir .. "/luna"))
  local have = fs.is_file("build/gen0/luna") and stamp.sha256_file("build/gen0/luna")
  if have ~= want then
    assert(fs.remove("build/gen0/luna"))
    assert(fs.copy(dir .. "/luna", "build/gen0/luna"))
  end
  for _, name in ipairs({ "clang", "clang++" }) do
    local link = "build/gen0/" .. name
    if fs.readlink(link) ~= "luna" then
      assert(fs.remove(link))
      assert(fs.symlink("luna", link))
    end
  end
  -- What the seed ships beside luna that a build needs and the backend task does not make: the target bundles and
  -- Clang's runtimes. A copy only when the seed changed.
  local mark = "build/gen0/seed.stamp"
  local sha = seed.lock().arch[seed.arch()].sha256 .. "\n"
  if not (fs.is_file(mark) and fs.read(mark) == sha and fs.is_dir("lib/luna/targets")) then
    for _, sub in ipairs({ "lib/luna/targets", "lib/clang" }) do
      assert(fs.remove(sub, { recursive = true }))
      assert(fs.mkdir(sub:match("^(.*)/[^/]*$"), { parents = true }))
      assert(fs.copy(dir .. "/" .. sub, sub, { recursive = true }))
    end
    assert(fs.write(mark, sha))
  end
  local cmd = { "build/gen0/luna", "task", "backend", "--", "--jobs", tostring(opts.jobs or env.get("LUNA_JOBS") or 2) }
  run.must(cmd)
end

return seed
