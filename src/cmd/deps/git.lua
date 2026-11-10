-- git dependencies (internals/specs/dependencies.md): tags and commits from git's smart
-- HTTP protocol (`info/refs`, pkt-lines), the tree from the host's archive of
-- a commit. luna never runs git.
local fetch = require("luna.cmd.deps.fetch")
local gitver = require("luna.cmd.deps.semver")
local t = require("luna.cmd.lib.i18n")

local git = {}

-- Hosts whose archive URL is known from their name.
local KNOWN = {
  ["github.com"] = "github",
  ["gitlab.com"] = "gitlab",
  ["codeberg.org"] = "forgejo",
  ["gitea.com"] = "forgejo",
  ["git.sr.ht"] = "sourcehut",
}

local probed = {}

---The kind of a host: github, gitlab, forgejo (also Gitea) or sourcehut; known
---from the name, else probed once through the host's own API.
---@param host string
---@param opts? {offline?: boolean}
---@return string? kind
---@return string? message
---@return string? code E1208
function git.kind(host, opts)
  if KNOWN[host] then return KNOWN[host] end
  if probed[host] then return probed[host] end
  local function exists(path)
    local body, _, _, response = fetch.get("https://" .. host .. path,
      { max = 1024 * 1024, timeout = 10, offline = opts and opts.offline })
    return body ~= nil or (response and (response.status == 401 or response.status == 403))
  end
  if exists("/api/v1/version") then
    probed[host] = "forgejo"
  elseif exists("/api/v4/version") then
    probed[host] = "gitlab"
  else
    return nil, t("{host} is not a host luna can fetch archives from (GitHub, GitLab, Forgejo and Gitea, sourcehut)",
      { host = host }), "E1208"
  end
  return probed[host]
end

---The URL of the archive of a commit.
---@param kind string
---@param host string
---@param path string
---@param commit string
---@return string
function git.archive_url(kind, host, path, commit)
  if kind == "github" then return ("https://codeload.github.com/%s/tar.gz/%s"):format(path, commit) end
  if kind == "gitlab" then
    return ("https://%s/%s/-/archive/%s/%s-%s.tar.gz"):format(host, path, commit, path:match("([^/]+)$"), commit)
  end
  return ("https://%s/%s/archive/%s.tar.gz"):format(host, path, commit)
end

