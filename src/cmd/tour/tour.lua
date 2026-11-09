-- `luna --tour` (internals/specs/luna-doc.md, decision 46): luna's whole documentation (its
-- guides and @std's reference, a site) served on localhost. The site is
-- not built here: the build of luna wrote it in `lib/luna/docs/`
-- (luna.cmd.tour.build, run by xmake), and this serves the files as they
-- are. A flag of the app (src/cmd/cmd.lua), handled before @std.cli asks
-- for a command.
local t = require("luna.cmd.lib.i18n")
local ui = require("luna.cmd.lib.ui")

local tour = {}

---The directory the tour serves.
---@return string
function tour.dir() return require("luna.internal").prefix() .. "/lib/luna/docs" end

---Serves the tour until the process is stopped (INT, TERM): it does not
---return then. `port` is the first one tried.
---@param port? integer 4242 by default
function tour.run(port)
  local fs = require("@std.fs")
  local dir = tour.dir()
  if not (fs.is_file(dir .. "/index.html") or fs.is_file(dir .. "/index.html.br") or fs.is_file(dir .. "/index.html.gz")) then
    ui.fail("tour", t("luna's documentation is not installed in {dir}; run xmake to build it", { dir = dir }), "E0719")
  end
  local ok, err, code = require("luna.cmd.doc.serve").static({ dir = dir, port = port or 4242, out = io.stdout })
  if not ok then ui.fail("tour", err, code == "address_in_use" and "E0713" or "E0001") end
  os.exit(0)
end

return tour
