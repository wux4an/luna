-- luna task tour: luna's own documentation for `luna --tour` (lib/luna/docs/): a site of
-- docs/ (the guides) and @std's reference, built by the luna just built once LuaLS is
-- installed. A stamp in build/ holds the sha256 of every input; with the same stamp
-- and a site in place nothing runs. The site is written to a temporary directory and
-- renamed (by scripts/tour.lua): a failed build leaves no half of a site.
package.path = "./?.lua;" .. package.path
local crypto = require("@std.crypto")
local fs = require("@std.fs")
local run = require("scripts.lib.run")
local stamp = require("scripts.lib.stamp")

local PATTERNS = { "src/std/**/*.lua", "docs/**", "src/cmd/doc/**", "src/cmd/tour/**", "src/luals/doc.lua",
  "scripts/tour.lua", "deps/fonts/*/*", "scripts/tasks/tour.lua" }

local lines = {}
for _, pattern in ipairs(PATTERNS) do
  for _, file in ipairs(fs.glob(pattern)) do
    if fs.is_file(file) then lines[#lines + 1] = file .. " " .. assert(stamp.sha256_file(file)) end
  end
end
table.sort(lines)
local now = crypto.sha256(table.concat(lines, "\n"))

local dest, file = "lib/luna/docs", "build/luna-tour.stamp"
local built = fs.is_file(dest .. "/index.html") or fs.is_file(dest .. "/index.html.br")
if built and (fs.read(file) or ""):gsub("%s+$", "") == now then
  print("the documentation is current")
  return
end
print("luna: building luna's documentation (lib/luna/docs)")
-- (an earlier stamp does not outlive a failed build)
fs.remove(file)
run.must({ run.luna(), "run", "scripts/tour.lua", dest })
assert(fs.mkdir("build", { parents = true }))
assert(fs.write(file, now .. "\n"))
