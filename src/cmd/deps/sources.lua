-- The sources behind one interface (internals/specs/dependencies.md, the plan's Shape):
-- `versions(name)`, `requires(name, candidate)`, `commit(name, prefix)` for
-- the resolver, and `ensure(package)` for a locked package whose tree may be
-- missing. A source fetches what it needs (the tree of a candidate is
-- fetched to read its Luna.toml), remembers it, and the lock is
-- written from what it remembers.
local fetch = require("luna.cmd.deps.fetch")
local git = require("luna.cmd.deps.git")
local modules = require("luna.cmd.deps.modules")
local t = require("luna.cmd.lib.i18n")

local sources = {}

---@class luna.deps.sources
---@field versions fun(name: string): table[]?, string?, string?
---@field requires fun(name: string, candidate: table): table[]?, string?, string?
---@field commit fun(name: string, prefix: string): table?, string?, string?
---@field default fun(name: string): table?, string?, string?
---@field fetched table<string, {tree: string, dir: string, modules: string[], files: table<string, string>}> by name, for the packages the resolver picked
---@field ensure fun(pkg: table): string?, string?, string?
---@field warm fun(items: {name: string, requirement?: table}[]) fetches what the resolver will ask for, in parallel

local function key(name, candidate)
  return name .. "\0" .. (candidate.commit or "") .. "\0" .. (candidate.version or "")
end

---A source for a run of add, tidy or a fetch.
---@param opts? {offline?: boolean}
---@return luna.deps.sources
function sources.new(opts)
  opts = opts or {}
  local source = { fetched = {} }
  local refs_cache, tree_cache = {}, {}

  local function refs(name)
    if refs_cache[name] then return refs_cache[name] end
    local result, message, code = git.refs(name, opts)
    if not result then return nil, message, code end
    refs_cache[name] = result
    return result
  end

  function source.versions(name)
    local list, message, code = refs(name)
    if not list then return nil, message, code end
    return git.versions(list)
  end

  function source.commit(name, prefix)
    local list, message, code = refs(name)
    if not list then return nil, message, code end
    return git.commit(list, prefix)
  end

  ---The candidate for a repository's default branch (luna add of a repository with no tags).
  function source.default(name)
    local list, message, code = refs(name)
    if not list then return nil, message, code end
    if not list.head then return nil, t("{name} advertises no HEAD", { name = name }), "E1210" end
    return git.commit(list, list.head), list.branch
  end

  ---The modules and requirements of a package's tree.
  ---@param dir string
  function source.of_tree(dir)
    return modules.of_tree(dir)
  end

  -- The tree of a candidate downloaded once (the network and the cache; nothing is read from it).
  local downloads = {}
  local function download(name, candidate)
    local k = key(name, candidate)
    if downloads[k] then return unpack(downloads[k], 1, 3) end
    local hash, dir, code = git.fetch(name, candidate.commit, opts)
    if hash then downloads[k] = { hash, dir } end
    return hash, dir, code
  end

  -- The tree of a candidate, fetched once; remembered under the package's name for the lock.
  local function tree_of(name, candidate)
    local k = key(name, candidate)
    if tree_cache[k] then return tree_cache[k] end
    local hash, dir, code = download(name, candidate)
    if not hash then return nil, dir, code end
    local info, message, info_code = source.of_tree(dir)
    if not info then return nil, ("%s: %s"):format(name, message), info_code end
    tree_cache[k] = {
      tree = hash,
      dir = dir,
      modules = info.names,
      files = info.modules,
      requires = info.requires,
    }
    return tree_cache[k]
  end

  ---Fetches in parallel what the resolver will ask for next (D35): the refs of each repository
  ---and, for an item with a `requirement` that stands alone, the archive of the version it would choose. Only the
  ---network and the cache are touched (nothing is read from a tree, so nothing is asked of the user); an error is
  ---left for the resolver, which asks again and reports it. A version another requirement turns down is
  ---downloaded for nothing, and that is all.
  function source.warm(items)
    if fetch.offline(opts) or #items < 2 then return end
    local async = require("@std.async")
    async.group(function(g)
      for _, item in ipairs(items) do
        g:spawn(function()
          pcall(function()
            local requirement = item.requirement
            if requirement and requirement.commit then
              local candidate = source.commit(item.name, requirement.commit)
              if candidate then download(item.name, candidate) end
            else
              local versions = source.versions(item.name)
              local candidate = versions and requirement and require("luna.cmd.deps.resolve").best(
                versions, { { requirement = requirement } })
              if candidate then download(item.name, candidate) end
            end
          end)
        end)
      end
    end)
  end

  function source.requires(name, candidate)
    local found, message, code = tree_of(name, candidate)
    if not found then return nil, message, code end
    source.fetched[name] = found
    return found.requires
  end

  ---Makes sure the tree of a locked package is in the cache (fetching it, hash-checked).
  ---@param pkg {name: string, tree: string, commit?: string, version: string, source?: string}
  ---@return string? dir
  ---@return string? message
  ---@return string? code E1203, E1207
  function source.ensure(pkg)
    local dir = fetch.have(pkg.tree)
    if dir then return dir end
    local trusted, trust_message, trust_code = fetch.check_root()
    if not trusted then return nil, trust_message, trust_code end
    if fetch.offline(opts) then
      return nil,
        t("{name} {version} ({tree}) is not in the cache, and --offline (or LUNA_OFFLINE=1) forbids the network",
          { name = pkg.name, version = pkg.version, tree = pkg.tree }), "E1207"
    end
    local hash, got, code = git.fetch(pkg.name, pkg.commit, opts)
    if not hash then return nil, got, code end
    if hash ~= pkg.tree then
      return nil, t("{name} {version}: the files the host serves hash to {actual}, and Luna.lock pins {expected}",
        { name = pkg.name, version = pkg.version, actual = hash, expected = pkg.tree }), "E1203"
    end
    return got
  end

  return source
end

return sources
