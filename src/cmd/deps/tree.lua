-- Tree hashes (internals/specs/dependencies.md, decision 3): what a lock pins is the
-- files of a package, not the bytes of an archive that hosts recompress.
-- It is Go's dirhash `h1:`: base64 of the sha256 of the lines
-- `<sha256 hex>  <path>\n` of every regular file, sorted by path.
local base64 = require("@std.encoding").base64
local crypto = require("@std.crypto")
local fs = require("@std.fs")
local t = require("luna.cmd.lib.i18n")

local tree = {}

---The `h1:` hash of files already hashed.
---@param files {path: string, sha256: string}[] `sha256` in hex
---@return string hash `h1:` and base64
function tree.of_files(files)
  local sorted = { unpack(files) }
  table.sort(sorted, function(a, b) return a.path < b.path end)
  local lines = {}
  for i, file in ipairs(sorted) do lines[i] = ("%s  %s\n"):format(file.sha256, file.path) end
  return "h1:" .. base64.encode(crypto.hash("sha256", table.concat(lines), { raw = true }))
end

---The hash of a directory and the paths it covers (regular files only: links
---and special files are not part of a tree).
---@param dir string
---@return string? hash
---@return string[]|string? paths, or the message
---@return string? code
function tree.hash_dir(dir)
  local files = {}
  for entry in fs.walk(dir) do
    if entry.err then return nil, entry.err, entry.code end
    if entry.type == "file" then
      local relative = entry.path:sub(#dir + 2)
      if relative:find("\n", 1, true) then
        return nil, t("{path}: a file name with a newline cannot be in a tree", { path = relative }), "E1203"
      end
      local data, err = fs.read(entry.path)
      if not data then return nil, err, "E0001" end
      files[#files + 1] = { path = relative, sha256 = crypto.hash("sha256", data) }
    end
  end
  local paths = {}
  for i, file in ipairs(files) do paths[i] = file.path end
  table.sort(paths)
  return tree.of_files(files), paths
end

return tree