-- pkt-lines: four hex digits of length (including themselves), 0000 a flush.
local function pkt_lines(body)
  local lines, i = {}, 1
  while i <= #body do
    local length = tonumber(body:sub(i, i + 3), 16)
    if not length then return nil end
    if length < 4 then
      lines[#lines + 1] = false -- a flush (or delimiter)
      i = i + 4
    else
      lines[#lines + 1] = body:sub(i + 4, i + length - 1)
      i = i + length
    end
  end
  return lines
end

---The refs a repository advertises.
---@param name string `<host>/<path>`
---@param opts? {offline?: boolean}
---@return {head?: string, branch?: string, tags: {tag: string, commit: string}[], branches: table<string, string>}? refs
---@return string? message
---@return string? code
function git.refs(name, opts)
  local url = ("https://%s/info/refs?service=git-upload-pack"):format(name)
  local body, message, code = fetch.get(url, {
    max = 32 * 1024 * 1024,
    timeout = 60,
    offline = opts and opts.offline,
    headers = { ["accept"] = "*/*", ["user-agent"] = "git/2.45.0" },
  })
  if not body then
    if code == "E1209" and message:find("HTTP 404", 1, true) then
      return nil, t("{name}: no such repository ({url})", { name = name, url = url }), "E1210"
    end
    return nil, message, code
  end
  local lines = pkt_lines(body)
  if not lines or not (lines[1] or ""):find("^# service=git%-upload%-pack") then
    return nil, t("{url}: not a git repository (the answer is not git's smart HTTP protocol)", { url = url }), "E1209"
  end
  local refs = { tags = {}, branches = {} }
  local tags, peeled = {}, {}
  for _, line in ipairs(lines) do
    if line and not line:find("^#") then
      local text, caps = line:match("^([^%z]*)%z?(.*)$")
      text = text:gsub("\n$", "")
      local sha, ref = text:match("^(%x+) (.+)$")
      if sha and #sha == 40 then
        if ref == "HEAD" then
          refs.head = sha
          refs.branch = caps:match("symref=HEAD:refs/heads/(%S+)")
        elseif ref:find("^refs/tags/.+%^{}$") then
          peeled[ref:match("^refs/tags/(.+)%^{}$")] = sha
        elseif ref:find("^refs/tags/") then
          tags[ref:match("^refs/tags/(.+)$")] = sha
        elseif ref:find("^refs/heads/") then
          refs.branches[ref:match("^refs/heads/(.+)$")] = sha
        end
        if not refs.branch and refs.head and ref:find("^refs/heads/") and sha == refs.head then
          refs.branch = ref:match("^refs/heads/(.+)$")
        end
      end
    end
  end
  local names_sorted = {}
  for tag in pairs(tags) do names_sorted[#names_sorted + 1] = tag end
  table.sort(names_sorted)
  for _, tag in ipairs(names_sorted) do refs.tags[#refs.tags + 1] = { tag = tag, commit = peeled[tag] or tags[tag] } end
  return refs
end

---The semver tags of a repository as candidates.
---@param refs table from `refs`
---@return {version: string, commit: string}[]
function git.versions(refs)
  local list = {}
  for _, entry in ipairs(refs.tags) do
    if gitver.version(entry.tag) then list[#list + 1] = { version = entry.tag, commit = entry.commit } end
  end
  return list
end

---A commit by (a prefix of) its hash: a candidate, with its tag when it has one.
---@param refs table
---@param prefix string 7 to 40 hex digits
---@return {version?: string, commit: string}? candidate
---@return string? message
---@return string? code E1210
function git.commit(refs, prefix)
  prefix = prefix:lower()
  local function candidate(commit)
    local found = { commit = commit }
    for _, entry in ipairs(refs.tags) do
      if entry.commit == commit and gitver.version(entry.tag) then found.version = entry.tag end
    end
    return found
  end
  local seen = {}
  local function check(commit)
    if commit and commit:sub(1, #prefix) == prefix then seen[commit] = true end
  end
  check(refs.head)
  for _, entry in ipairs(refs.tags) do check(entry.commit) end
  for _, commit in pairs(refs.branches) do check(commit) end
  local matches = {}
  for commit in pairs(seen) do matches[#matches + 1] = commit end
  if #matches == 1 then return candidate(matches[1]) end
  if #matches > 1 then return nil, t("the commit {prefix} is ambiguous", { prefix = prefix }), "E1210" end
  if #prefix == 40 then return candidate(prefix) end
  return nil,
    t(
      "no commit {prefix}: only commits that a tag or a branch points at are found by a short hash; use the full 40 digits",
      { prefix = prefix }), "E1210"
end

---Fetches the tree of a commit into the cache.
---@param name string
---@param commit string 40 digits
---@param opts? {offline?: boolean}
---@return string? tree the `h1:` hash
---@return string? dir the tree in the cache, or the message
---@return string? code
function git.fetch(name, commit, opts)
  local parsed = require("luna.cmd.deps.names").parse(name)
  local kind, message, code = git.kind(parsed.host, opts)
  if not kind then return nil, message, code end
  local url = git.archive_url(kind, parsed.host, parsed.path, commit)
  local known, known_dir = fetch.remembered(url)
  if known then return known, known_dir end
  local body, final, get_code = fetch.get(url, { offline = opts and opts.offline })
  if not body then
    if get_code == "E1209" and final:find("HTTP 404", 1, true) then
      return nil, t("{name} has no commit {commit} ({url})", { name = name, commit = commit, url = url }), "E1210"
    end
    return nil, final, get_code
  end
  local hash, dir, install_code = fetch.install_archive(body, { from = url })
  if hash then fetch.remember(url, hash) end
  return hash, dir, install_code
end

return git
