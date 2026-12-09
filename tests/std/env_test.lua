-- @std.env (internals/specs/std-env.md). Runs with `luna test` and as a built
-- binary (tests/std/binaries.sh passes LUNA_TARGET: the target it built).
local env = require("@std.env")
local fs = require("@std.fs")
local test = require("@std.test")

-- Runs fn with the variables of `vars` set (false: unset), then restores them.
local function with_env(vars, fn)
  local saved = {}
  for name, value in pairs(vars) do
    saved[name] = os.getenv(name) or false
    if value then
      assert(env.set(name, value))
    else
      assert(env.unset(name))
    end
  end
  local ok, err = pcall(fn)
  for name, value in pairs(saved) do
    if value then
      env.set(name, value)
    else
      env.unset(name)
    end
  end
  if not ok then
    error(err, 0)
  end
end

test.describe("variables", function()
  test("set, get, unset; visible to os.getenv", function()
    test.eq(env.set("LUNA_ENV_TEST", "value 1"), true)
    test.eq(env.get("LUNA_ENV_TEST"), "value 1")
    test.eq(os.getenv("LUNA_ENV_TEST"), "value 1")
    test.eq(env.unset("LUNA_ENV_TEST"), true)
    test.eq(env.get("LUNA_ENV_TEST"), nil)
    test.eq(env.unset("LUNA_ENV_TEST"), true)
  end)

  test("a default for unset variables; an empty value is a value", function()
    with_env({ LUNA_ENV_EMPTY = "", LUNA_ENV_MISSING = false }, function()
      test.eq(env.get("LUNA_ENV_MISSING", "8080"), "8080")
      test.eq(env.get("LUNA_ENV_EMPTY", "8080"), "")
    end)
  end)

  test("invalid names and values are invalid", function()
    for _, case in ipairs({ { "", "x" }, { "A=B", "x" }, { "A\0B", "x" }, { "A", "x\0y" } }) do
      local ok, err, code = env.set(case[1], case[2])
      test.eq({ ok, code }, { nil, "invalid" }, case[1])
      test.ok(err:find("^env%.set: "), err)
    end
    test.eq(select(3, env.unset("A=B")), "invalid")
    test.eq(select(3, env.unset("")), "invalid")
  end)

  test("all is a copy of the environment", function()
    with_env({ LUNA_ENV_ALL = "yes" }, function()
      local all = env.all()
      test.eq(all.LUNA_ENV_ALL, "yes")
      all.LUNA_ENV_ALL = "changed"
      test.eq(env.get("LUNA_ENV_ALL"), "yes")
    end)
  end)
end)

test("expand", function()
  with_env({ LUNA_A = "a", LUNA_EMPTY = "", LUNA_UNSET = false }, function()
    test.eq(env.expand("$LUNA_A/${LUNA_A}x"), "a/ax")
    test.eq(env.expand("[$LUNA_UNSET][${LUNA_UNSET}]"), "[][]")
    test.eq(env.expand("${LUNA_UNSET:-def} ${LUNA_EMPTY:-def} ${LUNA_A:-def}"), "def def a")
    test.eq(env.expand("$$LUNA_A costs $5 and $"), "$LUNA_A costs $5 and $")
    test.eq(env.expand("${LUNA_A"), "${LUNA_A")
    test.eq(env.expand("no variables"), "no variables")
  end)
  test.eq(env.expand("$X-${Y}", { X = "1", Y = "2" }), "1-2")
  test.eq(env.expand("$X-$Z", function(name) return name == "X" and "one" or nil end), "one-")
end)

