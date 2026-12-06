-- Builds luna's documentation for `luna --tour` into the directory given
-- (lib/luna/docs): `./luna run scripts/tour.lua lib/luna/docs`. xmake runs it
-- after luna and LuaLS are built (xmake.lua, target `tour`).
-- With --plain the site is written as it is, uncompressed, ready to upload to
-- any static host (GitHub Pages, file://).
-- With --deploy the site is a profile for a static host that bills by size (Netlify): the reference
-- and the sources are written once, in English, and their interface is translated in the browser
-- (internals/specs/tour-deploy.md); give the host the directory as it is.
local dest, plain, deploy
for _, a in ipairs(arg) do
  if a == "--plain" then plain = true elseif a == "--deploy" then deploy = true elseif not dest then dest = a end
end
if not dest then
  io.stderr:write("usage: luna run scripts/tour.lua <dir> [--plain | --deploy]\n")
  os.exit(2)
end
local pages = require("luna.cmd.tour.build")(dest, { plain = plain, deploy = deploy })
print(("tour: %d pages in %s"):format(pages, dest))
