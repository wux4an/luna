-- Builds luna's documentation for `luna --tour` into the directory given
-- (lib/luna/docs): `./luna run scripts/tour.lua lib/luna/docs`. xmake runs it
-- after luna and LuaLS are built (xmake.lua, target `tour`).
local dest = arg[1]
if not dest then
  io.stderr:write("usage: luna run scripts/tour.lua <dir>\n")
  os.exit(2)
end
local pages = require("luna.cmd.tour.build")(dest)
print(("tour: %d pages in %s"):format(pages, dest))