test.describe("directory and platform", function()
  test("cwd and chdir", function()
    local start = assert(env.cwd())
    local dir = assert(fs.temp_dir())
    local ok, err = pcall(function()
      test.eq(env.chdir(dir), true)
      test.eq(env.cwd(), fs.realpath(dir))
      test.eq(fs.absolute("x"), fs.realpath(dir) .. "/x")
      test.eq(select(3, env.chdir(dir .. "/missing")), "not_found")
      assert(fs.write(dir .. "/file", ""))
      test.eq(select(3, env.chdir(dir .. "/file")), "not_dir")
    end)
    assert(env.chdir(start))
    fs.remove(dir, { recursive = true })
    if not ok then
      error(err, 0)
    end
  end)

  test("os, arch and target match what was built", function()
    -- (a binary is told what it was built for; under `luna run` luna's own system is Linux)
    test.eq(env.os, (os.getenv("LUNA_TARGET") or "linux/"):match("^([^/]+)"))
    local archs = { amd64 = true, arm64 = true, rv64 = true }
    test.ok(archs[env.arch], env.arch)
    test.eq(env.target, env.os .. "/" .. env.arch)
    local built_for = os.getenv("LUNA_TARGET")
    if built_for then
      test.eq(env.target, built_for)
    end
  end)

  test("hostname", function()
    local name = assert(env.hostname())
    test.ok(#name > 0, "not empty")
  end)
end)

test.describe("user directories", function()
  test("home: $HOME, else the user database", function()
    with_env({ HOME = "/home/somebody" }, function()
      test.eq(env.home(), "/home/somebody")
    end)
    with_env({ HOME = false }, function()
      local home, _, code = env.home()
      test.ok(home or code == "not_found", tostring(code))
    end)
  end)

  test("user: $USER, else the user database", function()
    with_env({ USER = "someone" }, function()
      test.eq(env.user(), "someone")
    end)
  end)

  test("temp_dir: $TMPDIR or /tmp", function()
    -- (on Windows the fallback is the user's %TEMP%)
    local fallback = "/tmp"
    if env.os == "windows" then
      fallback = (env.get("TEMP") or env.get("TMP") or ((env.get("SYSTEMROOT") or "C:/Windows") .. "/Temp")):gsub("\\",
        "/")
    end
    with_env({ TMPDIR = "/var/tmp" }, function() test.eq(env.temp_dir(), "/var/tmp") end)
    with_env({ TMPDIR = false }, function() test.eq(env.temp_dir(), fallback) end)
    with_env({ TMPDIR = "" }, function() test.eq(env.temp_dir(), fallback) end)
  end)

  test("XDG directories: absolute variables, else under home", function()
    with_env({
      HOME = "/h",
      XDG_CONFIG_HOME = "/cfg",
      XDG_CACHE_HOME = "relative",
      XDG_DATA_HOME = false,
      XDG_STATE_HOME = false,
    }, function()
      test.eq(env.config_dir(), "/cfg")
      test.eq(env.cache_dir(), "/h/.cache") -- a relative value is ignored
      test.eq(env.data_dir(), "/h/.local/share")
      test.eq(env.state_dir(), "/h/.local/state")
    end)
  end)
end)

test("process identity", function()
  test.ok(env.pid() > 1, "pid")
  test.ok(env.ppid() >= 0, "ppid")
  test.eq(type(env.uid()), "number")
  test.eq(type(env.gid()), "number")
  local exe = assert(env.executable())
  local drive = env.os == "windows" and exe:match("^%a:") or "" -- (a Windows path starts with its drive)
  test.eq(exe:sub(#drive + 1, #drive + 1), "/")
  test.ok(fs.is_file(exe), exe)
end)

test("programming errors raise; the alias", function()
  test.raises(function() env.get(nil) end, "bad argument #1 to 'get'")
  test.raises(function() env.set("A", 1) end, "bad argument #2 to 'set'")
  test.raises(function() env.expand("$A", 42) end, "bad argument #2 to 'expand'")
  test.ok(require("std.env") == env)
end)

test("cpus: at least one", function()
  local n = env.cpus()
  test.eq(type(n), "number")
  assert(n >= 1 and n % 1 == 0, n)
end)
