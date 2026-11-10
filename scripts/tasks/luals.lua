-- luna task luals -- <arch>: LuaLS for another target, into build/luals/<os>-<arch>/
-- (after `luna task bundle -- <arch>`). The host's is part of `luna build`.
package.path = "./?.lua;" .. package.path
local run = require("scripts.lib.run")

local TARGETS = { x86_64 = "linux/amd64", aarch64 = "linux/arm64", riscv64 = "linux/rv64" }
local arch = arg[1] or "aarch64"
local target = TARGETS[arch]
if not target then run.die(("unsupported architecture %s (x86_64, aarch64, riscv64)"):format(arch)) end
run.must({ run.luna(), "build", "-t", target, "-o", "build/luals" })
