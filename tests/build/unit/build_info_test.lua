-- scripts/lib/build_info.lua: the fields of a build, read from fixture .git trees.
package.path = "./?.lua;" .. package.path
local test = require("@std.test")
local build_info = require("scripts.lib.build_info")

local A = string.rep("a", 40)
local B = string.rep("b", 40)

local function memory(files)
  return { read = function(path) return files[path] end }
end

local function info(files, base)
  local commit, release = build_info.git("r", memory(files), base or "0.2.0")
  return build_info.fields({
    base = base or "0.2.0",
    commit = commit,
    release = release,
    lua = "5.1.5",
    llvm = "22.1.3",
    target = "x86_64-unknown-linux-musl",
  })
end

test("a loose ref gives a build of a commit", function()
  local f = info({ ["r/.git/HEAD"] = "ref: refs/heads/moon\n", ["r/.git/refs/heads/moon"] = A .. "\n" })
  test.eq(f.commit, A)
  test.eq(f.channel, "creciente")
  test.eq(f.version, "0.2.0-creciente+aaaaaaa")
end)

test("a packed ref", function()
  local f = info({
    ["r/.git/HEAD"] = "ref: refs/heads/moon\n",
    ["r/.git/packed-refs"] = "# pack-refs with: peeled fully-peeled sorted \n" .. B .. " refs/heads/other\n" .. A
      .. " refs/heads/moon\n",
  })
  test.eq(f.commit, A)
  test.eq(f.version, "0.2.0-creciente+aaaaaaa")
end)

test("a detached HEAD", function()
  local f = info({ ["r/.git/HEAD"] = B .. "\n" })
  test.eq(f.commit, B)
  test.eq(f.version, "0.2.0-creciente+bbbbbbb")
end)

test("a loose release tag makes a release", function()
  local f = info({
    ["r/.git/HEAD"] = "ref: refs/heads/main\n",
    ["r/.git/refs/heads/main"] = A,
    ["r/.git/refs/tags/v0.2.0"] = A,
  })
  test.eq(f.version, "0.2.0")
  test.eq(f.channel, "")
  test.eq(f.commit, A)
end)

test("a packed release tag, annotated or not", function()
  local head = { ["r/.git/HEAD"] = A }
  head["r/.git/packed-refs"] = A .. " refs/tags/v0.2.0\n"
  test.eq(info(head).version, "0.2.0")
  head["r/.git/packed-refs"] = B .. " refs/tags/v0.2.0\n^" .. A .. "\n"
  test.eq(info(head).version, "0.2.0")
end)

test("a tag on another commit, or of another version, is not a release", function()
  local files = { ["r/.git/HEAD"] = A, ["r/.git/refs/tags/v0.2.0"] = B }
  test.eq(info(files).channel, "creciente")
  files = { ["r/.git/HEAD"] = A, ["r/.git/refs/tags/v0.1.0"] = A }
  test.eq(info(files).channel, "creciente")
end)

test("no .git gives the base and no commit", function()
  local f = info({})
  test.eq(f.version, "0.2.0")
  test.eq(f.commit, "")
  test.eq(f.channel, "")
end)

test("a broken HEAD gives no commit", function()
  test.eq(info({ ["r/.git/HEAD"] = "ref: refs/heads/gone\n" }).commit, "")
end)

test("a worktree's .git file and its commondir", function()
  local f = info({
    ["r/.git"] = "gitdir: /w/wt\n",
    ["/w/wt/HEAD"] = "ref: refs/heads/x\n",
    ["/w/wt/commondir"] = "../..\n",
    ["/w/wt/../../refs/heads/x"] = A,
  })
  test.eq(f.commit, A)
end)

test("the version of Luna.toml, the LLVM tag and the Lua release", function()
  test.eq(build_info.package_version('[build]\nversion = "9"\n[package]\nname = "x"\nversion = "1.2.3"\n'), "1.2.3")
  test.eq(build_info.package_version('[package]\nname = "x"\n'), nil)
  test.eq(build_info.llvm_version("# c\nllvm-tag  llvmorg-22.1.3\n"), "22.1.3")
  test.eq(build_info.lua_version('#define LUA_RELEASE\t"Lua 5.1.5"\n'), "5.1.5")
end)

test("the header has every field and no date", function()
  local text = build_info.header(info({ ["r/.git/HEAD"] = A }))
  for _, name in ipairs({ "LUNA_VERSION", "LUNA_VERSION_BASE", "LUNA_CHANNEL", "LUNA_COMMIT", "LUNA_LUA_VERSION",
    "LUNA_LLVM_VERSION", "LUNA_TARGET" }) do
    test.ok(text:find("#define " .. name .. " ", 1, true), name)
  end
  test.ok(text:find('"0.2.0-creciente+aaaaaaa"', 1, true))
  test.ok(not text:find("__DATE__", 1, true))
end)
