-- What decides that luna's documentation site (lib/luna/docs) is current: the sha256 of its inputs'
-- names and contents. `luna task tour` (build/luna-tour.stamp) and `xmake tour` (build/tour.stamp,
-- scripts/xmake/tour.lua) each stamp their own copy of that hash, which also holds the name of their
-- own script. The tests that need the site (tests/doc/build_test.lua) ask `tour.current()`.
local crypto = require("@std.crypto")
local fs = require("@std.fs")
local stamp = require("scripts.lib.stamp")

local tour = {}

tour.DEST = "lib/luna/docs"
tour.PATTERNS = { "src/std/**/*.lua", "docs/**", "src/cmd/doc/**", "src/cmd/tour/**", "src/luals/doc.lua",
  "scripts/tour.lua", "deps/fonts/*/*" }

---The stamp each path writes, by the script of the path.
tour.STAMPS = {
  ["scripts/tasks/tour.lua"] = "build/luna-tour.stamp",
  ["scripts/xmake/tour.lua"] = "build/tour.stamp",
}

---The hash of the inputs, with the script of one of the two paths among them.
---@param script string `scripts/tasks/tour.lua` or `scripts/xmake/tour.lua`
---@return string hex
function tour.key(script)
  local patterns = { script }
  for _, pattern in ipairs(tour.PATTERNS) do patterns[#patterns + 1] = pattern end
  local lines = {}
  for _, pattern in ipairs(patterns) do
    for _, file in ipairs(fs.glob(pattern)) do
      if fs.is_file(file) then lines[#lines + 1] = file .. " " .. assert(stamp.sha256_file(file)) end
    end
  end
  table.sort(lines)
  return crypto.sha256(table.concat(lines, "\n"))
end

---Is the site there and made from the inputs as they are now, by either path?
---@return boolean current
---@return string? reason why not, as a hint for whoever runs the tests
function tour.current()
  if not (fs.is_file(tour.DEST .. "/index.html") or fs.is_file(tour.DEST .. "/index.html.br")) then
    return false, "run `xmake tour` (or `luna task tour`): lib/luna/docs is not built"
  end
  for script, file in pairs(tour.STAMPS) do
    if (fs.read(file) or ""):gsub("%s+$", "") == tour.key(script) then return true end
  end
  return false, "run `xmake tour` (or `luna task tour`): lib/luna/docs is older than its inputs"
end

return tour
