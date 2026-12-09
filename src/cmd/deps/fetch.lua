-- The network and the cache of dependencies (internals/specs/dependencies.md): downloads
-- over HTTPS only, archives extracted by @std.archive into a temporary under
-- the cache, hashed, and renamed into `<cache>/deps/<tree>/`, read-only and
-- shared by every project. Offline (`--offline`, `LUNA_OFFLINE=1`) never
-- touches the network (E1207).
--
-- Tests point luna at local servers with `LUNA_DEPS_TEST_HOSTS`
-- (`github.com=http://127.0.0.1:4000,codeberg.org=http://127.0.0.1:4001`):
-- a host named there is reached at that base instead, and only a loopback
-- base is honoured (decision 10 of the spec), so the variable can send
-- nothing off the machine.
local archive = require("@std.archive")
local fs = require("@std.fs")
local client = require("@std.http.client")
local tree = require("luna.cmd.deps.tree")
local t = require("luna.cmd.lib.i18n")
local internal = require("luna.internal")

local fetch = {}

fetch.MAX_DOWNLOAD = 64 * 1024 * 1024
fetch.MAX_EXTRACT = 256 * 1024 * 1024
fetch.MAX_ENTRIES = 20000

---@param opts? {offline?: boolean}
---@return boolean
function fetch.offline(opts)
  if opts and opts.offline then return true end
  local value = os.getenv("LUNA_OFFLINE")
  return value ~= nil and value ~= "" and value ~= "0"
end

-- Is the base an http:// URL of this machine: parsed as the URL Standard does, a loopback address (or
-- `localhost`) as its host, no user name or password (`http://127.0.0.1:80@host` names `host`)?
local function loopback(base)
  local url = require("@std.url").parse(base)
  if not url or url.scheme ~= "http" or url.username ~= "" or url.password ~= "" or not url.hostname then
    return false
  end
  local host = url.hostname
  if host == "localhost" then return true end
  local ip = require("@std.net").ip((host:gsub("^%[(.*)%]$", "%1")))
  return ip ~= nil and ip:is_loopback()
end

fetch.loopback = loopback

local injected_hosts, injected_cache

---For unit tests: the hosts map and the cache directory, given instead of
---`LUNA_DEPS_TEST_HOSTS` and the environment (Lua 5.1 cannot set variables).
---@param hosts? table<string, string>
---@param cache? string
function fetch.inject(hosts, cache)
  injected_hosts, injected_cache = hosts, cache
end

-- The trees this process wrote, by directory: hashed as they were made, so `verify` with a memo does not hash them again.
local fresh = {}

-- The test hosts: {[host] = base}, loopback bases only; an entry that is not `host=<loopback http base>` is
-- E1214 (never ignored: the real host would be contacted instead).
local function test_hosts()
  local map = {}
  local function add(host, base, entry)
    if not host or not base or not loopback(base) then
      return nil, t("LUNA_DEPS_TEST_HOSTS: {entry} is not host=<local http base>",
        { entry = require("luna.cmd.build.permissions").show(entry) }), "E1214"
    end
    map[host] = (base:gsub("/+$", ""))
    return true
  end
  for host, base in pairs(injected_hosts or {}) do
    local ok, message, code = add(host, base, host .. "=" .. base)
    if not ok then return nil, message, code end
  end
  for entry in (os.getenv("LUNA_DEPS_TEST_HOSTS") or ""):gmatch("[^,]+") do
    if entry:find("%S") then
      local host, base = entry:match("^%s*([^=%s]+)=(%S+)%s*$")
      local ok, message, code = add(host, base, entry)
      if not ok then return nil, message, code end
    end
  end
  return map
end

-- The URL to ask for: https only, or a test host's loopback base.
local function target(url)
  local scheme, host, rest = url:match("^(%a[%w+.-]*)://([^/:?#]*)[^/?#]*(.*)$")
  local map, message, code = test_hosts()
  if not map then return nil, message, code end
  local override = scheme == "https" and map[host]
  if override then return override .. rest end
  if scheme ~= "https" then
    return nil, t("{url}: only https is allowed", { url = url }), "E1209"
  end
  return url
end

-- The absolute URL a Location header names.
local function absolute(base, location)
  if location:match("^%a[%w+.-]*://") then return location end
  local origin = base:match("^(%a[%w+.-]*://[^/?#]*)")
  if location:sub(1, 1) == "/" then return origin .. location end
  return (base:gsub("[?#].*$", ""):gsub("[^/]*$", "")) .. location
end

