-- luna task gen0 [-- --docker]: gen 0, the compiler and the backend luna is built with
-- (internals/specs/release-pipeline.md, phase 5). By default it is the seed (scripts/seed.lock: the release Alba)
-- and `luna task backend`, with no docker; `--docker` builds it from nothing in the container instead (Alpine's static
-- LLVM, LLD built from source, the backend, the host bundle and the gen 0 compiler: scripts/gen0/, which still uses
-- xmake for its half of xmake.lua), then writes the stamp build.lua checks.
package.path = "./?.lua;" .. package.path
local run = require("scripts.lib.run")

local docker = false
for _, word in ipairs(arg) do
  if word == "--docker" then
    docker = true
  else
    run.die("gen0: unknown argument " .. word)
  end
end

if docker then
  require("scripts.lib.docker").run({ "sh", "scripts/gen0/build.sh" })
  require("scripts.lib.stamp").write_gen0()
  print("gen 0 is ready (docker): build/gen0.stamp")
else
  require("scripts.lib.seed").gen0()
  print("gen 0 is ready (seed): build/gen0/luna")
end
