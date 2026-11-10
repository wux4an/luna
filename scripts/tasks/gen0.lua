-- luna task gen0: gen 0 in the container (Alpine's static LLVM, LLD built from
-- source, the backend, the host bundle and the gen 0 compiler), then the stamp
-- build.lua checks. The container still uses xmake (the `in_gen0` half of
-- xmake.lua); the host needs docker only.
package.path = "./?.lua;" .. package.path
local docker = require("scripts.lib.docker")
local stamp = require("scripts.lib.stamp")

docker.run({ "sh", "scripts/gen0/build.sh" })
stamp.write_gen0()
print("gen 0 is ready: build/gen0.stamp")