---Downloads a URL (HTTPS only; redirects must be HTTPS too).
---@param url string
---@param opts? {offline?: boolean, max?: integer, headers?: table, timeout?: number}
---@return string? body
---@return string? message, or the final URL when the body is there
---@return string? code E1207, E1209
function fetch.get(url, opts)
  opts = opts or {}
  if fetch.offline(opts) then
    return nil, t("{url} must be downloaded, and --offline (or LUNA_OFFLINE=1) forbids the network", { url = url }),
      "E1207"
  end
  local current = url
  for _ = 1, 10 do
    local real, message, code = target(current)
    if not real then return nil, message, code end
    local response, err = client.fetch(real, {
      redirects = 0,
      max_response_bytes = opts.max or fetch.MAX_DOWNLOAD,
      timeout = opts.timeout or 60,
      headers = opts.headers,
    })
    if not response then return nil, t("{url}: {error}", { url = current, error = err }), "E1209" end
    if response.status == 304 and opts.not_modified then
      return false, current, nil, response
    elseif response.status >= 300 and response.status < 400 and response.headers["location"] then
      current = absolute(current, response.headers["location"])
    elseif response.ok then
      return response:body(), current, nil, response
    else
      return nil, t("{url}: HTTP {status}", { url = current, status = response.status }), "E1209", response
    end
  end
  return nil, t("{url}: too many redirects", { url = url }), "E1209"
end

---The root of the cache of trees.
---@return string? dir
---@return string? message
---@return string? code
function fetch.root()
  if injected_cache then return injected_cache .. "/deps" end
  local cache, message, code = require("luna.cmd.build.runtime").cache_dir()
  if not cache then return nil, message, code end
  return cache .. "/deps"
end

---The directory of a tree in the cache (it may not exist).
---@param hash string `h1:…`
---@return string? dir
function fetch.dir_for(hash)
  local root = fetch.root()
  if not root then return nil end
  local safe = hash:gsub("^h1:", "h1-"):gsub("%+", "-"):gsub("/", "_"):gsub("=", "")
  return root .. "/" .. safe
end

---The message of E1215 for a cache that is not private to its user.
---@param path string
---@return string
function fetch.untrusted(path)
  return t("the cache is private to its user: {path} is a link, belongs to somebody else or can be written by "
    .. "everybody; fix its owner and mode, or set LUNA_CACHE_DIR to a directory of your own",
    { path = require("luna.cmd.build.permissions").show(path) })
end

-- Can `mode` (the octal text of fs.stat) be written by others (not the group: a user's own group is
-- common, and whoever replaces an entry of the cache owns the new one, which the owner checks refuse)?
local function others_write(mode)
  return ("2367"):find(mode:sub(-1), 1, true) ~= nil
end

