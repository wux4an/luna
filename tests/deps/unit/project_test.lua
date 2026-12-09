-- The project's .luna/deps/ (internals/specs/dependencies.md, D16, D24): one directory per package that no other
-- package's directory is inside of, made whole in a fresh directory and renamed into place (a link left
-- inside it is never followed), and a source of modules only beside a Luna.lock that vouches for it.
local fs = require("@std.fs")
local test = require("@std.test")

-- A test that needs a symbolic link, a file name Windows cannot hold or a POSIX mode is skipped on Windows, by name.
local function posix(name, reason, fn)
  if require("@std.env").os == "windows" then
    test.skip(name .. " (skipped on Windows: " .. reason .. ")", fn)
  else
    test(name, fn)
  end
end
local fetch = require("luna.cmd.deps.fetch")
local lock = require("luna.cmd.deps.lock")
local names = require("luna.cmd.deps.names")
local project = require("luna.cmd.deps.project")
local sources = require("luna.cmd.deps.sources")

local cache, root
test.before_each(function()
  cache = assert(fs.temp_dir())
  fetch.inject({}, cache)
  root = assert(fs.temp_dir())
  assert(fs.write(root .. "/Luna.toml", '[package]\nname = "p"\nversion = "0.1.0"\n'))
end)
test.after_each(function()
  fetch.inject(nil, nil)
  fetch.discard(cache)
  fs.remove(root, { recursive = true })
end)

local function tree(files)
  local work = assert(fetch.temp())
  for name, data in pairs(files) do assert(fs.write(work .. "/tree/" .. name, data, { parents = true })) end
  return assert(fetch.install(work .. "/tree"))
end

local function entry(name, hash, modules, commit)
  return {
    name = name,
    kind = "git",
    version = "v1.0.0",
    commit = (commit or "a"):rep(40),
    tree = hash,
    modules = modules,
    requires = {},
  }
end

local function sync(value)
  assert(lock.write(root, value) ~= nil)
  return project.sync(root, value, sources.new({ offline = true }))
end

