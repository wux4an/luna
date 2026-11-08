-- Writes a site (internals/specs/luna-doc.md): `luna doc`'s, and the one the build of
-- luna makes for `luna --tour` (luna.cmd.tour.build).
local t = require("luna.cmd.lib.i18n")
local ui = require("luna.cmd.lib.ui")

-- Writes the site: every page and file of luna.cmd.doc.site, written into `dir`;
-- the files a previous build wrote there and this one does not are
-- removed (its list, _luna/manifest.txt), nothing else is touched.
return function(m, dir, opts)
  local fs = require("@std.fs")
  local built, build_err, build_code = require("luna.cmd.doc.site").build(m, opts)
  if not built then ui.fail("doc", build_err, build_code) end
  local paths = {}
  for path in pairs(built.files) do paths[#paths + 1] = path end
  for path in pairs(built.copies) do paths[#paths + 1] = path end
  table.sort(paths)
  local manifest = dir .. "/_luna/manifest.txt"
  local made, mkdir_err = fs.mkdir(dir, { parents = true })
  if not made and not fs.is_dir(dir) then ui.fail("doc", mkdir_err, "E0001") end
  local now = {}
  for _, path in ipairs(paths) do now[path] = true end
  -- Only what is really inside `dir`: a path through a link out of it
  -- (dist/doc/x -> /elsewhere) is neither removed nor written.
  local real_dir = fs.realpath(dir)
  local function inside(path)
    if path:sub(1, 1) == "/" then return false end
    for part in path:gmatch("[^/]+") do
      if part == ".." then return false end
    end
    local parent = (dir .. "/" .. path):match("^(.*)/[^/]*$")
    while parent and not fs.exists(parent) do parent = parent:match("^(.*)/[^/]*$") end
    local real = parent and fs.realpath(parent)
    local info = fs.lstat(dir .. "/" .. path)
    if info and info.type == "link" then return false end
    return real ~= nil and real_dir ~= nil and (real == real_dir or real:sub(1, #real_dir + 1) == real_dir .. "/")
  end
  for old in ((fs.read(manifest) or "") .. "\n"):gmatch("([^\n]*)\n") do
    if old ~= "" and not now[old] and inside(old) then fs.remove(dir .. "/" .. old) end
  end
  for _, path in ipairs(paths) do
    local text = built.files[path]
    if not text then
      local err
      text, err = fs.read(built.copies[path])
      if not text then ui.fail("doc", err, "E0001") end
    end
    local target = dir .. "/" .. path
    if not inside(path) then ui.fail("doc", t("{path} leads out of the site's directory", { path = target }), "E0001") end
    if fs.read(target) ~= text then
      local ok, err = fs.write(target, text, { parents = true, atomic = true })
      if not ok then ui.fail("doc", err, "E0001") end
    end
  end
  local ok, err = fs.write(manifest, table.concat(paths, "\n") .. "\n", { parents = true, atomic = true })
  if not ok then ui.fail("doc", err, "E0001") end
  local pages = 0
  for _ in pairs(built.files) do pages = pages + 1 end
  return pages
end
