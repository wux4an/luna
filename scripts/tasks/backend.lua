-- luna task backend -- [arch] [--jobs N] [--luna path] [--only text]: the backend of luna for one
-- architecture (x86_64, aarch64, riscv64; the machine's by default), built from Alpine's packages and
-- LLVM's sources by the luna that runs the task, or the one `--luna` gives
-- (scripts/lib/backend.lua, internals/specs/release-pipeline.md, phase 2). It leaves
-- lib/luna/host/<triple>/ and lib/clang/22/include. `--only` compiles just the files whose path holds
-- the text, to try a change.
package.path = "./?.lua;" .. package.path
local backend = require("scripts.lib.backend")
local run = require("scripts.lib.run")

local opts = {}
local i = 1
while arg[i] do
  local word = arg[i]
  if word == "--jobs" then
    i = i + 1
    opts.jobs = tonumber(arg[i])
  elseif word == "--luna" then
    i = i + 1
    opts.luna = arg[i]
  elseif word == "--libs" then
    i = i + 1
    opts.libs = arg[i]
  elseif word == "--only" then
    i = i + 1
    opts.only = arg[i]
  elseif word:sub(1, 1) ~= "-" and not opts.arch then
    opts.arch = word
  else
    run.die("backend: unknown argument " .. word)
  end
  i = i + 1
end
if opts.arch then
  local key = backend.resolve(opts.arch)
  if not key then
    run.die(("unsupported architecture %s (x86_64, aarch64, riscv64, macos/arm64, macos/amd64, windows/amd64)"):format(
      opts.arch))
  end
  opts.arch = key
end
backend.build(opts)
