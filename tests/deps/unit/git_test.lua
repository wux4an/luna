-- git dependencies against a local server that plays github.com: refs over
-- smart HTTP, archives of commits, a git package's modules.
package.path = "tests/deps/unit/?.lua;" .. package.path
local fs = require("@std.fs")
local test = require("@std.test")
local fetch = require("luna.cmd.deps.fetch")
local git = require("luna.cmd.deps.git")
local hosts = require("hosts")
local modules = require("luna.cmd.deps.modules")
local resolve = require("luna.cmd.deps.resolve")
local req = require("luna.cmd.deps.req")
local sources = require("luna.cmd.deps.sources")

local JSON_V1 = {
  ["json.lua"] = "return { version = 1 }",
  ["LICENSE"] = "MIT",
  ["test/test.lua"] = "-- tests",
  ["bench/bench.lua"] = "-- bench",
}
local JSON_V2 = { ["json.lua"] = "return { version = 2 }", ["LICENSE"] = "MIT" }

local current
local function start(spec)
  current = hosts.start(spec)
  fetch.inject(current.hosts(), assert(fs.temp_dir()))
  return current
end
test.after_each(function()
  if current then current.stop() end
  current = nil
  fetch.inject(nil, nil)
end)

local SPEC = function()
  return {
    repos = {
      ["rxi/json.lua"] = {
        versions = { { tag = "v0.1.0", files = JSON_V1 }, { tag = "v0.1.2", files = JSON_V2, annotated = true },
          { tag = "nightly", files = JSON_V1 }, { tag = "v0.2.0", files = JSON_V2 } },
        head = JSON_V2,
        branch = "master",
      },
      ["ana/notags"] = { head = { ["src/a.lua"] = "return 'a'" } },
    },
  }
end

