-- Third-party sources (scripts/deps.lock) fetched into the tree: downloaded into
-- .downloads/deps/, checked against their sha256, extracted and installed at
-- their destination (gitignored). The luna path's twin of
-- scripts/xmake/deps.lua; both leave the same files and the same stamps
-- (build/deps/<name>.stamp), so whichever ran last leaves the other nothing to do.
local archive = require("@std.archive")
local crypto = require("@std.crypto")
local fs = require("@std.fs")
local client = require("@std.http.client")
local time = require("@std.time")
local toml = require("@std.toml")

local deps = {}

---scripts/deps.lock -> a list of `{name, version, url, sha256, root, dest, files, overlay?}` by name.
---@return table[]
function deps.lock()
  local table_ = assert(toml.decode(assert(fs.read("scripts/deps.lock"))))
  local list = {}
  for name, dep in pairs(table_) do
    dep.name = name
    for _, key in ipairs({ "version", "url", "sha256", "license", "root", "dest", "files" }) do
      assert(dep[key], ("scripts/deps.lock: [%s] has no %s"):format(name, key))
    end
    list[#list + 1] = dep
  end
  table.sort(list, function(a, b) return a.name < b.name end)
  return list
end

---@param dep table
---@return string name `<name>-<version>.tar.gz`
function deps.archive_name(dep)
  -- .tar.gz, .tar.bz2, .tar.xz keep both parts: the extractor needs them.
  local ext = dep.url:match("(%.tar%.%w+)$") or dep.url:match("(%.[%w]+)$") or ""
  return ("%s-%s%s"):format(dep.name, dep.version, ext)
end

---What a stamp holds: the archive and how its files were picked, so changing
---`files`, `root` or `dest` installs again.
---@param dep table
---@return string
function deps.spec(dep)
  return table.concat({ dep.sha256, dep.root, dep.dest, table.concat(dep.files, "\n") }, "\n")
end

local function sha256(data)
  return crypto.sha256(data)
end

---Copies the dependency's files from the extracted tree to its destination.
---"from => to" renames one file; with a glob, `to` is a directory (relative to
---the destination, "." for itself) that receives every match flat; with a single
---file, "." is the destination itself: the file keeps its name (as xmake's os.cp).
---@param dep table
---@param tree string
function deps.install(dep, tree)
  fs.remove(dep.dest, { recursive = true })
  assert(fs.mkdir(dep.dest, { parents = true }))
  local function copy(from, to)
    assert(fs.mkdir(to:match("^(.*)/[^/]*$") or ".", { parents = true }))
    assert(fs.copy(from, to, { overwrite = true }))
  end
  local function files(pattern)
    local found = {}
    for _, path in ipairs(assert(fs.glob(tree .. "/" .. pattern))) do
      if fs.is_file(path) then found[#found + 1] = path end
    end
    table.sort(found)
    return found
  end
  for _, entry in ipairs(dep.files) do
    local from, to = entry:match("^(.-)%s*=>%s*(.+)$")
    if from and from:find("[%*%?]") then
      local matched = files(from)
      assert(#matched > 0, ("%s: %s matches nothing in the archive"):format(dep.name, from))
      local dir = to == "." and dep.dest or dep.dest .. "/" .. to
      for _, source in ipairs(matched) do
        local target = dir .. "/" .. source:match("[^/]*$")
        assert(not fs.is_file(target), ("%s: two files flattened to %s"):format(dep.name, target))
        copy(source, target)
      end
    elseif from then
      local source = tree .. "/" .. from
      assert(fs.is_file(source), ("%s: %s is not in the archive"):format(dep.name, from))
      -- "." is the destination itself: the file keeps its name (xmake's os.cp
      -- into a directory does the same; fs.copy needs the final file's name).
      local target = to == "." and dep.dest .. "/" .. from:match("[^/]*$") or dep.dest .. "/" .. to
      copy(source, target)
    else
      local matched = files(entry)
      assert(#matched > 0, ("%s: %s matches nothing in the archive"):format(dep.name, entry))
      for _, source in ipairs(matched) do copy(source, dep.dest .. "/" .. source:sub(#tree + 2)) end
    end
  end
end

---`overlay = ["repo/file => installed/path", ...]`: files of the repository copied
---over the installed tree (a library's configuration header), again whenever
---their content differs.
---@param dep table
function deps.overlay(dep)
  for _, entry in ipairs(dep.overlay or {}) do
    local from, to = entry:match("^(.-)%s*=>%s*(.+)$")
    assert(from, ("scripts/deps.lock: [%s] overlay entries are \"from => to\""):format(dep.name))
    local target = dep.dest .. "/" .. to
    local source = assert(fs.read(from), ("%s: overlay %s does not exist"):format(dep.name, from))
    if fs.read(target) ~= source then
      assert(fs.mkdir(target:match("^(.*)/[^/]*$"), { parents = true }))
      assert(fs.write(target, source))
    end
  end
end

---How a URL is read: its bytes, or nil and a message. The tests replace it.
---@param url string
---@return string? data
---@return string? message
function deps.fetcher(url)
  local response, err = client.fetch(url, { timeout = 600 })
  if not response then return nil, err end
  if not response.ok then return nil, ("%s: HTTP %d"):format(url, response.status) end
  return response:body()
end

---Attempts made before a failed fetch is given up on. Public servers have bad
---days (HTTP/2 stream resets, lost SYNs), and one transient failure should not
---stop a whole `luna task prepare`. The tests lower it.
deps.fetch_attempts = 4

---How long the retry after attempt `attempt` waits, in seconds. The tests replace it.
---@param attempt integer the attempt that just failed (1, 2, ...)
deps.fetch_wait = function(attempt)
  time.sleep(attempt)
end

---Downloads (or finds) the archive and checks its sha256; dies on a mismatch.
---@param dep table
---@return string path
function deps.download(dep)
  local file = ".downloads/deps/" .. deps.archive_name(dep)
  local data = fs.read(file)
  if not data or sha256(data) ~= dep.sha256 then
    print(("luna: downloading %s %s"):format(dep.name, dep.version))
    assert(fs.mkdir(".downloads/deps", { parents = true }))
    local message
    for attempt = 1, deps.fetch_attempts do
      data, message = deps.fetcher(dep.url)
      if data then break end
      if attempt < deps.fetch_attempts then
        print(("luna: %s %s: %s (trying again, attempt %d of %d)"):format(dep.name, dep.version, message,
          attempt + 1, deps.fetch_attempts))
        deps.fetch_wait(attempt)
      end
    end
    assert(data, message)
    local got = sha256(data)
    if got ~= dep.sha256 then
      error(("%s %s: sha256 %s, but scripts/deps.lock says %s"):format(dep.name, dep.version, got, dep.sha256), 0)
    end
    assert(fs.write(file .. ".part", data))
    assert(fs.rename(file .. ".part", file))
  end
  return file
end

---Fetches what is missing: every dependency whose destination is absent or out
---of date.
function deps.fetch()
  for _, dep in ipairs(deps.lock()) do
    local stamp = "build/deps/" .. dep.name .. ".stamp"
    local spec = deps.spec(dep)
    local current = fs.is_dir(dep.dest) and (fs.read(stamp) or ""):gsub("%s+$", "") == spec
    if not current then
      local file = deps.download(dep)
      local tree = "build/deps/" .. dep.name
      fs.remove(tree, { recursive = true })
      if file:match("%.tar%.bz2$") then
        -- (@std.compress has no bzip2: scripts/lib/bzip2.lua, in Lua)
        print(("luna: unpacking %s (bzip2)"):format(file))
        local tar, err = require("scripts.lib.bzip2").decompress(assert(fs.read(file)))
        assert(tar, ("%s: %s"):format(file, tostring(err)))
        assert(fs.mkdir("build/deps", { parents = true }))
        local plain = "build/deps/" .. dep.name .. ".tar"
        assert(fs.write(plain, tar))
        local extracted, extract_err = archive.extract(plain, tree)
        fs.remove(plain)
        assert(extracted, extract_err)
      else
        assert(archive.extract(file, tree))
      end
      deps.install(dep, dep.root == "." and tree or tree .. "/" .. dep.root)
      fs.remove(tree, { recursive = true })
      assert(fs.mkdir("build/deps", { parents = true }))
      assert(fs.write(stamp, spec .. "\n"))
    end
    deps.overlay(dep)
  end
end

return deps
