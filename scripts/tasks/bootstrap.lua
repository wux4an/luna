-- luna task bootstrap: self-hosting, GCC's three-stage compare. gen 1 is the luna
-- that runs this task (built by xmake or by `luna build`); gen 2 is what gen 1
-- builds, gen 3 what gen 2 builds, each with `luna build -o` and a cache of its
-- own (an object is cached by the compiler, so a shared cache would compare
-- nothing). Gen 2 and gen 3 must be byte for byte the same; then gen 3 runs
-- the quick tests. Only the `luna` of each generation is kept: a lib/luna next
-- to it would shadow the real one in the prefix discovery.
package.path = "./?.lua;" .. package.path
local fs = require("@std.fs")
local run = require("scripts.lib.run")
local stamp = require("scripts.lib.stamp")

local root = run.root()
local compiler = assert(fs.realpath(run.luna()))
if not fs.is_file("build/gen0.stamp") and #fs.glob("build/backend/*.stamp") == 0 then
  run.die("the backend is missing: run `luna task backend`, `luna task gen0` (or xmake)")
end

local hashes = {}
for gen = 2, 3 do
  local dir = root .. "/build/bootstrap/gen" .. gen
  assert(fs.remove(dir, { recursive = true }))
  assert(fs.mkdir(dir, { parents = true }))
  local cache = root .. "/build/bootstrap/cache" .. gen
  assert(fs.remove(cache, { recursive = true }))
  print(("gen %d: %s build -> %s/luna"):format(gen, compiler, dir))
  -- (the tree of the build, which luna installs beside the binary, goes to a scratch directory)
  local scratch = root .. "/build/bootstrap/out" .. gen
  assert(fs.remove(scratch, { recursive = true }))
  run.must({ compiler, "build", "-q", "-O", "speed", "-o", scratch }, { env = { LUNA_CACHE_DIR = cache } })
  assert(fs.rename(scratch .. "/luna", dir .. "/luna"))
  assert(fs.remove(scratch, { recursive = true }))
  assert(fs.remove(cache, { recursive = true }))
  compiler = dir .. "/luna"
  hashes[gen] = assert(stamp.sha256_file(compiler))
  print(("gen %d sha256 %s"):format(gen, hashes[gen]))
end
if hashes[2] ~= hashes[3] then run.die("self-hosting NOT reproducible: gen 2 != gen 3") end
print("fixed point: gen 2 == gen 3 byte for byte")

-- LUNA_BOOTSTRAP_NOTESTS=1 (CI, which runs the quick suites in other jobs): the fixed point only.
local env = require("@std.env")
if env.get("LUNA_BOOTSTRAP_NOTESTS") then os.exit(0) end

-- gen 3 runs the quick profile: every suite but the cross binaries (the compiler
-- suite already builds and runs cross programs).
run.must({ compiler, "run", "tests/run.lua", "quick" }, { env = { LUNA = compiler } })
