-- luna task tour: luna's own documentation for `luna --tour` (lib/luna/docs/): a site of
-- docs/ (the guides) and @std's reference, built by the luna just built once LuaLS is
-- installed. A stamp in build/ holds the sha256 of every input; with the same stamp
-- and a site in place nothing runs. The site is written to a temporary directory and
-- renamed (by scripts/tour.lua): a failed build leaves no half of a site.
package.path = "./?.lua;" .. package.path
local fs = require("@std.fs")
local run = require("scripts.lib.run")
local tour = require("scripts.lib.tour")

local now = tour.key("scripts/tasks/tour.lua")
local dest, file = tour.DEST, tour.STAMPS["scripts/tasks/tour.lua"]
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
