-- scripts/lib/build_info.lua: the fields of a build, read from fixture .git trees.
package.path = "./?.lua;" .. package.path
local test = require("@std.test")
local build_info = require("scripts.lib.build_info")

local A = string.rep("a", 40)
local B = string.rep("b", 40)

local function memory(files, refused)
  return {
    read = function(path)
      for _, prefix in ipairs(refused or {}) do
        if path:sub(1, #prefix) == prefix then return nil, "read of " .. path .. " refused", "permission" end
      end
      return files[path]
    end,
    exists = function(path)
      if files[path] ~= nil then return true end
      for name in pairs(files) do
        if name:sub(1, #path + 1) == path .. "/" then return true end
      end
      return false
    end,
  }
end

local function info(files, base, refused)
  local commit, release, problem = build_info.git("r", memory(files, refused), base or "0.2.0")
  return build_info.fields({
    base = base or "0.2.0",
    commit = commit,
    release = release,
    problem = problem,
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

test("a repository whose commit cannot be found is `unknown`, never a plain release", function()
  -- an unborn branch (or a ref that is not there)
  local f = info({ ["r/.git/HEAD"] = "ref: refs/heads/gone\n" })
  test.eq(f.commit, "")
  test.eq(f.channel, "unknown")
  test.eq(f.version, "0.2.0-unknown")
  test.ok(f.warning:find("refs/heads/gone", 1, true), f.warning)
  -- reftable
  f = info({ ["r/.git/HEAD"] = "ref: refs/heads/.invalid\n", ["r/.git/reftable/tables.list"] = "x" })
  test.eq(f.version, "0.2.0-unknown")
  test.ok(f.warning:find("reftable", 1, true), f.warning)
  -- a HEAD that is neither
  test.eq(info({ ["r/.git/HEAD"] = "garbage\n" }).channel, "unknown")
  -- a .git that is there but unreadable
  test.eq(info({ ["r/.git/config"] = "x" }).channel, "unknown")
  -- no .git: a source tarball
  test.eq(info({}).channel, "")
end)

test("a worktree whose git directory the sandbox refuses is `unknown`, and says what was refused", function()
  local files = {
    ["r/.git"] = "gitdir: /w/wt\n",
    ["/w/wt/HEAD"] = "ref: refs/heads/x\n",
    ["/w/wt/refs/heads/x"] = A,
  }
  local f = info(files, nil, { "/w/" })
  test.eq(f.version, "0.2.0-unknown")
  test.ok(f.warning:find("/w/wt", 1, true) and f.warning:find("refused", 1, true), f.warning)
  test.eq(info(files).commit, A, "granted: the commit")
end)

test("symbolic refs are followed five deep, and a cycle is unresolved", function()
  local files = {
    ["r/.git/HEAD"] = "ref: refs/heads/a\n",
    ["r/.git/refs/heads/a"] = "ref: refs/heads/b\n",
    ["r/.git/refs/heads/b"] = "ref: refs/heads/a\n",
  }
  test.eq(info(files).channel, "unknown")
  files = { ["r/.git/HEAD"] = "ref: refs/heads/r0\n", ["r/.git/refs/heads/r5"] = A }
  for i = 0, 4 do files["r/.git/refs/heads/r" .. i] = "ref: refs/heads/r" .. (i + 1) .. "\n" end
  test.eq(info(files).commit, A, "five links")
  files["r/.git/refs/heads/r5"] = "ref: refs/heads/r6\n"
  files["r/.git/refs/heads/r6"] = A
  test.eq(info(files).channel, "unknown", "six links")
end)

test("a ref stays inside the git directory, and a sha is 40 or 64 hex characters", function()
  local f = info({ ["r/.git/HEAD"] = "ref: ../../x\n", ["r/x"] = A })
  test.eq(f.channel, "unknown")
  f = info({ ["r/.git/HEAD"] = "ref: refs/../../x\n", ["r/.git/refs/../../x"] = A })
  test.eq(f.channel, "unknown")
  f = info({ ["r/.git/HEAD"] = "ref: /etc/passwd\n" })
  test.eq(f.channel, "unknown")
  test.eq(info({ ["r/.git/HEAD"] = string.rep("a", 41) }).channel, "unknown", "41 characters")
  test.eq(info({ ["r/.git/HEAD"] = string.rep("a", 39) }).channel, "unknown", "39 characters")
  test.eq(info({ ["r/.git/HEAD"] = string.rep("a", 64) }).commit, string.rep("a", 64), "SHA-256")
  -- packed-refs: a short sha is no sha
  f = info({ ["r/.git/HEAD"] = "ref: refs/heads/m\n", ["r/.git/packed-refs"] = "abc12 refs/heads/m\n" })
  test.eq(f.channel, "unknown")
  -- a tag name that could leave refs/tags
  test.eq(info({ ["r/.git/HEAD"] = A, ["r/refs/tags/v0.2.0"] = A }, "../../r").channel, "creciente")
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

test("the name of a release comes from scripts/releases.txt", function()
  local text = "# names\n0.1.0 Alba   # the seed\n0.2.0 Lucero\n\n0.3.0 Cénit\r\n"
  test.eq(build_info.release_name(text, "0.1.0"), "Alba")
  test.eq(build_info.release_name(text, "0.2.0"), "Lucero")
  test.eq(build_info.release_name(text, "0.3.0"), "Cénit")
  test.eq(build_info.release_name(text, "0.4.0"), "")
  test.eq(build_info.release_name(text, "0.1"), "")
  test.eq(build_info.release_name("0.1.0\n", "0.1.0"), "")
  local fields = build_info.fields({
    base = "0.1.0",
    name = "Alba",
    commit = A,
    release = true,
    lua = "5",
    llvm = "2",
    target =
    "t",
  })
  test.eq(fields.name, "Alba")
  test.eq(fields.version, "0.1.0")
  test.ok(build_info.header(fields):find('#define LUNA_RELEASE_NAME  "Alba"', 1, true))
end)

test("the header has every field and no date", function()
  local text = build_info.header(info({ ["r/.git/HEAD"] = A }))
  for _, name in ipairs({ "LUNA_VERSION", "LUNA_VERSION_BASE", "LUNA_RELEASE_NAME", "LUNA_CHANNEL", "LUNA_COMMIT", "LUNA_LUA_VERSION",
    "LUNA_LLVM_VERSION", "LUNA_TARGET" }) do
    test.ok(text:find("#define " .. name .. " ", 1, true), name)
  end
  test.ok(text:find('"0.2.0-creciente+aaaaaaa"', 1, true))
  test.ok(not text:find("__DATE__", 1, true))
end)

test("the header escapes line breaks and other controls in a field", function()
  local fields = info({ ["r/.git/HEAD"] = A })
  fields.base = 'a"b\\c\nd\re\1f'
  local text = build_info.header(fields)
  test.ok(text:find('"a\\"b\\\\c\\nd\\re\\001f"', 1, true), text)
  test.ok(not text:find("\n\n\n", 1, true))
  for line in text:gmatch("[^\n]+") do
    test.ok(not line:find("[%c]"), line)
  end
end)

test("luna version shows the name of a release only", function()
  local version = dofile("src/cmd/lib/version.lua")
  local sha = string.rep("a", 40)
  test.eq(version.line({ base = "0.1.0", name = "Alba", channel = "", commit = sha }), "0.1.0 Alba (aaaaaaa)")
  test.eq(version.line({ base = "0.1.0", name = "Alba", channel = "creciente", commit = sha }),
    "0.1.0 creciente (aaaaaaa)")
  test.eq(version.line({ base = "0.4.0", name = "", channel = "", commit = "" }), "0.4.0")
  local text = version.verbose({
    version = "0.1.0",
    base = "0.1.0",
    name = "Alba",
    channel = "",
    commit = sha,
    lua = "5.1.5",
    llvm = "22",
    target =
    "t",
  }, 3)
  test.ok(text:find("name:        Alba", 1, true), text)
end)