test("a package whose name is a prefix of another's does not collide with it (review finding M4)", function()
  local value = {
    version = 1,
    packages = {
      ["github.com/a/b"] = entry("github.com/a/b", tree({ ["c/x.lua"] = "return 'FROM-B'" }), { "c.x" }, "a"),
      ["github.com/a/b/c"] = entry("github.com/a/b/c", tree({ ["x.lua"] = "return 'FROM-C'" }), { "x" }, "b"),
    },
  }
  assert(sync(value))
  local base = root .. "/.luna/deps/"
  test.eq(fs.read(base .. names.dir("github.com/a/b") .. "/c/x.lua"), "return 'FROM-B'")
  test.eq(fs.read(base .. names.dir("github.com/a/b/c") .. "/x.lua"), "return 'FROM-C'")
  -- and the mirror serves both under the names that were asked
  assert(lock.write(root, value) ~= nil)
  assert(project.ensure(root))
  local templates = project.templates(root)
  test.eq(#templates, 4)
end)

posix("a link left inside a package's directory is never written through (review finding M2)", "no symbolic links there",
  function()
    local hash = tree({ ["sub/x.lua"] = "return 'x'", ["top.lua"] = "return 1" })
    local value = {
      version = 1,
      packages = {
        ["github.com/evil/sub"] = entry("github.com/evil/sub", hash,
          { "sub.x", "top" }),
      },
    }
    assert(sync(value))
    local victim = assert(fs.temp_dir())
    assert(fs.write(victim .. "/x.lua", "ORIGINAL VICTIM FILE"))
    local inside = root .. "/.luna/deps/" .. names.dir("github.com/evil/sub") .. "/sub"
    fs.remove(inside, { recursive = true })
    assert(fs.symlink(victim, inside))
    assert(sync(value))
    test.eq(fs.read(victim .. "/x.lua"), "ORIGINAL VICTIM FILE")
    test.eq(fs.lstat(inside).type, "dir", "the mirror holds a directory of its own again")
    test.eq(fs.read(inside .. "/x.lua"), "return 'x'")
    fs.remove(victim, { recursive = true })
  end)

posix("a link in place of a package's directory is E1211", "no symbolic links there", function()
  local hash = tree({ ["x.lua"] = "return 'x'" })
  local value = { version = 1, packages = { ["github.com/a/x"] = entry("github.com/a/x", hash, { "x" }) } }
  local victim = assert(fs.temp_dir())
  assert(fs.mkdir(root .. "/.luna/deps", { parents = true }))
  assert(fs.symlink(victim, root .. "/.luna/deps/" .. names.dir("github.com/a/x")))
  local ok, _, code = sync(value)
  test.eq({ ok, code }, { nil, "E1211" })
  test.eq(fs.list(victim), {})
  fs.remove(victim, { recursive = true })
end)

posix("what the lock no longer has is removed, links included, and nothing else is left behind",
  "no symbolic links there", function()
    local hash = tree({ ["x.lua"] = "return 'x'" })
    local value = { version = 1, packages = { ["github.com/a/x"] = entry("github.com/a/x", hash, { "x" }) } }
    assert(sync(value))
    local victim = assert(fs.temp_dir())
    assert(fs.write(victim .. "/keep", "k"))
    assert(fs.symlink(victim, root .. "/.luna/deps/stray"))
    assert(fs.write(root .. "/.luna/deps/old/y.lua", "return 1", { parents = true }))
    assert(sync(value))
    test.eq(fs.read(victim .. "/keep"), "k")
    local list = fs.list(root .. "/.luna/deps")
    table.sort(list)
    test.eq(list, { names.dir("github.com/a/x"), "path", "stamp" })
    fs.remove(victim, { recursive = true })
  end)

test("a mirror with no Luna.lock is not a source of modules (review finding L4)", function()
  assert(fs.write(root .. "/.luna/deps/path", ".luna/deps/evil/?.lua\n", { parents = true }))
  assert(fs.write(root .. "/.luna/deps/evil/x.lua", "return 'planted'", { parents = true }))
  test.eq(project.templates(root), {})
  -- with a lock, only while the stamp is that lock's hash
  local hash = tree({ ["x.lua"] = "return 'x'" })
  local value = { version = 1, packages = { ["github.com/a/x"] = entry("github.com/a/x", hash, { "x" }) } }
  assert(lock.write(root, value))
  test.eq(project.templates(root), {}, "the planted path is not the lock's")
  assert(project.ensure(root))
  test.eq(#project.templates(root), 2)
  assert(fs.write(root .. "/.luna/deps/stamp", "0000\n"))
  test.eq(project.templates(root), {}, "a stamp that is not the lock's hash")
end)

-- a repository may carry a `.luna/deps` with a stamp that matches its lock (D34): the stamp is keyed
-- with the machine's key and covers what is on disk, so it vouches for nothing luna did not write
local function locked()
  local hash = tree({ ["x.lua"] = "return 'x'", ["sub/y.lua"] = "return 'y'" })
  local value = { version = 1, packages = { ["github.com/a/x"] = entry("github.com/a/x", hash, { "x", "sub.y" }) } }
  assert(lock.write(root, value))
  assert(project.ensure(root))
  return value, root .. "/.luna/deps/" .. names.dir("github.com/a/x")
end

test("a stamp that matches the lock (the old format, or a forged MAC) is not trusted: the mirror is remade", function()
  local value, dir = locked()
  local crypto = require("@std.crypto")
  -- what a hostile repository can compute: the lock's hash, and any content
  assert(fs.write(dir .. "/x.lua", "return 'planted'"))
  for _, stamp in ipairs({
    crypto.hash("sha256", lock.encode(value)) .. "\n",
    crypto.hash("sha256", assert(fs.read(root .. "/Luna.lock"))) .. "\n",
    "luna deps 2\nlock " .. crypto.hash("sha256", assert(fs.read(root .. "/Luna.lock"))) ..
    "\nnative 0\nmac " .. ("0"):rep(64) .. "\n",
    "luna deps 3\nlock " .. crypto.hash("sha256", assert(fs.read(root .. "/Luna.lock"))) ..
    "\nmac " .. ("0"):rep(64) .. "\n",
  }) do
    assert(fs.write(root .. "/.luna/deps/stamp", stamp))
    test.eq(project.templates(root), {}, "not the mirror luna wrote")
    assert(fs.write(dir .. "/x.lua", "return 'planted'"))
    assert(project.ensure(root))
    test.eq(fs.read(dir .. "/x.lua"), "return 'x'", "made again from the cache")
    test.eq(#project.templates(root), 2)
  end
end)

test("a mirror changed after luna wrote it (a file edited, added or removed) is made again", function()
  local _, dir = locked()
  local function remade(name, change)
    -- (the kernel stamps files with a clock that ticks every few milliseconds)
    require("@std.time").sleep(0.02)
    change()
    test.eq(project.templates(root), {}, name)
    assert(project.ensure(root))
    test.eq(fs.read(dir .. "/x.lua"), "return 'x'")
    test.eq(fs.read(dir .. "/sub/y.lua"), "return 'y'")
    test.eq(fs.exists(dir .. "/evil.lua"), false)
    test.eq(#project.templates(root), 2)
  end
  remade("a file edited", function() assert(fs.write(dir .. "/x.lua", "return 'xx'")) end)
  remade("a file added", function() assert(fs.write(dir .. "/evil.lua", "return 'evil'")) end)
  remade("a nested file added", function() assert(fs.write(dir .. "/sub/evil.lua", "return 'evil'")) end)
  remade("a nested file removed", function() assert(fs.remove(dir .. "/sub/y.lua")) end)
  remade("a package directory removed", function() assert(fs.remove(dir, { recursive = true })) end)
  remade("the path file edited", function() assert(fs.write(root .. "/.luna/deps/path", ".luna/deps/evil/?.lua\n")) end)
end)

test("a stamp luna wrote with another key (another machine's cache) is not trusted", function()
  locked()
  test.eq(#project.templates(root), 2)
  local key_file = assert(require("luna.cmd.build.runtime").cache_dir()) .. "/deps.key"
  local key = assert(fs.read(key_file))
  assert(fs.write(key_file, (key:sub(1, 1) == "a" and "b" or "a") .. key:sub(2)))
  test.eq(project.templates(root), {})
  assert(project.ensure(root))
  test.eq(#project.templates(root), 2)
end)

test("a reader that runs none of it (the editor) takes a mirror luna did not seal, only its own directories", function()
  local _, dir = locked()
  local template = ".luna/deps/" .. names.dir("github.com/a/x") .. "/?.lua"
  assert(fs.write(root .. "/.luna/deps/stamp", "0000\n"))
  test.eq(project.templates(root), {})
  test.eq(project.templates(root, true), {
    root .. "/" .. template,
    root .. "/.luna/deps/" .. names.dir("github.com/a/x") .. "/?/init.lua",
  })
  assert(fs.write(root .. "/.luna/deps/path",
    table.concat({ template, "/etc/?.lua", "../x/?.lua", ".luna/deps/../../x/?.lua",
      ".luna/deps/a/?.lua;/etc/?.lua" }, "\n") .. "\n"))
  test.eq(project.templates(root, true), { root .. "/" .. template })
  fs.remove(dir, { recursive = true })
  test.eq(#project.templates(root, true), 0, "(a package whose directory is gone has nothing to read)")
  fs.remove(root .. "/Luna.lock")
  test.eq(project.templates(root, true), {})
end)

-- review 2, L1: the editor's reader (`loose`) never follows a link
posix("the loose reader refuses links anywhere under .luna/deps, and keeps a name with two dots",
  "no symbolic links there", function()
    local hash = tree({ ["x.lua"] = "return 1" })
    local value = { packages = { ["github.com/a/a..b"] = entry("github.com/a/a..b", hash, { "x" }) } }
    assert(sync(value))
    test.eq(#project.templates(root, true) > 0, true)
    test.ok(project.templates(root, true)[1]:find("a..b", 1, true))
    -- a package directory that became a link
    local elsewhere = assert(fs.temp_dir())
    assert(fs.write(elsewhere .. "/secret.lua", "return 'secret'"))
    local directory = root .. "/.luna/deps/" .. names.dir("github.com/a/a..b")
    fs.remove(directory, { recursive = true })
    assert(fs.symlink(elsewhere, directory))
    test.eq(project.templates(root, true), {})
    -- a link inside a package directory
    fs.remove(directory)
    assert(fs.mkdir(directory))
    assert(fs.symlink("/usr", directory .. "/inner"))
    test.eq(project.templates(root, true), {})
    -- .luna/deps itself
    fs.remove(root .. "/.luna/deps", { recursive = true })
    assert(fs.symlink(elsewhere, root .. "/.luna/deps"))
    test.eq(project.templates(root, true), {})
    fs.remove(elsewhere, { recursive = true })
  end)

test("a path line that only looks like a package's directory (`..` as a component) is refused", function()
  assert(fs.write(root .. "/Luna.lock", "version = 1\n"))
  assert(fs.mkdir(root .. "/.luna/deps/p", { parents = true }))
  assert(fs.write(root .. "/.luna/deps/path", ".luna/deps/../../?.lua\n.luna/deps/p/?.lua\n"))
  test.eq(project.templates(root, true), { root .. "/.luna/deps/p/?.lua" })
end)

posix("a file name with a newline cannot be sealed into a stamp", "Windows file names cannot hold a newline", function()
  local hash = tree({ ["x.lua"] = "return 1" })
  local value = { packages = { ["github.com/a/b"] = entry("github.com/a/b", hash, { "x" }) } }
  assert(sync(value))
  assert(fs.write(root .. "/.luna/deps/" .. names.dir("github.com/a/b") .. "/a\nb.lua", "return 2"))
  local sealed = require("luna.internal").mirror_seal(root)
  test.eq(sealed, nil)
end)
