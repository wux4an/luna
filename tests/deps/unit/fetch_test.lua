-- Tree hashes (Go's dirhash h1:) and the fetching of trees: HTTPS only,
-- limits, extraction, the cache, offline (internals/specs/dependencies.md).
dofile("tests/lib/english.lua") -- the messages compared here are English, whatever the shell's language
local archive = require("@std.archive")
local async = require("@std.async")
local fs = require("@std.fs")
local server = require("@std.http.server")
local test = require("@std.test")

-- A test that needs a symbolic link (or a POSIX mode) is skipped on Windows, by name, with the reason.
local function posix(name, reason, fn)
  if require("@std.env").os == "windows" then
    test.skip(name .. " (skipped on Windows: " .. reason .. ")", fn)
  else
    test(name, fn)
  end
end
local fetch = require("luna.cmd.deps.fetch")
local tree = require("luna.cmd.deps.tree")

-- sha256sum + base64, outside luna, of "<sha>  abc\n<sha>  xyz\n" for the contents "data for <name>".
local VECTOR = "h1:EP6WfDoQTSk9klnxcjriWJOGztueJUywHNmWeq+efB8="
local ABC = "c807b6b431cbbfff4dcc032527d0e106e7f76e6aa20b3cab70fa00154144f351"
local XYZ = "1a163d344504db00bdf3944d1b36c771245f19cc90df3dc2e5ca78d25d19d51e"

test.describe("tree hashes", function()
  test("Go's dirhash: sorted `<sha256>  <path>` lines, sha256, base64", function()
    test.eq(tree.of_files({ { path = "xyz", sha256 = XYZ }, { path = "abc", sha256 = ABC } }), VECTOR)
    test.eq(tree.of_files({ { path = "abc", sha256 = ABC }, { path = "xyz", sha256 = XYZ } }), VECTOR,
      "order given does not matter")
  end)

  posix("a directory: regular files only, links and empty directories do not count", "no symbolic links or modes there",
    function()
      local dir = assert(fs.temp_dir())
      assert(fs.write(dir .. "/xyz", "data for xyz"))
      assert(fs.write(dir .. "/sub/abc", "data for abc", { parents = true }))
      local nested = assert(tree.hash_dir(dir))
      test.ok(nested:find("^h1:"), nested)
      assert(fs.mkdir(dir .. "/empty"))
      assert(fs.symlink("xyz", dir .. "/link"))
      test.eq((tree.hash_dir(dir)), nested)
      -- the same files flat: "abc" and "xyz" give the vector
      local flat = assert(fs.temp_dir())
      assert(fs.write(flat .. "/xyz", "data for xyz"))
      assert(fs.write(flat .. "/abc", "data for abc"))
      test.eq((tree.hash_dir(flat)), VECTOR)
      fs.remove(dir, { recursive = true })
      fs.remove(flat, { recursive = true })
    end)

  test("a changed byte, a renamed file or an added file changes the hash", function()
    local dir = assert(fs.temp_dir())
    assert(fs.write(dir .. "/a.lua", "return 1"))
    local before = assert(tree.hash_dir(dir))
    assert(fs.write(dir .. "/a.lua", "return 2"))
    local changed = assert(tree.hash_dir(dir))
    assert(fs.rename(dir .. "/a.lua", dir .. "/b.lua"))
    local renamed = assert(tree.hash_dir(dir))
    test.ok(before ~= changed and changed ~= renamed and before ~= renamed)
    fs.remove(dir, { recursive = true })
  end)
end)

-- A server that plays a host: /ok.tar.gz, /redirect, /plain (a redirect to http://), /loop, /missing, /big.
local running = {}
test.after_each(function()
  for _, stop in ipairs(running) do stop() end
  running = {}
  fetch.inject(nil, nil)
end)

local function build_archive(files)
  local dir = assert(fs.temp_dir())
  local path = dir .. "/pkg.tar.gz"
  local w = assert(archive.writer(path))
  for name, content in pairs(files) do assert(w:add(name, content)) end
  assert(w:finish())
  local data = assert(fs.read(path))
  fs.remove(dir, { recursive = true })
  return data
end

local function start(archive_data)
  local app = server.app()
  app:get("/ok.tar.gz", function(c) return c:send(archive_data) end)
  app:get("/redirect", function(c) return c:redirect("/ok.tar.gz", 302) end)
  app:get("/plain", function(c) return c:redirect("http://example.org/x", 302) end)
  app:get("/loop", function(c) return c:redirect("/loop", 302) end)
  app:get("/big", function(c) return c:send(("x"):rep(2048)) end)
  local ready, port = async.event(), nil
  app:on("listen", function(info)
    port = info.addresses[1].port
    ready:set()
  end)
  local task = async.spawn(function() app:listen("127.0.0.1:0") end)
  ready:wait()
  running[#running + 1] = function()
    app:shutdown(1)
    task:wait()
  end
  fetch.inject({ ["host.test"] = "http://127.0.0.1:" .. port }, assert(fs.temp_dir()))
  return port
end

test.describe("downloads", function()
  test("a host named in the test map is reached on loopback; redirects are followed", function()
    start(build_archive({ ["x-1/a.lua"] = "return 1" }))
    local body = assert(fetch.get("https://host.test/ok.tar.gz"))
    test.ok(#body > 20)
    test.eq(assert(fetch.get("https://host.test/redirect")), body)
  end)

  test("only https: a plain URL, a redirect to http, an unknown host's override", function()
    start(build_archive({ ["x-1/a.lua"] = "return 1" }))
    local body, message, code = fetch.get("http://host.test/ok.tar.gz")
    test.eq({ body, code }, { nil, "E1209" })
    test.ok(message:find("https", 1, true), message)
    _, _, code = fetch.get("https://host.test/plain")
    test.eq(code, "E1209")
    -- a map that points anywhere but loopback is an error (E1214), before any request: never ignored
    fetch.inject({ ["host.test"] = "http://example.org:1" })
    local _, bad, invalid = fetch.get("https://host.test/ok.tar.gz", { timeout = 2 })
    test.eq(invalid, "E1214")
    test.ok(bad:find("example.org", 1, true) and bad:find("LUNA_DEPS_TEST_HOSTS", 1, true), bad)
  end)

  test("a status, a loop, a limit: E1209 with the URL", function()
    start("")
    local _, message, code = fetch.get("https://host.test/nothing")
    test.eq(code, "E1209")
    test.ok(message:find("host.test/nothing", 1, true) and message:find("404", 1, true), message)
    _, message, code = fetch.get("https://host.test/loop")
    test.eq(code, "E1209")
    test.ok(message:find("redirects", 1, true), message)
    _, _, code = fetch.get("https://host.test/big", { max = 100 })
    test.eq(code, "E1209")
  end)

  test("offline never touches the network: E1207", function()
    local body, message, code = fetch.get("https://host.test/ok.tar.gz", { offline = true })
    test.eq({ body, code }, { nil, "E1207" })
    test.ok(message:find("offline", 1, true), message)
  end)
end)

test.describe("the cache", function()
  test("an archive becomes a read-only tree named by its hash", function()
    start(build_archive({ ["pkg-1/a.lua"] = "return 1", ["pkg-1/lib/b.lua"] = "return 2" }))
    local body = assert(fetch.get("https://host.test/ok.tar.gz"))
    local hash, dir = assert(fetch.install_archive(body, { from = "https://host.test/ok.tar.gz" }))
    test.ok(hash:find("^h1:"), hash)
    test.eq(fs.read(dir .. "/a.lua"), "return 1")
    test.eq(fs.read(dir .. "/lib/b.lua"), "return 2")
    test.eq(fetch.have(hash), dir)
    test.eq(fetch.verify(hash), true)
    local ok = fs.write(dir .. "/a.lua", "changed")
    test.eq(ok, nil, "read-only")
    -- the same files again: the same tree, no second copy
    local again, again_dir = assert(fetch.install_archive(body))
    test.eq({ again, again_dir }, { hash, dir })
    test.eq(#assert(fs.list(fetch.root())), 2, "the tree and tmp")
    test.eq(#assert(fs.list(fetch.root() .. "/tmp")), 0, "no temporary left")
  end)

  test("a tree changed in the cache is E1203 with both hashes", function()
    start(build_archive({ ["pkg-1/a.lua"] = "return 1" }))
    local hash, dir = assert(fetch.install_archive(assert(fetch.get("https://host.test/ok.tar.gz"))))
    fs.chmod(dir, "755")
    fs.chmod(dir .. "/a.lua", "644")
    assert(fs.write(dir .. "/a.lua", "return 666"))
    local ok, message, code = fetch.verify(hash)
    test.eq({ ok, code }, { nil, "E1203" })
    test.ok(message:find(hash, 1, true), message)
    test.eq((fetch.verify("h1:" .. ("A"):rep(43) .. "=")), nil)
    fetch.discard(dir)
  end)

  test("verify with a memo hashes a tree once, and never one this process just wrote", function()
    start(build_archive({ ["pkg-1/a.lua"] = "return 1" }))
    local hash, dir = assert(fetch.install_archive(assert(fetch.get("https://host.test/ok.tar.gz"))))
    local hashed, original = 0, tree.hash_dir
    tree.hash_dir = function(...)
      hashed = hashed + 1
      return original(...)
    end
    local memo = {}
    test.eq({ fetch.verify(hash, memo) }, { true })
    test.eq(hashed, 0, "written by this process: hashed as it was made")
    test.eq({ fetch.verify(hash) }, { true })
    test.eq(hashed, 1, "without a memo it always hashes")
    -- a tree some other luna wrote: hashed once per memo
    fetch.inject({ ["host.test"] = "http://127.0.0.1:1" }, fetch.root():gsub("/deps$", ""))
    local other = {}
    test.eq({ fetch.verify(hash, other) }, { true })
    test.eq({ fetch.verify(hash, other) }, { true })
    tree.hash_dir = original
    fetch.discard(dir)
    test.ok(hashed >= 1)
  end)

  test("a tree that a download made is remembered by its URL: the archive is not downloaded again", function()
    local dir = assert(fs.temp_dir())
    fetch.inject({}, dir)
    local hash = assert(fetch.install_archive(build_archive({ ["pkg-1/a.lua"] = "return 1" })))
    test.eq({ fetch.remembered("https://x.test/a.tar.gz") }, {})
    fetch.remember("https://x.test/a.tar.gz", hash)
    test.eq((fetch.remembered("https://x.test/a.tar.gz")), hash)
    test.eq({ fetch.remembered("https://x.test/b.tar.gz") }, {}, "another URL")
    -- the tree gone from the cache: not remembered
    fetch.discard(assert(fetch.have(hash)))
    test.eq({ fetch.remembered("https://x.test/a.tar.gz") }, {})
    -- an index that is not a hash is no answer
    assert(fs.write(dir .. "/deps/index/" .. require("luna.internal").sha256("https://x.test/c"), "../../etc\n",
      { parents = true }))
    test.eq({ fetch.remembered("https://x.test/c") }, {})
    fs.remove(dir, { recursive = true })
  end)

  test("an archive that is not one is refused and leaves nothing", function()
    start("")
    local hash, message, code = fetch.install_archive("this is not an archive", { from = "https://host.test/x" })
    test.eq({ hash, code }, { nil, "E1209" })
    test.ok(message:find("host.test/x", 1, true), message)
    test.eq(#assert(fs.list(fetch.root() .. "/tmp")), 0)
  end)
end)

test.describe("test hosts must be this machine (review finding L3)", function()
  test("a base is honoured only as an http URL whose host is a loopback address, with no user name", function()
    for _, base in ipairs({ "http://127.0.0.1:80@no-such-host.invalid:8080", "http://evil.invalid:8080",
      "http://127.0.0.1.evil.invalid:80", "http://user:pw@127.0.0.1:80", "https://127.0.0.1:80", "http://10.0.0.1:80",
      "http://localhost.evil.invalid:80", "http://[::2]:80", "http://127.0.0.1@evil.invalid", "127.0.0.1:80", "" }) do
      test.eq(fetch.loopback(base), false, base)
    end
    for _, base in ipairs({ "http://127.0.0.1:4000", "http://localhost:4000/x", "http://[::1]:4000", "http://127.1:80",
      "http://127.0.0.1" }) do
      test.eq(fetch.loopback(base), true, base)
    end
  end)
end)

posix("discard removes a tree that an archive left unreadable, links not followed", "no symbolic links or modes there",
  function()
    local dir = assert(fs.temp_dir())
    local other = assert(fs.temp_dir())
    assert(fs.write(other .. "/keep", "k"))
    assert(fs.write(dir .. "/a/b/c.txt", "x", { parents = true }))
    assert(fs.symlink(other, dir .. "/a/link"))
    assert(fs.chmod(dir .. "/a/b", "000"))
    assert(fs.chmod(dir .. "/a", "500"))
    fetch.discard(dir)
    test.eq(fs.exists(dir), false)
    test.eq(fs.read(other .. "/keep"), "k")
    fs.remove(other, { recursive = true })
  end)

posix("a tree directory that is a link is not a tree of the cache (review 2, L2)", "no symbolic links or modes there",
  function()
    local cache = assert(fs.temp_dir())
    fetch.inject({}, cache)
    local dir = assert(fetch.temp())
    assert(fs.write(dir .. "/t/a.lua", "return 1", { parents = true }))
    local hash = assert(fetch.install(dir .. "/t"))
    local real = assert(fetch.have(hash))
    local moved = real .. ".moved"
    assert(fs.rename(real, moved))
    assert(fs.symlink(moved, real))
    test.eq(fetch.have(hash), nil)
    fs.remove(real)
    assert(fs.rename(moved, real))
    test.eq(fetch.have(hash), real)
    fetch.inject(nil, nil)
    fetch.discard(cache)
  end)
