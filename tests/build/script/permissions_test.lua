-- Permissions (internals/specs/build-script.md, Deno's model): given by
-- [build] allow or the flags, asked on a terminal, refused without one.
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")
local helpers = require("helpers")

local luna, project = helpers.luna, helpers.project

test.after_all(helpers.clean)

local function script(code, files, args, vars)
  files = files or {}
  files["build.lua"] = 'local build = require("@std.build")\n' .. code
  files["src/main.lua"] = files["src/main.lua"] or "print(1)\n"
  local dir = project(files)
  local argv = { "run" }
  for _, arg in ipairs(args or {}) do argv[#argv + 1] = arg end
  return luna(argv, dir, vars), dir
end

local ENV = 'print(build.env("SECRET"))\n'

test("without a terminal an access that is not granted is refused, saying how to grant it", function()
  local r = script(ENV, nil, nil, { SECRET = "s3" })
  test.eq(r.code, 0, r.stderr)
  local lines = {}
  for line in r.stdout:gmatch("[^\n]+") do lines[#lines + 1] = line end
  test.ok(lines[1]:find("^nil\t"), lines[1])
  test.ok(lines[1]:find("--allow-env=SECRET", 1, true), lines[1])
  test.ok(lines[1]:find('"env:SECRET"', 1, true), lines[1])
  test.ok(lines[1]:find("E1102", 1, true), lines[1])
  test.ok(lines[1]:find("\tpermission$"), lines[1])
end)

test("--allow-env: one name, a list, all (bare) and --allow-all", function()
  local vars = { SECRET = "s3" }
  test.eq(script(ENV, nil, { "--allow-env=SECRET" }, vars).stdout, "s3\n1\n")
  test.eq(script(ENV, nil, { "--allow-env=A,SECRET" }, vars).stdout, "s3\n1\n")
  test.eq(script(ENV, nil, { "--allow-env" }, vars).stdout, "s3\n1\n")
  test.eq(script(ENV, nil, { "-A" }, vars).stdout, "s3\n1\n")
  test.eq(script(ENV, nil, { "--allow-all" }, vars).stdout, "s3\n1\n")
  test.ok(script(ENV, nil, { "--allow-env=OTHER" }, vars).stdout:find("^nil\t"))
  test.ok(script(ENV, nil, { "--allow-run" }, vars).stdout:find("^nil\t"), "another kind does not grant it")
end)

test("[build] allow gives it ahead", function()
  local dir = project({
    ["Luna.toml"] = helpers.MINIMAL .. '[build]\nallow = ["env:SECRET"]\n',
    ["build.lua"] = 'local build = require("@std.build")\n' .. ENV,
    ["src/main.lua"] = "print(1)\n",
  })
  test.eq(luna({ "run" }, dir, { SECRET = "s3" }).stdout, "s3\n1\n")
  assert(fs.write(dir .. "/Luna.toml", helpers.MINIMAL .. '[build]\nallow = ["env:OTHER"]\n'))
  test.ok(luna({ "run" }, dir, { SECRET = "s3" }).stdout:find("^nil\t"))
end)

test("a variable that is not set is nil, with the permission or without", function()
  test.eq(script('print(build.env("NOPE"))', nil, { "--allow-env" }).stdout, "nil\n1\n")
end)

test("reading outside the project is a permission: read:<dir>", function()
  local other = assert(fs.realpath(assert(fs.temp_dir({ prefix = "luna-other-" }))))
  assert(fs.write(other .. "/a.txt", "outside"))
  local lookalike = other .. "x"
  assert(fs.mkdir(lookalike))
  assert(fs.write(lookalike .. "/b.txt", "lookalike"))
  local code = ('local fs = require("@std.fs")\nprint(fs.read(%q))\nprint(io.open(%q) ~= nil)\nprint(fs.read(%q))\n')
    :format(other .. "/a.txt", other .. "/a.txt", lookalike .. "/b.txt")
  local r = script(code)
  test.ok(r.stdout:find("^nil\t.-%-%-allow%-read=" .. other:gsub("%p", "%%%0") .. "/a.txt"), r.stdout)
  test.ok(r.stdout:find('"read:' .. other .. '/a.txt"', 1, true), r.stdout)
  r = script(code, nil, { "--allow-read=" .. other })
  test.ok(r.stdout:find("^outside\ntrue\nnil\t"), r.stdout) -- not the lookalike
  r = script(code, nil, { "-A" })
  test.ok(r.stdout:find("^outside\ntrue\nlookalike\n"), r.stdout)
  r = script(code, nil, { "--allow-read" })
  test.ok(r.stdout:find("^outside\ntrue\nlookalike\n"), r.stdout)
  fs.remove(other, { recursive = true })
  fs.remove(lookalike, { recursive = true })
end)

test("the flags work on luna build and luna test too", function()
  local dir = project({
    ["build.lua"] =
    'local build = require("@std.build")\nbuild.module("secret", "return " .. string.format("%q", tostring(build.env("SECRET"))))\n',
    ["src/main.lua"] = 'print(require("secret"))\n',
    ["tests/a_test.lua"] =
    'local test = require("@std.test")\ntest("s", function() test.eq(require("secret"), "s3") end)\n',
  })
  local vars = { SECRET = "s3" }
  local r = luna({ "build", "-q", "--allow-env=SECRET" }, dir, vars)
  test.eq(r.code, 0, r.stderr)
  test.eq(assert(process.run({ dir .. "/dist/x" }, { clear_env = true })).stdout, "s3\n")
  assert(fs.write(dir .. "/Luna.toml", helpers.MINIMAL .. "\n"))
  r = luna({ "test", "--allow-env" }, dir, vars)
  test.eq(r.code, 0, r.stdout .. r.stderr)
  r = luna({ "build", "-q", "-A" }, dir, vars)
  test.eq(r.code, 0, r.stderr)
end)

test("a refusal is an input: granting it later reruns the script, and taking a grant away does too", function()
  local dir = project({
    ["build.lua"] =
    'local build = require("@std.build")\nbuild.module("secret", "return " .. string.format("%q", tostring((build.env("SECRET")))))\n',
    ["src/main.lua"] = 'print(require("secret"))\n',
  })
  local vars = { SECRET = "s3" }
  test.eq(luna({ "run" }, dir, vars).stdout, "nil\n")
  test.eq(luna({ "run", "--allow-env=SECRET" }, dir, vars).stdout, "s3\n")
  test.eq(luna({ "run", "--allow-env=SECRET" }, dir, vars).stdout, "s3\n")
  test.eq(luna({ "run" }, dir, vars).stdout, "nil\n")
end)

test("-A does not lift the sandbox", function()
  local r = script("io.popen('echo hi')", nil, { "-A" })
  test.eq(r.code, 1)
  test.ok(r.stderr:find("E1103", 1, true), r.stderr)
end)

-- On a real terminal -----------------------------------------------------------------

test.describe("on a pseudo-terminal", function()
  local dir = assert(fs.temp_dir())
  local helper = dir .. "/pty_helper"
  assert(process.run({ helpers.LUNA, "cc", "-O2", "-o", helper, "tests/std/tty_data/pty_helper.c" }))

  -- Runs `luna run args` in a project whose build.lua is `code` on a
  -- pseudo-terminal that types `input` once the script prints \1.
  -- -> the terminal's output (CRLF as LF) and the exit status.
  local function on_pty(code, input, args, vars)
    local files = {
      ["build.lua"] = 'local build = require("@std.build")\nio.write("\\1")\nio.stdout:flush()\n' .. code,
      ["src/main.lua"] = "print('main')\n",
    }
    local project_dir = project(files)
    local cmd = { helper, "100", "30", input, "0", helpers.LUNA, "run" }
    for _, arg in ipairs(args or {}) do cmd[#cmd + 1] = arg end
    local env = { TERM = "xterm", LUNA_LANG = "en", LUNA_CACHE_DIR = helpers.CACHE }
    for name, value in pairs(vars or {}) do env[name] = value end
    local result = assert(process.run(cmd, { cwd = project_dir, clear_env = true, env = env, timeout = 60 }))
    local output, status = result.stdout:match("^(.*)\n%-%-\nstatus=(%S+)\n")
    assert(output, result.stdout)
    return (output:gsub("\r\n", "\n")), status
  end

  test("the prompt, as the spec shows it; y allows that access", function()
    local output, status = on_pty('print("got", build.env("SECRET"))\n', "y\n", nil, { SECRET = "s3" })
    test.eq(status, "exit:0")
    test.ok(output:find('build.lua requests env access to "SECRET".', 1, true), output)
    test.ok(output:find("Requested by `build.env()` at build.lua:4.", 1, true), output)
    test.ok(output:find("Learn more at: luna --explain E1102", 1, true), output)
    test.ok(output:find("Run again with --allow-env to bypass this prompt.", 1, true), output)
    test.ok(output:find("Allow? [y/n/A] (y = yes, allow; n = no, deny; A = allow all env permissions) > ", 1, true),
      output)
    test.ok(output:find("got\ts3\nmain\n", 1, true), output)
  end)

  test("n denies it: the script gets the refusal", function()
    local output = on_pty('print("got", (build.env("SECRET")))\n', "n\n", nil, { SECRET = "s3" })
    test.ok(output:find("got\tnil\nmain\n", 1, true), output)
  end)

  test("y is for that access only: the next one is asked", function()
    local output = on_pty('print("a", build.env("A"))\nprint("b", (build.env("B")))\n', "y\nn\n", nil,
      { A = "1", B = "2" })
    local _, asked = output:gsub("Allow%? %[y/n/A%]", "")
    test.eq(asked, 2, output)
    test.ok(output:find("a\t1\n", 1, true) and output:find("b\tnil\n", 1, true), output)
  end)

  test("the same access is not asked twice", function()
    local output = on_pty('print(build.env("A"), build.env("A"))\n', "y\n", nil, { A = "1" })
    local _, asked = output:gsub("Allow%? %[y/n/A%]", "")
    test.eq(asked, 1, output)
    test.ok(output:find("1\t1\n", 1, true), output)
  end)

  test("A allows every access of that kind for the command", function()
    local output = on_pty('print(build.env("A"), build.env("B"))\n', "A\n", nil, { A = "1", B = "2" })
    local _, asked = output:gsub("Allow%? %[y/n/A%]", "")
    test.eq(asked, 1, output)
    test.ok(output:find("1\t2\n", 1, true), output)
  end)

  test("an answer that is none of them is asked again", function()
    local output = on_pty('print(build.env("A"))\n', "x\ny\n", nil, { A = "1" })
    local _, asked = output:gsub("Allow%? %[y/n/A%]", "")
    test.eq(asked, 2, output)
    test.ok(output:find("1\nmain\n", 1, true), output)
  end)

  test("nothing is remembered: the next command asks again", function()
    local code = 'print(build.env("A"))\n'
    local first = on_pty(code, "y\n", nil, { A = "1" })
    local second = on_pty(code, "n\n", nil, { A = "1" })
    test.ok(first:find("Allow?", 1, true) and second:find("Allow?", 1, true))
  end)

  test("--no-prompt refuses without asking; a grant asks nothing", function()
    local output = on_pty('print((build.env("A")))\n', "", { "--no-prompt" }, { A = "1" })
    test.ok(not output:find("Allow?", 1, true), output)
    test.ok(output:find("nil\nmain\n", 1, true), output)
    output = on_pty('print(build.env("A"))\n', "", { "--allow-env=A" }, { A = "1" })
    test.ok(not output:find("Allow?", 1, true) and output:find("1\nmain\n", 1, true), output)
  end)
end)
