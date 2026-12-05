-- `luna repl` on a pipe (internals/specs/luna-repl.md): entries line by line, results as the terminal shows
-- them without colours, errors that keep the session alive, exit codes. How the tests drive the REPL, and how
-- an agent can.
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")

local LUNA = os.getenv("LUNA") or assert(env.executable())

-- Runs `luna repl` with `input` on its stdin, in `cwd`, with an empty environment.
local function repl(input, cwd, args, lang)
  local cmd = { LUNA, "repl" }
  for _, a in ipairs(args or {}) do cmd[#cmd + 1] = a end
  local vars = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR"), LUNA_LANG = lang or "en" }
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

test.describe("luna repl on a pipe: what the reviews found", function()
  test("a local that shadows a global sees it on its right-hand side", function()
    test.eq(session("local print = print\nprint('hi')\n").stdout, "hi\n")
    test.eq(session("x = 5\nlocal x = x + 1\nx\n").stdout, "6\n")
  end)

  test("a failed local declares nothing", function()
    local r = session("local print = error('boom')\nprint('still here')\n")
    test.eq(r.stdout, "still here\n")
    test.ok(r.stderr:find("boom", 1, true), r.stderr)
  end)

  test("`...` is empty at the top level", function()
    test.eq(session("print(select('#', ...))\nselect('#', ...)\n").stdout, "0\n0\n")
  end)

  test("an expression with a trailing semicolon sees the session's locals", function()
    test.eq(session("local a = 5\na;\n").stdout, "5\n")
  end)

  test("an error with no value says so, like luna -e", function()
    local r = session("error(nil)\n")
    test.ok(r.stderr:find("error[E0299]: (error without a message)", 1, true), r.stderr)
  end)

  test("a #! first line is skipped, as luna - skips it", function()
    local r = session("#!/usr/bin/env luna\n1 + 1\n")
    test.eq({ r.code, r.stdout, r.stderr }, { 0, "2\n", "" })
    test.eq(session("1\n#!/not/first\n").code, 1)
  end)

  test("a module that is not found says what Lua says, at the entry's line", function()
    local r = session("require('nothing')\n")
    test.ok(r.stderr:find("module 'nothing' not found:", 1, true), r.stderr)
    test.ok(r.stderr:find("no field package.preload['nothing']", 1, true), r.stderr)
    test.ok(r.stderr:find("repl:1", 1, true), r.stderr)
    test.ok(not r.stderr:find("does not allow", 1, true), r.stderr)
    test.ok(not r.stderr:find("repl.agent", 1, true), r.stderr)
    test.ok(not r.stderr:find("boot", 1, true), r.stderr)
  end)

  test("an error message cannot write escape sequences to the terminal", function()
    local r = session("error('\\27[2Jboom')\n")
    test.ok(not r.stderr:find("\27", 1, true), r.stderr)
    test.ok(r.stderr:find("boom", 1, true), r.stderr)
  end)

  test("--timeout stops an entry that waits for ever, and the session goes on", function()
    local r
    with_dir({}, function(dir)
      r = repl("local async = require('@std.async')\nasync.spawn(function() async.sleep(1000) end)\n1 + 1\n"
        .. "while true do end\n3\n", dir, { "--timeout", "1" })
    end)
    test.eq(r.stdout, "2\n3\n")
    test.ok(r.stderr:find("time limit", 1, true), r.stderr)
  end)

  test("the results of an entry are written before the next line is read", function()
    local time = require("@std.time")
    local child = assert(process.spawn({ LUNA, "repl" }, {
      env = { LUNA_CACHE_DIR = os.getenv("LUNA_CACHE_DIR"), LUNA_LANG = "en" },
      clear_env = true,
      stdin = "pipe",
      stdout = "pipe",
      stderr = "pipe",
    }))
    assert(child:write("print('first')\n"))
    local deadline = time.monotonic() + 20
    local got = ""
    while not got:find("first\n", 1, true) and time.monotonic() < deadline do
      got = got .. (child:read(nil, 0.5) or "")
    end
    test.eq(got, "first\n")
    child:close_stdin()
    child:wait(20)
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

local TOML = '[package]\nname = "p"\nversion = "0.1.0"\n'

-- The help's commands, as the layout lays them out: their keys are not translated, so their columns do not
-- depend on the language. The description of a line starts after the key's column (padded to the widest key)
-- and a gap of two spaces.
local COMMAND_KEYS = { ":help", ":doc <name>", ":load <file>", ":reload [module]", ":reset", ":clear", ":quit" }

-- The display column where a help line's description starts: the first run of two spaces after the key.
local function description_column(line)
  local before = line:match("^(  .-)  %S")
  if not before then return nil end
  return require("@std.tty").width(before) + 2
end

-- The lines under a heading of the help: `count` lines after it.
local function help_lines(text, heading, count)
  local lines = {}
  for line in text:gmatch("([^\n]*)\n") do lines[#lines + 1] = line end
  for i, line in ipairs(lines) do
    if line == heading then
      local section = {}
      for j = i + 1, i + count do section[#section + 1] = lines[j] or "" end
      return section
    end
  end
  error("no heading " .. heading .. " in:\n" .. text)
end

test.describe("luna repl on a pipe: commands", function()
  test(":help lists the commands, without the keys", function()
    local r = session(":help\n")
    test.eq(r.code, 0)
    test.ok(r.stdout:find(":doc <name>", 1, true) and r.stdout:find(":reload [module]", 1, true), r.stdout)
    test.ok(not r.stdout:find("Ctrl-R", 1, true))
  end)

  test(":help has a heading and its descriptions in one column, with no colour codes", function()
    local r = session(":help\n")
    test.eq(r.code, 0)
    test.ok(not r.stdout:find("\27[", 1, true), r.stdout)
    local lines = help_lines(r.stdout, "Commands", #COMMAND_KEYS)
    local columns = {}
    for i, line in ipairs(lines) do
      test.ok(line:sub(3, 2 + #COMMAND_KEYS[i]) == COMMAND_KEYS[i], line)
      columns[i] = description_column(line)
    end
    -- The widest key is ":reload [module]" (16 columns): the descriptions start at 2 + 16 + 2.
    test.eq(columns, { 20, 20, 20, 20, 20, 20, 20 }, r.stdout)
  end)

  test(":help in Spanish: the same columns", function()
    with_dir({}, function(dir)
      local r = repl(":help\n", dir, nil, "es")
      test.eq(r.code, 0)
      local columns = {}
      for i, line in ipairs(help_lines(r.stdout, "Comandos", #COMMAND_KEYS)) do
        columns[i] = description_column(line)
      end
      test.eq(columns, { 20, 20, 20, 20, 20, 20, 20 }, r.stdout)
    end)
  end)

  test(":doc shows luna doc's page of a name of @std, and of a session's name for one", function()
    local r = session(":doc @std.fs.read\nlocal fs = require('@std.fs')\n:doc fs.read\n")
    test.eq(r.code, 0, r.stderr)
    test.ok(select(2, r.stdout:gsub("@std%.fs%.read", "")) >= 2, r.stdout)
  end)

  test(":doc of a project's module", function()
    local r = session(":doc greet.hello\n", {
      ["Luna.toml"] = TOML,
      ["src/greet.lua"] =
      "local greet = {}\n---Says hello.\n---@param who string\n---@return string\nfunction greet.hello(who) return 'hi ' .. who end\nreturn greet\n",
    })
    test.eq(r.code, 0, r.stderr)
    test.ok(r.stdout:find("Says hello.", 1, true), r.stdout)
  end)

  test(":doc of nothing is an error with its code; with no name too", function()
    local r = session(":doc @std.nothing.here\n")
    test.eq(r.code, 1)
    test.ok(r.stderr:find("E0711", 1, true), r.stderr)
    local empty = session(":doc\n")
    test.eq(empty.code, 1)
    test.ok(empty.stderr:find("E1303", 1, true), empty.stderr)
  end)

  test(":load runs a file in the session: its globals stay, its locals do not", function()
    local r = session(":load setup.lua\nshared + 1\nmine\n", { ["setup.lua"] = "shared = 41\nlocal mine = 1\n" })
    test.eq({ r.code, r.stdout, r.stderr }, { 0, "42\nnil\n", "" })
  end)

  test(":load of a missing file, and of one with an error", function()
    local r = session(":load nothing.lua\n")
    test.eq(r.code, 1)
    test.ok(r.stderr:find("E1304", 1, true), r.stderr)
    local bad = session(":load bad.lua\n1 + 1\n", { ["bad.lua"] = "x = = 1\n" })
    test.ok(bad.stderr:find("bad.lua:1", 1, true), bad.stderr)
    test.eq(bad.stdout, "2\n")
    local boom = session(":load boom.lua\n", { ["boom.lua"] = "\nerror('boom')\n" })
    test.ok(boom.stderr:find("boom.lua:2", 1, true) and boom.stderr:find("boom", 1, true), boom.stderr)
  end)

  test(":reload forgets a module, or every module of the project", function()
    local files = {
      ["Luna.toml"] = TOML,
      ["src/counter.lua"] = "n = (n or 0) + 1 return {n = n}",
      ["src/other.lua"] = "m = (m or 0) + 1 return {m = m}",
    }
    local r = session(
      "require('counter').n\nrequire('counter').n\n:reload counter\nrequire('counter').n\n:reload\nrequire('other').m\n:reload\n:reload nothing\n",
      files)
    test.eq(r.stdout,
      "1\n1\nreloaded: counter\n2\nreloaded: counter\n1\nreloaded: other\nnothing is not loaded\n")
  end)

  test(":reset is a new box: no globals, no locals, no modules", function()
    local r = session("x = 1\nlocal y = 2\nfs = require('@std.fs')\n:reset\nx\ny\n_\n")
    test.eq({ r.code, r.stdout }, { 0, "nil\nnil\nnil\n" })
  end)

  test(":clear writes nothing on a pipe; :quit ends the session there", function()
    local r = session("1\n:clear\n2\n:quit\n3\n")
    test.eq({ r.code, r.stdout }, { 0, "1\n2\n" })
  end)

  test("a command is only at the start of an entry", function()
    local r = session("print(\n:quit\n)\n")
    test.eq(r.code, 1)
  end)
end)

test.describe("luna repl in a project", function()
  test("the entry's directory, its lib/ and the generated modules are there; the entry is not run", function()
    local r = session("require('greet').hi()\nrequire('extra').name\nrequire('gen.mod').value\nran\n", {
      ["Luna.toml"] = TOML,
      ["src/main.lua"] = "ran = true print('the entry ran')\n",
      ["src/greet.lua"] = "return {hi = function() return 'hi from the project' end}",
      ["src/lib/extra.lua"] = "return {name = 'extra'}",
      ["build.lua"] = 'require("@std.build").module("gen.mod", "return {value = 7}")\n',
    })
    test.eq({ r.code, r.stdout, r.stderr }, { 0, '"hi from the project"\n"extra"\n7\nnil\n', "" })
  end)

  test("a module of a project is named with a root-relative chunk in its errors", function()
    local r = session("require('bad')\n", { ["Luna.toml"] = TOML, ["src/bad.lua"] = "error('inside')\n" })
    test.eq(r.code, 1)
    test.ok(r.stderr:find("src/bad.lua:1", 1, true) and r.stderr:find("inside", 1, true), r.stderr)
  end)

  test("a project with native modules: said once, the rest works", function()
    local r = session("1 + 1\nrequire('fast')\n", {
      ["Luna.toml"] = TOML,
      ["build.lua"] = 'local build = require("@std.build")\n'
        .. 'build.native("fast", build.cc({ sources = { "c/fast.c" } }))\n',
      ["c/fast.c"] = "#include <lua.h>\nint luaopen_fast(lua_State *L) { lua_pushinteger(L, 1); return 1; }\n",
    })
    test.eq(r.stdout, "2\n")
    local count = select(2, r.stderr:gsub("warning%[W1302%]", ""))
    test.eq(count, 1, r.stderr)
    test.eq(r.code, 1) -- the require fails
  end)
end)
