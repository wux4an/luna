-- `luna repl` on a pipe (internals/specs/luna-repl.md): entries line by line, results as the terminal shows
-- them without colours, errors that keep the session alive, exit codes. How the tests drive the REPL, and how
-- an agent can.
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")

local LUNA = os.getenv("LUNA") or assert(env.executable())

-- Runs `luna repl` with `input` on its stdin, in `cwd`, with an empty environment.
local function repl(input, cwd, args)
  local cmd = { LUNA, "repl" }
  for _, a in ipairs(args or {}) do cmd[#cmd + 1] = a end
  local vars = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR"), LUNA_LANG = "en" }
  return assert(process.run(cmd, { cwd = cwd, env = vars, clear_env = true, stdin = input, timeout = 60 }))
end

local function with_dir(files, fn)
  local dir = assert(fs.realpath(assert(fs.temp_dir())))
  for name, text in pairs(files or {}) do assert(fs.write(dir .. "/" .. name, text, { parents = true })) end
  local ok, err = pcall(fn, dir)
  local _ = fs.remove(dir, { recursive = true })
  if not ok then error(err, 0) end
end

local function session(input, files)
  local result
  with_dir(files, function(dir) result = repl(input, dir) end)
  return result
end

test.describe("luna repl on a pipe: results", function()
  test("an expression shows its value, a statement nothing", function()
    local r = session("1 + 1\nx = 5\nx\n")
    test.eq({ r.code, r.stdout, r.stderr }, { 0, "2\n5\n", "" })
  end)

  test("several values are separated by tabs, as print does", function()
    test.eq(session("return 1, 'a', true\n").stdout, '1\t"a"\ttrue\n')
  end)

  test("a call that returns nothing prints nothing; print writes as usual", function()
    test.eq(session("print('hi')\n(function() end)()\n").stdout, "hi\n")
  end)

  test("tables are inspected", function()
    test.eq(session("{name = 'luna', tags = {'lua', 'c'}}\n").stdout, '{name = "luna", tags = {"lua", "c"}}\n')
  end)

  test("nil is shown", function()
    test.eq(session("nil\n").stdout, "nil\n")
  end)

  test("a list of records is a table when it fits", function()
    local r = session("{{name = 'a', size = 1}, {name = 'bb', size = 22}}\n")
    test.eq(r.stdout, "name  size\n----  ----\na     1\nbb    22\n")
  end)

  test("a list of records too wide for the terminal is inspected", function()
    local r = session("local t = {}\nfor i = 1, 2 do t[i] = {text = ('x'):rep(100)} end\nt\n")
    test.ok(r.stdout:find('text = "xxx', 1, true), r.stdout)
    test.ok(not r.stdout:find("-----", 1, true), r.stdout)
  end)

  test("records with different keys, or nested tables, are inspected", function()
    test.eq(session("{{a = 1}, {b = 2}}\n").stdout, "{{a = 1}, {b = 2}}\n")
    test.eq(session("{{a = {}}, {a = {}}}\n").stdout, "{{a = {}}, {a = {}}}\n")
  end)

  test("_ and _1, _2 hold the last result", function()
    local r = session("10\n_ + 1\nreturn 'a', 'b'\n_1 .. _2\n_\n")
    test.eq(r.stdout, '10\n11\n"a"\t"b"\n"ab"\n"ab"\n')
  end)

  test("a statement keeps _", function()
    test.eq(session("5\nx = 1\n_\n").stdout, "5\n5\n")
  end)
end)

test.describe("luna repl on a pipe: input", function()
  test("a block ends when it is complete", function()
    local r = session("for i = 1, 3 do\n  print(i)\nend\n")
    test.eq({ r.code, r.stdout }, { 0, "1\n2\n3\n" })
  end)

  test("blank lines inside an open block are kept", function()
    test.eq(session("function f()\n\n  return 7\nend\nf()\n").stdout, "7\n")
  end)

  test("open brackets and long strings continue", function()
    test.eq(session("x = {\n  1,\n  2,\n}\n#x\n").stdout, "2\n")
    test.eq(session("y = [[a\nb]]\ny\n").stdout, '"a\\nb"\n')
  end)

  test("top-level locals live on in the next entries", function()
    local r = session("local a, b = 1, 2\na + b\nlocal function f(x) return x * 2 end\nf(4)\nlocal c\nc\n")
    test.eq({ r.code, r.stdout }, { 0, "3\n8\nnil\n" })
  end)

  test("a local is not a global of the program's code", function()
    local r = session("local secret = 1\nreturn _G.secret\n")
    test.eq(r.stdout, "nil\n")
  end)

  test("a local assigned again keeps its value", function()
    test.eq(session("local n = 1\nn = n + 1\nn\n").stdout, "2\n")
  end)

  test("locals inside a block stay in it", function()
    test.eq(session("do local hidden = 1 end\nhidden\n").stdout, "nil\n")
  end)

  test("modules of the current directory are found", function()
    local r = session("local greet = require('greet')\ngreet.hello('luna')\n",
      { ["greet.lua"] = "return { hello = function(n) return 'hello ' .. n end }" })
    test.eq({ r.code, r.stdout, r.stderr }, { 0, '"hello luna"\n', "" })
  end)

  test("@std modules are found", function()
    local r = session("local json = require('@std.json')\njson.encode({1, 2})\n")
    test.eq(r.stdout, '"[1,2]"\n')
  end)
end)

test.describe("luna repl on a pipe: errors", function()
  test("a runtime error is shown and the session goes on", function()
    local r = session("error('boom')\n1 + 1\n")
    test.eq({ r.code, r.stdout }, { 0, "2\n" })
    test.ok(r.stderr:find("error[E0299]: boom", 1, true), r.stderr)
    test.ok(r.stderr:find("repl:1", 1, true), r.stderr)
    test.ok(r.stderr:find("stack traceback:", 1, true), r.stderr)
    test.ok(not r.stderr:find("repl.agent", 1, true), r.stderr)
  end)

  test("the traceback holds the entry's frames only", function()
    local r = session("local function f() error('deep') end\nlocal function g() f() end\ng()\n")
    test.ok(r.stderr:find("in function 'f'", 1, true), r.stderr)
    test.ok(r.stderr:find("in function 'g'", 1, true), r.stderr)
    test.ok(not r.stderr:find("agent", 1, true), r.stderr)
    test.ok(not r.stderr:find("sandbox", 1, true), r.stderr)
  end)

  test("the exit status is 1 when the last entry failed", function()
    test.eq(session("1\nerror('x')\n").code, 1)
    test.eq(session("error('x')\n1\n").code, 0)
  end)

  test("a syntax error shows the line and a caret", function()
    local r = session("x = = 1\n")
    test.eq(r.code, 1)
    test.ok(r.stderr:find("error[E0101]: unexpected symbol near '='", 1, true), r.stderr)
    test.ok(r.stderr:find("x = = 1", 1, true), r.stderr)
    test.ok(r.stderr:find("^", 1, true), r.stderr)
    test.eq(r.stdout, "")
  end)

  test("a syntax error on the second line of an entry names that line", function()
    local r = session("if true then\n  x = = 1\nend\n")
    test.ok(r.stderr:find("repl:2", 1, true), r.stderr)
    test.ok(r.stderr:find("  x = = 1", 1, true), r.stderr)
  end)

  test("an entry that never ends is an error at the end of the input", function()
    local r = session("1\nif x then\n")
    test.eq(r.code, 1)
    test.ok(r.stderr:find("'end' expected", 1, true), r.stderr)
    test.eq(r.stdout, "1\n")
  end)

  test("an error that is a table is inspected", function()
    local r = session("error({code = 7})\n")
    test.ok(r.stderr:find("{code = 7}", 1, true), r.stderr)
  end)

  test("an error with no position still shows", function()
    local r = session("error('plain', 0)\n")
    test.ok(r.stderr:find("error[E0299]: plain", 1, true), r.stderr)
  end)

  test("what is in the box stays in the box: no os.exit", function()
    local r = session("os.exit(3)\n1\n")
    test.eq(r.stdout, "1\n")
  end)

  test("output has no colours and no escape sequences on a pipe", function()
    local r = session("{1, 'a'}\nerror('x')\n")
    test.ok(not (r.stdout .. r.stderr):find("\27", 1, true))
  end)
end)

test.describe("luna repl on a pipe: async", function()
  test("a task at the top level is waited and its results shown", function()
    local r = session("local async = require('@std.async')\n"
      .. "async.spawn(function() async.sleep(0.02) return 42, 'done' end)\n")
    test.eq({ r.code, r.stdout, r.stderr }, { 0, '42\t"done"\n', "" })
  end)

  test("a task that is assigned is not waited, and runs while the session waits", function()
    local r = session("local async = require('@std.async')\n"
      .. "t = async.spawn(function() async.sleep(0.02) print('late') return 1 end)\n"
      .. "t:wait()\n")
    test.eq(r.stdout, "late\n1\n")
  end)

  test("a task that fails shows its error", function()
    local r = session("local async = require('@std.async')\n"
      .. "async.spawn(function() async.sleep(0.01) error('task failed') end)\n1\n")
    test.ok(r.stderr:find("task failed", 1, true), r.stderr)
    test.eq(r.stdout, "1\n")
  end)
end)

test.describe("luna with no command", function()
  test("prints the help when stdin and stdout are not terminals", function()
    with_dir({}, function(dir)
      local r = assert(process.run({ LUNA }, { cwd = dir, env = { LUNA_LANG = "en" }, clear_env = true, stdin = "" }))
      local text = r.stdout .. r.stderr
      test.ok(text:find("Usage", 1, true), text)
      test.ok(text:find("repl ", 1, true), text)
    end)
  end)
end)
