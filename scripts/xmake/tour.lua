-- luna's own documentation for `luna --tour` (internals/specs/luna-doc.md, decision 46):
-- lib/luna/docs/, a site of docs/ (the guides) and @std's reference, built by
-- the luna just built (scripts/tour.lua, luna.cmd.tour.build) once LuaLS is
-- installed. A stamp in build/ holds the sha256 of every input; with the same
-- stamp and a site in place nothing runs, so no-op builds stay no-ops. The
-- site is written to a temporary directory and renamed (by the script): a
-- failed build leaves no half of a site, and the old one is kept.

import("core.base.bytes")

-- The inputs: what the site is made of.
local PATTERNS = {
  "src/std/**.lua", "docs/**", "src/cmd/doc/**", "src/cmd/tour/**", "src/luals/doc.lua", "scripts/tour.lua",
  "deps/fonts/*/*", "scripts/xmake/tour.lua",
}

-- The sha256 of the inputs' names and contents.
local function inputs_key(root)
  local lines = {}
  for _, pattern in ipairs(PATTERNS) do
    for _, file in ipairs(os.files(path.join(root, pattern))) do
      table.insert(lines, path.relative(file, root) .. " " .. hash.sha256(file))
    end
  end
  table.sort(lines)
  return hash.sha256(bytes(table.concat(lines, "\n")))
end

-- Builds lib/luna/docs/ with `luna` unless the stamp says it is current.
function build(luna)
  local root = os.projectdir()
  local dest = path.join(root, "lib/luna/docs")
  local stamp = path.join(root, "build/tour.stamp")
  local now = inputs_key(root)
  local built = os.isfile(path.join(dest, "index.html")) or os.isfile(path.join(dest, "index.html.br"))
  if built and os.isfile(stamp) and io.readfile(stamp):trim() == now then
    return
  end
  print("luna: building luna's documentation (lib/luna/docs)")
  -- (An earlier stamp does not outlive a failed build.)
  os.tryrm(stamp)
  os.execv(luna, { "run", path.join(root, "scripts/tour.lua"), dest }, { curdir = root })
  io.writefile(stamp, now .. "\n")
end
