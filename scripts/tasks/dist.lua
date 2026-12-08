-- luna task dist -- <arch> [--out dir] [--jobs N]: luna cross-compiled for another architecture, laid out
-- as an install (`luna` and `lib/`) in `dir` (dist/<arch> by default), by the luna that runs the task
-- (internals/specs/release-pipeline.md, phase 3). It builds the target's backend (`luna task backend`),
-- then `luna build -t linux/<arch>` of this tree compiles the frontend and @std for it, links a static luna
-- and installs the mirrors and LuaLS; the target bundles, Clang's headers and runtimes and the docs, which
-- are the same for every architecture, are copied from this tree.
package.path = "./?.lua;" .. package.path
local fs = require("@std.fs")
local backend = require("scripts.lib.backend")
local run = require("scripts.lib.run")

local arch, out, jobs
local i = 1
while arg[i] do
  local word = arg[i]
  if word == "--out" then
    i = i + 1
    out = arg[i]
  elseif word == "--jobs" then
    i = i + 1
    jobs = tonumber(arg[i])
  elseif word:sub(1, 1) ~= "-" and not arch then
    arch = word
  else
    run.die("dist: unknown argument " .. word)
  end
  i = i + 1
end
local key, info = backend.resolve(arch or "")
if not info then
  run.die(
    "usage: luna task dist -- <x86_64|aarch64|riscv64|macos/arm64|macos/amd64|windows/amd64> [--out dir] [--jobs N]")
end
arch = key
out = out or ("dist/" .. arch)

if info.os == "macos" or info.os == "windows" then
  -- (its bundle with libc++, which the backend is compiled against and luna links)
  require("scripts.lib.sysroot").build(info.triple, { jobs = jobs })
end
backend.build({ arch = arch, jobs = jobs })
assert(fs.remove(out, { recursive = true }))
run.must({ run.luna(), "build", "-t", info.target, "-o", out })
local exe = info.os == "windows" and "/luna.exe" or "/luna"
assert(fs.is_file(out .. exe), "luna build left no luna in " .. out)

-- what does not depend on the architecture
for _, dir in ipairs({ "lib/luna/targets", "lib/luna/docs", "lib/clang" }) do
  if fs.is_dir(dir) then
    assert(fs.mkdir(out .. "/" .. dir:match("^(.*)/[^/]*$"), { parents = true }))
    run.must({ "cp", "-a", dir, out .. "/" .. dir:match("^(.*)/[^/]*$") .. "/" })
  end
end
print(("dist: luna for %s is in %s"):format(info.target, out))
