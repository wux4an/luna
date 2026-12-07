-- luna task bundle -- <arch|triple> [--jobs N] [--luna path]: a target bundle.
--   x86_64 (default), aarch64, riscv64: <arch>-unknown-linux-musl from Alpine's packages, in the container.
--   x86_64-windows-gnu, aarch64-apple-darwin, x86_64-apple-darwin: Windows' and macOS's bundles, made by the luna
--   that runs the task from Zig's libc files and LLVM's compiler-rt (scripts/lib/sysroot.lua, no container).
package.path = "./?.lua;" .. package.path
local sysroot = require("scripts.lib.sysroot")
local run = require("scripts.lib.run")

local opts = {}
local name
local i = 1
while arg[i] do
  local word = arg[i]
  if word == "--jobs" then
    i = i + 1
    opts.jobs = tonumber(arg[i])
  elseif word == "--luna" then
    i = i + 1
    opts.luna = arg[i]
  elseif word:sub(1, 1) ~= "-" and not name then
    name = word
  else
    run.die("bundle: unknown argument " .. word)
  end
  i = i + 1
end

local triple = name and sysroot.triple(name)
if triple then
  sysroot.build(triple, opts)
else
  local docker = require("scripts.lib.docker")
  docker.run({ "sh", "scripts/target.sh", name or "x86_64" })
end
