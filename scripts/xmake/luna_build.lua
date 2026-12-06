-- Writes build/gen/luna_build.h (internals/specs/build-info.md) with the code build.lua
-- uses (scripts/lib/build_info.lua, imported here). Only rewrites the
-- file when its content changes, so a build without changes recompiles nothing.

-- host_bundle: lib/luna/host/<triple>, which names the target.
function update(host_bundle)
  local root = os.projectdir()
  local build_info = import("build_info", { rootdir = path.join(root, "scripts/lib") })
  local function read(file)
    local full = file:sub(1, 1) == "/" and file or path.join(root, file)
    if os.isfile(full) then return io.readfile(full) end
    return nil
  end
  -- (a `.git` that is a file is read the same way: only plain files are read)
  local info = assert(build_info.collect(".", { read = function(file) return (read((file:gsub("^%./", "")))) end },
    path.filename(host_bundle)))
  local output = path.join(root, "build/gen/luna_build.h")
  local text = build_info.header(info)
  if not os.isfile(output) or io.readfile(output) ~= text then
    os.mkdir(path.directory(output))
    io.writefile(output, text)
  end
end
