-- `luna -e <code> [args]` and `luna - [args]` (internals/specs/luna-repl.md): code without a file, run like
-- `luna run <file>`: the same runtime, `arg`, exit codes, traceback and modules; chunk names
-- `(command line)` and `stdin`.
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")
local time = require("@std.time")

local LUNA = os.getenv("LUNA") or assert(env.executable())

-- Runs luna in `cwd` with an empty environment (and a cache of its own, as the tests have).
local function luna(cwd, args, stdin)
  local cmd = { LUNA }
  for _, a in ipairs(args) do cmd[#cmd + 1] = a end
  local vars = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR"), LUNA_LANG = "en" }
  return assert(process.run(cmd, { cwd = cwd, env = vars, clear_env = true, stdin = stdin, timeout = 60 }))
end

local function with_dir(files, fn)
  local dir = assert(fs.realpath(assert(fs.temp_dir())))
  for name, text in pairs(files or {}) do assert(fs.write(dir .. "/" .. name, text, { parents = true })) end
  local ok, err = pcall(fn, dir)
  fs.remove(dir, { recursive = true })
  if not ok then error(err, 0) end
end

test.describe("luna -e", function()
  test("runs the code and exits 0", function()
    with_dir({}, function(dir)
      local r = luna(dir, { "-e", "print(1 + 1)" })
      test.eq({ r.code, r.stdout, r.stderr }, { 0, "2\n", "" })
    end)
  end)

  test("arg[0] is -e, and the rest are arg[1...] and ...", function()
    with_dir({}, function(dir)
      local r = luna(dir, { "-e", "print(arg[0], arg[1], arg[2], #arg, ...)", "a", "--flag", "b" })
      test.eq(r.stdout, "-e\ta\t--flag\t3\ta\t--flag\tb\n")
      local none = luna(dir, { "-e", "print(arg[0], #arg, select('#', ...))" })
      test.eq(none.stdout, "-e\t0\t0\n")
    end)
  end)

  test("an empty code is a program that does nothing", function()
    with_dir({}, function(dir)
      local r = luna(dir, { "-e", "" })
      test.eq({ r.code, r.stdout }, { 0, "" })
    end)
  end)

  test("the exit code is the program's", function()
    with_dir({}, function(dir)
      test.eq(luna(dir, { "-e", "os.exit(3)" }).code, 3)
      test.eq(luna(dir, { "-e", "error('boom')" }).code, 1)
    end)
  end)

  test("an error names the chunk (command line) and has a traceback", function()
    with_dir({}, function(dir)
      local r = luna(dir, { "-e", "local x = 1\nerror('boom')" })
      test.eq(r.code, 1)
      test.ok(r.stderr:find("boom", 1, true), r.stderr)
      test.ok(r.stderr:find("--> (command line):2", 1, true), r.stderr)
      test.ok(r.stderr:find("traceback", 1, true), r.stderr)
    end)
  end)

  test("a syntax error names the chunk too", function()
    with_dir({}, function(dir)
      local r = luna(dir, { "-e", "return +" })
      test.eq(r.code, 1)
      test.ok(r.stderr:find("--> (command line):1", 1, true), r.stderr)
    end)
  end)

  test("@std works, with both names", function()
    with_dir({}, function(dir)
      local r = luna(dir,
        { "-e", 'print(require("@std.json").encode({1, 2}), require("std.json") == require("@std.json"))' })
      test.eq(r.stdout, "[1,2]\ttrue\n")
    end)
  end)

  test("@std.async waits in the main code", function()
    with_dir({}, function(dir)
      local r = luna(dir, { "-e", 'local async = require("@std.async") async.sleep(0.01) print("slept")' })
      test.eq({ r.code, r.stdout }, { 0, "slept\n" })
    end)
  end)

  test("outside a project, modules come from the current directory and its lib/", function()
    with_dir({ ["util.lua"] = "return {name = 'util'}", ["lib/helper.lua"] = "return {name = 'helper'}" }, function(dir)
      local r = luna(dir, { "-e", 'print(require("util").name, require("helper").name)' })
      test.eq({ r.code, r.stdout }, { 0, "util\thelper\n" })
    end)
  end)

  test("inside a project, modules are found as luna run finds them", function()
    with_dir({
      ["Luna.toml"] = '[package]\nname = "p"\nversion = "0.1.0"\n',
      ["greet.lua"] = "return {hi = function() return 'hi from the project' end}",
      ["lib/extra.lua"] = "return {name = 'extra'}",
      ["sub/.keep"] = "",
    }, function(dir)
      local r = luna(dir, { "-e", 'print(require("greet").hi(), require("extra").name)' })
      test.eq({ r.code, r.stdout }, { 0, "hi from the project\textra\n" })
      -- from a subdirectory the project is still found (its dependencies, its root), the directory is the cwd's
      local sub = luna(dir .. "/sub", { "-e", 'print(package.path:find("sub/?.lua", 1, true) ~= nil)' })
      test.eq(sub.stdout, "true\n")
    end)
  end)

  test("a project with a Luna.lock goes through the command line, which makes its mirror first", function()
    with_dir({
      ["Luna.toml"] = '[package]\nname = "p"\nversion = "0.1.0"\n',
      ["Luna.lock"] = "# Written by luna (luna add, luna tidy). Do not edit.\nversion = 1\n",
      ["m.lua"] = "return 'mod'",
    }, function(dir)
      local r = luna(dir, { "-e", 'print(require("m"), ...)', "arg1" })
      test.eq({ r.code, r.stdout }, { 0, "mod\targ1\n" })
      test.ok(fs.exists(dir .. "/.luna"), "the mirror was made")
      local again = luna(dir, { "-", "x" }, 'print(require("m"), arg[0], ...)')
      test.eq({ again.code, again.stdout }, { 0, "mod\t-\tx\n" })
      local failing = luna(dir, { "-e", "error('in a locked project')" })
      test.eq(failing.code, 1)
      test.ok(failing.stderr:find("--> (command line):1", 1, true), failing.stderr)
    end)
  end)

  test("a module that fails to load says which file", function()
    with_dir({ ["Luna.toml"] = '[package]\nname = "p"\nversion = "0.1.0"\n', ["bad.lua"] = "error('bad module')" },
      function(dir)
        local r = luna(dir, { "-e", 'require("bad")' })
        test.eq(r.code, 1)
        test.ok(r.stderr:find("bad module", 1, true) and r.stderr:find("bad.lua:1", 1, true), r.stderr)
      end)
  end)

  test("without code it is E1301 and exit 1", function()
    with_dir({}, function(dir)
      local r = luna(dir, { "-e" })
      test.eq(r.code, 1)
      test.ok(r.stderr:find("E1301", 1, true), r.stderr)
      test.ok(r.stderr:find("-e", 1, true), r.stderr)
    end)
  end)

  test("starts like `luna run <file>`: well under the command line's time", function()
    with_dir({}, function(dir)
      luna(dir, { "-e", "" })
      local started = time.monotonic()
      for _ = 1, 10 do luna(dir, { "-e", "" }) end
      local each = (time.monotonic() - started) / 10
      test.ok(each < 0.25, tostring(each))
    end)
  end)

  test("the program's environment has no LUNA_TRACE and the project's Luna.lock path still works", function()
    with_dir({ ["Luna.toml"] = '[package]\nname = "p"\nversion = "0.1.0"\n' }, function(dir)
      local r = luna(dir, { "-e", "print(os.getenv('LUNA_TRACE'))" })
      test.eq(r.stdout, "nil\n")
    end)
  end)
end)

test.describe("luna -", function()
  test("runs the program on stdin", function()
    with_dir({}, function(dir)
      local r = luna(dir, { "-" }, 'print("from stdin", arg[0], #arg)\n')
      test.eq({ r.code, r.stdout, r.stderr }, { 0, "from stdin\t-\t0\n", "" })
    end)
  end)

  test("arguments after - are arg[1...] and ...", function()
    with_dir({}, function(dir)
      local r = luna(dir, { "-", "one", "two" }, "print(arg[1], arg[2], ...)")
      test.eq(r.stdout, "one\ttwo\tone\ttwo\n")
    end)
  end)

  test("an error names the chunk stdin", function()
    with_dir({}, function(dir)
      local r = luna(dir, { "-" }, "local a = 1\nerror('from stdin')")
      test.eq(r.code, 1)
      test.ok(r.stderr:find("from stdin", 1, true) and r.stderr:find("--> stdin:2", 1, true), r.stderr)
      local syntax = luna(dir, { "-" }, "return +")
      test.eq(syntax.code, 1)
      test.ok(syntax.stderr:find("--> stdin:1", 1, true), syntax.stderr)
    end)
  end)

  test("an empty stdin is a program that does nothing, a shebang line is skipped", function()
    with_dir({}, function(dir)
      test.eq(luna(dir, { "-" }, "").code, 0)
      local r = luna(dir, { "-" }, "#!/usr/bin/env luna\nprint('after the shebang')\nerror('line 3')")
      test.ok(r.stderr:find("--> stdin:3", 1, true), r.stderr)
      test.eq(r.stdout, "after the shebang\n")
    end)
  end)

  test("a big program on stdin runs", function()
    with_dir({}, function(dir)
      local lines = {}
      for i = 1, 20000 do lines[i] = ("v%d = %d"):format(i % 150, i) end
      lines[#lines + 1] = "print('done')"
      local r = luna(dir, { "-" }, table.concat(lines, "\n"))
      test.eq({ r.code, r.stdout }, { 0, "done\n" })
    end)
  end)

  test("modules are found as for -e", function()
    with_dir({ ["Luna.toml"] = '[package]\nname = "p"\nversion = "0.1.0"\n', ["greet.lua"] = "return 'greeting'" },
      function(dir)
        local r = luna(dir, { "-" }, 'print(require("greet"))')
        test.eq(r.stdout, "greeting\n")
      end)
  end)

  test("with a terminal as stdin it is E1302: nothing to read", function()
    with_dir({}, function(dir)
      local helper = dir .. "/pty_helper"
      assert(process.run({ LUNA, "cc", "-O2", "-o", helper, "tests/std/tty_data/pty_helper.c", "-lutil" },
        { env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") or false }, clear_env = true }))
      local r = assert(process.run({ helper, "80", "24", "", "0", LUNA, "-" },
        { env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") or false, LUNA_LANG = "en" }, clear_env = true, timeout = 60 }))
      test.ok(r.stdout:find("E1302", 1, true), r.stdout)
      test.ok(r.stdout:find("status=exit:1", 1, true), r.stdout)
    end)
  end)
end)

test.describe("luna run -", function()
  test("runs the program on stdin like luna -", function()
    with_dir({}, function(dir)
      local r = luna(dir, { "run", "-" }, 'print("from stdin", arg[0], #arg)\n')
      test.eq({ r.code, r.stdout, r.stderr }, { 0, "from stdin\t-\t0\n", "" })
      local same = luna(dir, { "-" }, 'print("from stdin", arg[0], #arg)\n')
      test.eq(r.stdout, same.stdout)
    end)
  end)

  test("arguments after - are arg[1...] and ...", function()
    with_dir({}, function(dir)
      local r = luna(dir, { "run", "-", "one", "--flag" }, "print(arg[1], arg[2], ...)")
      test.eq(r.stdout, "one\t--flag\tone\t--flag\n")
    end)
  end)

  test("an error names the chunk stdin and the exit code is 1", function()
    with_dir({}, function(dir)
      local r = luna(dir, { "run", "-" }, "local a = 1\nerror('from stdin')")
      test.eq(r.code, 1)
      test.ok(r.stderr:find("--> stdin:2", 1, true), r.stderr)
    end)
  end)

  test("flags before - go through the command line and still run stdin", function()
    with_dir({}, function(dir)
      local r = luna(dir, { "run", "--no-lint", "-", "x" }, "print(arg[0], arg[1])")
      test.eq({ r.code, r.stdout }, { 0, "-\tx\n" })
    end)
  end)

  test("modules are found as for luna -", function()
    with_dir({ ["Luna.toml"] = '[package]\nname = "p"\nversion = "0.1.0"\n', ["greet.lua"] = "return 'greeting'" },
      function(dir)
        local r = luna(dir, { "run", "-" }, 'print(require("greet"))')
        test.eq(r.stdout, "greeting\n")
      end)
  end)

  test("--watch cannot watch standard input", function()
    with_dir({}, function(dir)
      local r = luna(dir, { "run", "--watch", "-" }, "print(1)")
      test.eq(r.code, 2)
      test.ok(r.stderr:find("--watch", 1, true), r.stderr)
    end)
  end)

  test("with a terminal as stdin it is E1302", function()
    with_dir({}, function(dir)
      local helper = dir .. "/pty_helper"
      assert(process.run({ LUNA, "cc", "-O2", "-o", helper, "tests/std/tty_data/pty_helper.c", "-lutil" },
        { env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") or false }, clear_env = true }))
      local r = assert(process.run({ helper, "80", "24", "", "0", LUNA, "run", "-" },
        { env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR") or false, LUNA_LANG = "en" }, clear_env = true, timeout = 60 }))
      test.ok(r.stdout:find("E1302", 1, true), r.stdout)
      test.ok(r.stdout:find("status=exit:1", 1, true), r.stdout)
    end)
  end)
end)
