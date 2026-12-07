-- luna task clean [all]: delete the tests' build cache and logs (build/tests);
-- `all` also deletes the rest of build/ that a build recreates (never gen 0).
local fs = require("@std.fs")

local function remove(path)
  assert(fs.remove(path, { recursive = true }))
  print("removed " .. path)
end

remove("build/tests")
if arg[1] == "all" then
  for _, name in ipairs(assert(fs.list("build"))) do
    -- gen 0 and the seed are kept (luna task gen0); the bootstrap's and parity's trees are rebuilt.
    if name ~= "gen0" and name ~= "seed" and name ~= "tests" then remove("build/" .. name) end
  end
end