-- A directory of the cache that is this user's: a real directory (never a link), owned by the user, that
-- no one else can write to (D39: the cache is the trust root of what runs).
-- (Windows has no owner or mode bits to read: the user's profile is private by its ACLs, so a real directory is it)
local function private_dir(path)
  local info = fs.lstat(path)
  if info == nil or info.type ~= "dir" then return false end
  if require("@std.env").os == "windows" then return true end
  return info.uid == require("@std.env").uid() and not others_write(info.mode)
end

---Is the cache of trees one this user can trust? A directory that does not exist yet is (it is made by
---this user); one that is a link, somebody else's or writable by others is E1215.
---@return boolean? ok
---@return string? message
---@return string? code
function fetch.check_root()
  local root, message, code = fetch.root()
  if not root then return nil, message, code end
  if fs.lstat(root) and not private_dir(root) then return nil, fetch.untrusted(root), "E1215" end
  return true
end

---The directory of a tree, when it is in the cache and is the user's own: a real directory this user
---owns (a cheap check, never a rehash: the tree was hashed when it was written).
---@param hash string
---@return string? dir
function fetch.have(hash)
  local env = require("@std.env")
  local dir = fetch.dir_for(hash)
  if not dir then return nil end
  local info = fs.lstat(dir)
  if info and info.type == "dir" and (env.os == "windows" or info.uid == env.uid()) then return dir end
end

-- The file that remembers which tree a download (by its URL and what it was made with) produced.
local function index_file(key)
  local root = fetch.root()
  return root and ("%s/index/%s"):format(root, internal.sha256(key))
end

---The tree that an earlier download of `key` produced, when it is still in the cache: the archive is not
---downloaded again (D35). Trees are checked when they are written and by `luna tidy`, never here.
---@param key string the URL, and what else the tree depends on
---@return string? hash
---@return string? dir
function fetch.remembered(key)
  local file = index_file(key)
  local hash = file and fs.read(file)
  hash = hash and hash:match("^(h1:[%w+/]+=*)\n?$")
  local dir = hash and fetch.have(hash)
  if dir then return hash, dir end
end

---Remembers that downloading `key` made the tree `hash`.
---@param key string
---@param hash string
function fetch.remember(key, hash)
  local file = index_file(key)
  if file then fs.write(file, hash .. "\n", { parents = true, atomic = true }) end
end

local counter = 0

---A new empty temporary directory under the cache.
---@return string? dir
---@return string? message
---@return string? code
function fetch.temp()
  local root, message, code = fetch.root()
  if not root then return nil, message, code end
  counter = counter + 1
  local dir = ("%s/tmp/%d-%d-%d"):format(root, internal.pid(), os.time(), counter)
  local ok, err = fs.mkdir(dir, { parents = true })
  if not ok then return nil, err, "E0002" end
  return dir
end

-- Makes a tree read-only: files 0444 (0555 when executable), directories 0555.
local function read_only(dir)
  local dirs = { dir }
  for entry in fs.walk(dir) do
    if entry.type == "dir" then
      dirs[#dirs + 1] = entry.path
    elseif entry.type == "file" then
      local info = fs.stat(entry.path)
      local executable = info and math.floor(tonumber(info.mode, 8) / 64) % 2 == 1
      fs.chmod(entry.path, executable and "555" or "444")
    end
  end
  for i = #dirs, 1, -1 do fs.chmod(dirs[i], "555") end
end

---Makes a directory writable again and removes it (a tree in the cache, or a
---temporary that was already made read-only, or one that an archive left
---unreadable: each directory is opened up before it is listed, links are never followed).
---@param dir string
function fetch.discard(dir)
  local function open_up(path)
    local info = fs.lstat(path)
    if not info or info.type ~= "dir" then return end
    fs.chmod(path, "755")
    for _, name in ipairs(fs.list(path) or {}) do open_up(path .. "/" .. name) end
  end
  open_up(dir)
  fs.remove(dir, { recursive = true })
end

---Hashes a directory of files and moves it into the cache as a tree.
---@param dir string a temporary made by `temp`, with the package's files at its top
---@return string? hash
---@return string? tree_dir the directory in the cache, or the message
---@return string? code
function fetch.install(dir)
  local hash, paths, code = tree.hash_dir(dir)
  if not hash then
    fetch.discard(dir)
    return nil, paths, code
  end
  local final = fetch.dir_for(hash)
  if fs.is_dir(final) then
    fetch.discard(dir)
    return hash, final
  end
  local moved, err = fs.rename(dir, final)
  if not moved then
    fetch.discard(dir)
    if fs.is_dir(final) then return hash, final end -- another luna installed it meanwhile
    return nil, err, "E0002"
  end
  read_only(final)
  fresh[final] = hash
  return hash, final
end

---Extracts an archive's bytes into a temporary directory, without its leading
---directory, and installs it as a tree.
---@param body string the archive (tar, tar.gz, zip…)
---@param opts? {strip?: integer, from?: string} `from`: what to name in a message
---@return string? hash
---@return string? tree_dir, or the message
---@return string? code
function fetch.install_archive(body, opts)
  opts = opts or {}
  local work, message, code = fetch.temp()
  if not work then return nil, message, code end
  local file = work .. "/download"
  local ok, write_err = fs.write(file, body)
  if not ok then
    fetch.discard(work)
    return nil, write_err, "E0002"
  end
  local out = work .. "/tree"
  local report, extract_err
  report, extract_err = archive.extract(file, out, {
    strip = opts.strip == nil and 1 or opts.strip,
    links = false,
    max = fetch.MAX_EXTRACT,
    entries = fetch.MAX_ENTRIES,
  })
  if not report then
    fetch.discard(work)
    return nil, t("{url}: the archive cannot be extracted: {error}", { url = opts.from or "?", error = extract_err }),
      "E1209"
  end
  fs.remove(file)
  local hash, dir, install_code = fetch.install(out)
  fetch.discard(work)
  return hash, dir, install_code
end

---Checks a tree of the cache against its hash. With a `memo`, a tree this process wrote (it was hashed as it
---was made) or already checked with the same memo is not hashed again (D35).
---@param hash string
---@param memo? table<string, boolean> filled with the hashes checked
---@return boolean? ok
---@return string? message
---@return string? code E1203
function fetch.verify(hash, memo)
  local dir = fetch.have(hash)
  if not dir then return nil, t("{tree} is not in the cache", { tree = hash }), "E1207" end
  if memo and (memo[hash] or fresh[dir] == hash) then return true end
  local actual, err, code = tree.hash_dir(dir)
  if not actual then return nil, err, code end
  if actual ~= hash then
    return nil,
      t("the tree in the cache {dir} hashes to {actual}, not {hash}", { dir = dir, actual = actual, hash = hash }),
      "E1203"
  end
  if memo then memo[hash] = true end
  return true
end

return fetch
