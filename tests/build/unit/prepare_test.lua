-- scripts/lib/deps.lua (luna task prepare): fetches an archive of a lock, checks its
-- sha256, installs the files it names, and does nothing when the stamp is current.
-- It runs in a scratch root, as a child of luna, with the archive read from a file.
local archive = require("@std.archive")
local crypto = require("@std.crypto")
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")

local LUNA = os.getenv("LUNA") or assert(env.executable())
local REPO = assert(fs.absolute("."))

local function scratch(sha_override)
  local dir = assert(fs.realpath(assert(fs.temp_dir({ prefix = "luna-prepare-" }))))
  assert(fs.mkdir(dir .. "/pkg/x-1/src", { parents = true }))
  assert(fs.write(dir .. "/pkg/x-1/src/a.c", "int a;\n"))
  assert(fs.write(dir .. "/pkg/x-1/src/b.h", "#define B 1\n"))
  assert(fs.write(dir .. "/pkg/x-1/LICENSE", "MIT\n"))
  assert(fs.write(dir .. "/config.h", "#define CONFIG 1\n"))
  assert(archive.create(dir .. "/x.tar.gz", { dir .. "/pkg/x-1" }, { base = dir .. "/pkg" }))
  local sha = sha_override or crypto.sha256(assert(fs.read(dir .. "/x.tar.gz")))
  assert(fs.mkdir(dir .. "/scripts", { parents = true }))
  assert(fs.write(dir .. "/scripts/deps.lock", ([[
[x]
version = "1"
url     = "file://%s/x.tar.gz"
sha256  = "%s"
license = "MIT"
root    = "x-1"
dest    = "deps/x-1"
files   = ["LICENSE", "src/*.c => .", "src/*.h => inc"]
overlay = ["config.h => inc/config.h"]
]]):format(dir, sha)))
  assert(fs.write(dir .. "/fetch.lua", ([[
package.path = "%s/?.lua;" .. package.path
local deps = require("scripts.lib.deps")
deps.fetcher = function(url) return require("@std.fs").read((url:gsub("^file://", ""))) end
deps.fetch()
print("done")
]]):format(REPO)))
  return dir
end

local function fetch(dir)
  return assert(process.run({ LUNA, "run", "fetch.lua" }, { cwd = dir, clear_env = true, stderr = "stdout" }))
end

test("fetches, installs the named files, applies the overlay and stamps", function()
  local dir = scratch()
  local r = fetch(dir)
  test.eq(r.code, 0, r.stdout)
  test.eq(fs.read(dir .. "/deps/x-1/LICENSE"), "MIT\n")
  test.eq(fs.read(dir .. "/deps/x-1/a.c"), "int a;\n")
  test.eq(fs.read(dir .. "/deps/x-1/inc/b.h"), "#define B 1\n")
  test.eq(fs.read(dir .. "/deps/x-1/inc/config.h"), "#define CONFIG 1\n")
  test.ok(fs.is_file(dir .. "/build/deps/x.stamp"))
  -- a current stamp leaves the tree alone (a file edited by hand stays), the overlay is applied again
  assert(fs.write(dir .. "/deps/x-1/a.c", "edited\n"))
  assert(fs.write(dir .. "/config.h", "#define CONFIG 2\n"))
  r = fetch(dir)
  test.eq(r.code, 0, r.stdout)
  test.eq(fs.read(dir .. "/deps/x-1/a.c"), "edited\n")
  test.eq(fs.read(dir .. "/deps/x-1/inc/config.h"), "#define CONFIG 2\n")
  fs.remove(dir, { recursive = true })
end)

test("a wrong sha256 is refused and nothing is installed or kept", function()
  local dir = scratch(("0"):rep(64))
  local r = fetch(dir)
  test.eq(r.code, 1, r.stdout)
  test.ok(r.stdout:find("scripts/deps.lock says", 1, true), r.stdout)
  test.ok(not fs.exists(dir .. "/deps/x-1"))
  test.ok(not fs.exists(dir .. "/.downloads/deps/x-1.tar.gz"))
  test.ok(not fs.exists(dir .. "/build/deps/x.stamp"))
  fs.remove(dir, { recursive = true })
end)

