-- Local servers that play github.com (git's smart HTTP refs and codeload archives,
-- a Forgejo's archive URL and API) for the dependency tests: nothing here touches the
-- internet. One server answers for every host; luna is pointed at it with
-- `LUNA_DEPS_TEST_HOSTS` (host=base,…, loopback only) or `fetch.inject`.
--
--   local hosts = require("hosts")
--   local h = hosts.start({ repos = { ["rxi/json.lua"] = { versions = { { tag = "v0.1.0", files = {...} } } } } })
--   h.base   -- "http://127.0.0.1:PORT"
--   h.map()  -- "github.com=…,codeload.github.com=…" for LUNA_DEPS_TEST_HOSTS
--   h.stop()
local archive = require("@std.archive")
local async = require("@std.async")
local crypto = require("@std.crypto")
local fs = require("@std.fs")
local server = require("@std.http.server")

local hosts = {}

---A fake but stable commit id for a repository and a tag (or "HEAD").
---@param path string
---@param ref string
---@return string
function hosts.commit(path, ref)
  return crypto.hash("sha1", path .. "@" .. ref)
end

local function pkt(text)
  return ("%04x%s"):format(#text + 4, text)
end

-- A tar.gz of `files` under a top directory.
local function tar_gz(top, files)
  local dir = assert(fs.temp_dir())
  local path = dir .. "/a.tar.gz"
  local w = assert(archive.writer(path))
  local names = {}
  for name in pairs(files) do names[#names + 1] = name end
  table.sort(names)
  for _, name in ipairs(names) do assert(w:add(top .. "/" .. name, files[name])) end
  assert(w:finish())
  local data = assert(fs.read(path))
  fs.remove(dir, { recursive = true })
  return data
end

hosts.tar_gz = tar_gz

-- The files of a repository at a commit, or nil.
local function files_at(repo, commit, path)
  for _, version in ipairs(repo.versions or {}) do
    if hosts.commit(path, version.tag) == commit then return version.files end
  end
  if repo.head and hosts.commit(path, "HEAD") == commit then return repo.head end
  return nil
end

---Starts the server on a free loopback port.
---@param spec table `repos`: path -> {versions = {{tag, files}}, head = files, branch = "main"};
---  `delay`: seconds each answer waits; `forge`: hosts that answer /api/v1/version
---@return table handle `base`, `port`, `map()`, `log` (the requests), `peak()` (the most requests in flight at once), `stop()`
function hosts.start(spec)
  local app = server.app()
  local log = {}
  local inflight, peak = 0, 0
  app:pre(function(c, next)
    log[#log + 1] = c:method() .. " " .. c:path()
    inflight = inflight + 1
    peak = math.max(peak, inflight)
    -- (`spec.delay`: seconds every answer takes, to play a network with a round trip)
    if spec.delay then require("@std.async").sleep(spec.delay) end
    local ok, result = pcall(next)
    inflight = inflight - 1
    if not ok then error(result, 0) end
    return result
  end)

  app:get("/:owner/:repo/info/refs", function(c)
    local path = c:param("owner") .. "/" .. c:param("repo")
    local repo = spec.repos and spec.repos[path]
    if not repo or c:query("service") ~= "git-upload-pack" then return c:status(404):text("not found") end
    local out = { pkt("# service=git-upload-pack\n"), "0000" }
    local head_commit = repo.head and hosts.commit(path, "HEAD")
    local branch = repo.branch or "main"
    local last = repo.versions and repo.versions[#repo.versions]
    head_commit = head_commit or (last and hosts.commit(path, last.tag)) or hosts.commit(path, "HEAD")
    out[#out + 1] = pkt(("%s HEAD\0multi_ack thin-pack symref=HEAD:refs/heads/%s agent=git/test\n"):format(head_commit,
      branch))
    out[#out + 1] = pkt(("%s refs/heads/%s\n"):format(head_commit, branch))
    for _, version in ipairs(repo.versions or {}) do
      local commit = hosts.commit(path, version.tag)
      if version.annotated then
        out[#out + 1] = pkt(("%s refs/tags/%s\n"):format(hosts.commit(path, "tag:" .. version.tag), version.tag))
        out[#out + 1] = pkt(("%s refs/tags/%s^{}\n"):format(commit, version.tag))
      else
        out[#out + 1] = pkt(("%s refs/tags/%s\n"):format(commit, version.tag))
      end
    end
    out[#out + 1] = "0000"
    return c:type("application/x-git-upload-pack-advertisement"):send(table.concat(out))
  end)

  -- GitHub's codeload, GitLab's and Forgejo's archive URLs.
  local function archive_of(c, path, commit)
    local repo = spec.repos and spec.repos[path]
    local files = repo and files_at(repo, commit, path)
    if not files then return c:status(404):text("not found") end
    return c:type("application/gzip"):send(tar_gz(path:match("([^/]+)$") .. "-" .. commit, files))
  end
  app:get("/:owner/:repo/tar.gz/:commit", function(c)
    return archive_of(c, c:param("owner") .. "/" .. c:param("repo"), c:param("commit"))
  end)
  app:get("/:owner/:repo/archive/:file", function(c)
    return archive_of(c, c:param("owner") .. "/" .. c:param("repo"), (c:param("file"):gsub("%.tar%.gz$", "")))
  end)
  app:get("/:owner/:repo/-/archive/:commit/:file", function(c)
    return archive_of(c, c:param("owner") .. "/" .. c:param("repo"), c:param("commit"))
  end)
  app:get("/api/v1/version", function(c) return c:json({ version = "1.22.0" }) end)

  local ready, port = async.event(), nil
  app:on("listen", function(info)
    port = info.addresses[1].port
    ready:set()
  end)
  local failure
  local task = async.spawn(function()
    local ok, message = app:listen("127.0.0.1:0")
    if not ok then
      failure = message
      ready:set()
    end
  end)
  ready:wait()
  assert(not failure, failure)
  local base = "http://127.0.0.1:" .. port
  local handle = { base = base, port = port, log = log, peak = function() return peak end }
  function handle.map()
    return ("github.com=%s,codeload.github.com=%s,gitlab.com=%s,codeberg.org=%s,git.sr.ht=%s,forge.example.org=%s")
      :format(base, base, base, base, base, base)
  end

  function handle.hosts()
    local map = {}
    for host in handle.map():gmatch("([^=,]+)=") do map[host] = base end
    return map
  end

  function handle.stop()
    app:shutdown(1)
    task:wait()
  end

  return handle
end

return hosts
