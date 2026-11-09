-- Builds luna's documentation for `luna --tour` into the directory given
-- (lib/luna/docs): `./luna run scripts/tour.lua lib/luna/docs`. xmake runs it
-- after luna and LuaLS are built (xmake.lua, target `tour`).
-- With --plain the site is written as it is, uncompressed, ready to upload to
-- any static host (GitHub Pages, file://).
local dest, plain
for _, a in ipairs(arg) do
  if a == "--plain" then plain = true elseif not dest then dest = a end
end
if not dest then
  io.stderr:write("usage: luna run scripts/tour.lua <dir> [--plain]\n")
  os.exit(2)
end
local pages = require("luna.cmd.tour.build")(dest, { plain = plain })
print(("tour: %d pages in %s"):format(pages, dest))