test("changing what the lock installs installs again", function()
  local dir = scratch()
  test.eq(fetch(dir).code, 0)
  local lock = assert(fs.read(dir .. "/scripts/deps.lock")):gsub('"LICENSE", ', "")
  assert(fs.write(dir .. "/scripts/deps.lock", lock))
  test.eq(fetch(dir).code, 0)
  test.ok(not fs.exists(dir .. "/deps/x-1/LICENSE"))
  fs.remove(dir, { recursive = true })
end)

test("a fetch that fails is retried until it succeeds or the attempts end", function()
  local dir = scratch()
  assert(fs.write(dir .. "/fetch.lua", ([[
package.path = "%s/?.lua;" .. package.path
local deps = require("scripts.lib.deps")
local fs = require("@std.fs")
deps.fetch_wait = function() end
deps.fetch_attempts = 3
local calls = 0
deps.fetcher = function(url)
  calls = calls + 1
  if calls < 3 then return nil, "http2: the server reset the stream" end
  return fs.read((url:gsub("^file://", "")))
end
deps.fetch()
print("done " .. calls)
]]):format(REPO)))
  local r = fetch(dir)
  test.eq(r.code, 0, r.stdout)
  test.ok(r.stdout:find("trying again, attempt 2 of 3", 1, true), r.stdout)
  test.eq(tonumber(r.stdout:match("done (%d+)")), 3)
  test.ok(fs.is_file(dir .. "/build/deps/x.stamp"))
  -- a fetch that never succeeds ends with the last message and installs nothing:
  -- a fresh scratch, the first one has the dependency already installed
  fs.remove(dir, { recursive = true })
  dir = scratch()
  assert(fs.write(dir .. "/fetch.lua", ([[
package.path = "%s/?.lua;" .. package.path
local deps = require("scripts.lib.deps")
deps.fetch_wait = function() end
deps.fetch_attempts = 2
local calls = 0
deps.fetcher = function()
  calls = calls + 1
  return nil, ("tls.connect: timeout (%%d)"):format(calls)
end
deps.fetch()
print("done")
]]):format(REPO)))
  r = fetch(dir)
  test.eq(r.code, 1, r.stdout)
  test.ok(r.stdout:find("tls.connect: timeout (2)", 1, true), r.stdout)
  test.ok(not fs.is_file(dir .. "/build/deps/x.stamp"))
  fs.remove(dir, { recursive = true })
end)

test("a .tar.bz2 archive is unpacked in Lua (bzip2 has no @std module)", function()
  local dir = scratch()
  -- the fixture: the same tree packed by bzip2 (tests/build/unit/prepare_data/x.tar.bz2)
  local bz2 = assert(fs.read("tests/build/unit/prepare_data/x.tar.bz2"))
  assert(fs.write(dir .. "/x.tar.bz2", bz2))
  local lock = assert(fs.read(dir .. "/scripts/deps.lock"))
    :gsub("x%.tar%.gz", "x.tar.bz2")
    :gsub('sha256  = "%w+"', ('sha256  = "%s"'):format(crypto.sha256(bz2)))
  assert(fs.write(dir .. "/scripts/deps.lock", lock))
  local r = fetch(dir)
  test.eq(r.code, 0, r.stdout)
  test.eq(fs.read(dir .. "/deps/x-1/a.c"), "int a;\n")
  fs.remove(dir, { recursive = true })
end)

test("bzip2: what is damaged or truncated is an error, never garbage", function()
  package.path = "./?.lua;" .. package.path
  local bzip2 = require("scripts.lib.bzip2")
  local data = assert(fs.read("tests/build/unit/prepare_data/x.tar.bz2"))
  assert(bzip2.decompress(data))
  test.eq((bzip2.decompress("nope")), nil)
  test.eq((bzip2.decompress(data:sub(1, #data - 12))), nil)
  local damaged = data:sub(1, 40) .. string.char((data:byte(41) + 1) % 256) .. data:sub(42)
  test.eq((bzip2.decompress(damaged)), nil)
end)