test("refs: tags (peeled ones win), HEAD and its branch", function()
  start(SPEC())
  local refs = assert(git.refs("github.com/rxi/json.lua"))
  test.eq(refs.head, hosts.commit("rxi/json.lua", "HEAD"))
  test.eq(refs.branch, "master")
  local by_tag = {}
  for _, entry in ipairs(refs.tags) do by_tag[entry.tag] = entry.commit end
  test.eq(by_tag["v0.1.2"], hosts.commit("rxi/json.lua", "v0.1.2"), "the annotated tag's commit, not the tag object")
  local versions = {}
  for _, candidate in ipairs(git.versions(refs)) do versions[#versions + 1] = candidate.version end
  test.eq(versions, { "v0.1.0", "v0.1.2", "v0.2.0" }, "semver tags only")
end)

test("refs: a missing repository is E1210", function()
  start(SPEC())
  local refs, message, code = git.refs("github.com/nobody/nothing")
  test.eq({ refs, code }, { nil, "E1210" })
  test.ok(message:find("nobody/nothing", 1, true), message)
  local _, _, other = git.refs("github.com/ana/notags")
  test.eq(other, nil, "a repository without tags still has refs")
end)

test("commits by prefix: a tag's, the head's, a full unknown one, an unknown short one", function()
  start(SPEC())
  local refs = assert(git.refs("github.com/rxi/json.lua"))
  local tagged = hosts.commit("rxi/json.lua", "v0.1.0")
  local found = assert(git.commit(refs, tagged:sub(1, 8)))
  test.eq({ found.commit, found.version }, { tagged, "v0.1.0" })
  test.eq(assert(git.commit(refs, hosts.commit("rxi/json.lua", "HEAD"):sub(1, 7))).commit,
    hosts.commit("rxi/json.lua", "HEAD"))
  test.eq(assert(git.commit(refs, ("a"):rep(40))).commit, ("a"):rep(40), "a full hash is the archive's to judge")
  local _, message, code = git.commit(refs, "abcdef1")
  test.eq(code, "E1210")
  test.ok(message:find("40", 1, true), message)
end)

test("the archive URL by host kind", function()
  test.eq(git.archive_url("github", "github.com", "a/b", "c0"), "https://codeload.github.com/a/b/tar.gz/c0")
  test.eq(git.archive_url("gitlab", "gitlab.com", "g/s/b", "c0"), "https://gitlab.com/g/s/b/-/archive/c0/b-c0.tar.gz")
  test.eq(git.archive_url("forgejo", "codeberg.org", "a/b", "c0"), "https://codeberg.org/a/b/archive/c0.tar.gz")
  test.eq(git.archive_url("sourcehut", "git.sr.ht", "~a/b", "c0"), "https://git.sr.ht/~a/b/archive/c0.tar.gz")
end)

test("hosts: known by name, probed once, or E1208", function()
  start(SPEC())
  test.eq(git.kind("github.com"), "github")
  test.eq(git.kind("codeberg.org"), "forgejo")
  test.eq(git.kind("forge.example.org"), "forgejo", "its API answers")
  local kind, message, code = git.kind("git.unknown.example")
  test.eq({ kind, code }, { nil, "E1208" })
  test.ok(message:find("git.unknown.example", 1, true), message)
end)

test("fetching a commit gives its tree; the same files are the same tree", function()
  start(SPEC())
  local commit = hosts.commit("rxi/json.lua", "v0.1.2")
  local hash, dir = assert(git.fetch("github.com/rxi/json.lua", commit))
  test.eq(fs.read(dir .. "/json.lua"), JSON_V2["json.lua"])
  test.eq(fetch.verify(hash), true)
  local other = assert(git.fetch("github.com/rxi/json.lua", hosts.commit("rxi/json.lua", "v0.2.0")))
  test.eq(other, hash, "two commits with the same files are one tree")
  local missing, message, code = git.fetch("github.com/rxi/json.lua", ("b"):rep(40))
  test.eq({ missing, code }, { nil, "E1210" })
  test.ok(message:find(("b"):rep(40), 1, true), message)
end)

test("the modules of a tree: Luna.toml's directory, the root without noise, a project's dependencies", function()
  local dir = assert(fs.temp_dir())
  assert(fs.write(dir .. "/json.lua", "", { parents = true }))
  assert(fs.write(dir .. "/util/init.lua", "", { parents = true }))
  assert(fs.write(dir .. "/util/deep/x.lua", "", { parents = true }))
  assert(fs.write(dir .. "/test/t.lua", "", { parents = true }))
  assert(fs.write(dir .. "/.hidden/h.lua", "", { parents = true }))
  local root = assert(modules.of_tree(dir))
  test.eq(root.names, { "json", "util", "util.deep.x" })
  test.eq(root.modules.util, "util/init.lua")
  -- a repository with a src/ (or lua/, lib/) gives that directory's modules
  assert(fs.write(dir .. "/src/inner.lua", "", { parents = true }))
  local with_src = assert(modules.of_tree(dir))
  test.eq(with_src.names, { "inner" })
  test.eq(with_src.modules.inner, "src/inner.lua")
  fs.remove(dir .. "/src", { recursive = true })

  local project = assert(fs.temp_dir())
  assert(fs.write(project .. "/Luna.toml", [[
[package]
name = "lib"
version = "0.1.0"
[dependencies]
"github.com/rxi/json.lua" = "v0.1.0"
"github.com/kikito/inspect.lua" = "v3.0.0"
]]))
  assert(fs.write(project .. "/src/lib.lua", "", { parents = true }))
  assert(fs.write(project .. "/src/lib/part.lua", "", { parents = true }))
  assert(fs.write(project .. "/other.lua", ""))
  local info = assert(modules.of_tree(project))
  test.eq(info.names, { "lib", "lib.part" })
  test.eq(info.modules.lib, "src/lib.lua")
  test.eq({ info.requires[1].name, info.requires[2].name },
    { "github.com/kikito/inspect.lua", "github.com/rxi/json.lua" })

  assert(fs.write(project .. "/Luna.toml", '[package]\nname = "lib"\nversion = "0.1.0"\nmodules = "."\n'))
  test.eq(assert(modules.of_tree(project)).names, { "other", "src.lib", "src.lib.part" })
  assert(fs.write(project .. "/Luna.toml", '[dependencies]\n"github.com/a/b" = "v1"\n'))
  local bad, _, code = modules.of_tree(project)
  test.eq({ bad, code }, { nil, "E0603" })
  fs.remove(dir, { recursive = true })
  fs.remove(project, { recursive = true })
end)

test("resolving through the git source: the highest caret tag, with its tree remembered", function()
  start(SPEC())
  local source = sources.new()
  local graph = assert(resolve.run({
    roots = { ["github.com/rxi/json.lua"] = assert(req.parse("v0.1.0")) }, source = source }))
  local pkg = graph.packages["github.com/rxi/json.lua"]
  test.eq({ pkg.version, pkg.commit }, { "v0.1.2", hosts.commit("rxi/json.lua", "v0.1.2") })
  local fetched = source.fetched["github.com/rxi/json.lua"]
  test.eq(fetched.modules, { "json" })
  test.ok(fetched.tree:find("^h1:"))
end)

test("a locked package is ensured from the cache, or fetched and checked", function()
  start(SPEC())
  local source = sources.new()
  local commit = hosts.commit("rxi/json.lua", "v0.1.2")
  local hash = assert(git.fetch("github.com/rxi/json.lua", commit))
  local pkg = { name = "github.com/rxi/json.lua", kind = "git", version = "v0.1.2", commit = commit, tree = hash }
  local before = #current.log
  assert(source.ensure(pkg))
  test.eq(#current.log, before, "in the cache: no request")
  -- another cache: fetched again, and checked against the lock
  fetch.inject(current.hosts(), assert(fs.temp_dir()))
  assert(source.ensure(pkg))
  test.ok(#current.log > before)
  -- the host serves other bytes for the commit: E1203, both hashes
  fetch.inject(current.hosts(), assert(fs.temp_dir()))
  pkg.tree = "h1:" .. ("A"):rep(43) .. "="
  local dir, message, code = source.ensure(pkg)
  test.eq({ dir, code }, { nil, "E1203" })
  test.ok(message:find(pkg.tree, 1, true) and message:find(hash, 1, true), message)
  -- offline
  fetch.inject(current.hosts(), assert(fs.temp_dir()))
  local _, offline_message, offline_code = sources.new({ offline = true }).ensure(pkg)
  test.eq(offline_code, "E1207")
  test.ok(offline_message:find("offline", 1, true), offline_message)
end)
