-- luna task bundle -- <arch>: a target bundle from Alpine's packages, in the
-- container: x86_64 (default), aarch64, riscv64…
package.path = "./?.lua;" .. package.path
local docker = require("scripts.lib.docker")

docker.run({ "sh", "scripts/target.sh", arg[1] or "x86_64" })
