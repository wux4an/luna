-- The REPL's input logic (internals/specs/luna-repl.md, src/cmd/repl/complete.lua): is the input complete,
-- is it an expression, and the top-level locals that later entries see. Pure: no box, no terminal.
local test = require("@std.test")
local complete = require("luna.cmd.repl.complete")

local function kind(input)
  return (complete.check(input))
end

test.describe("check: what the input is", function()
  test("blank input is empty", function()
    test.eq(kind(""), "empty")
    test.eq(kind("  \n\t "), "empty")
  end)

  test("an expression is tried as `return <input>`", function()
    local k, code = complete.check("1 + 1")
    test.eq({ k, code }, { "expression", "return 1 + 1" })
    test.eq(kind("{name = 'luna'}"), "expression")
    test.eq(kind("fs.read"), "expression")
    test.eq(kind("f(1)"), "expression")
    test.eq(kind("x -- a comment"), "expression")
  end)

  test("a statement runs as it is", function()
    local k, code = complete.check("x = 1")
    test.eq({ k, code }, { "statement", "x = 1" })
    test.eq(kind("for i = 1, 3 do print(i) end"), "statement")
    test.eq(kind("local a, b = 1, 2"), "statement")
    test.eq(kind("return 5"), "statement")
  end)

  test("input that ends too early is incomplete", function()
    for _, input in ipairs({
      "if x then",
      "for i = 1, 3 do\n  print(i)",
      "function f()",
      "while true do",
      "repeat",
      "x = {",
      "{1, 2,",
      "f(1,",
      "x = 1 +",
      "x = [[long",
      "--[[ a long comment",
      "x = 'a\\",
      "local t = {\n  a = 1,\n",
      "a.",
      "return",
    }) do
      local k, _ = complete.check(input)
      test.eq({ input, k == "incomplete" or k == "statement" }, { input, true })
    end
    test.eq(kind("if x then"), "incomplete")
    test.eq(kind("x = [[long"), "incomplete")
    test.eq(kind("--[[ a long comment"), "incomplete")
    test.eq(kind("x = 'a\\"), "incomplete")
    test.eq(kind("{1, 2,"), "incomplete")
    test.eq(kind("f(1,"), "incomplete")
    test.eq(kind("x = 1 +"), "incomplete")
  end)

  test("a mistake is an error with Lua's message", function()
    local k, message = complete.check("x = = 1")
    test.eq(k, "error")
    test.eq(message, "repl:1: unexpected symbol near '='")
    test.eq(kind("end"), "error")
    test.eq(kind("x = 'unfinished"), "error")
    test.eq(kind("f(1))"), "error")
    local _, m = complete.check("x = 1\ny = = 2")
    test.eq(m, "repl:2: unexpected symbol near '='")
  end)

  test("an expression that is not valid reports its own error", function()
    local k, message = complete.check("{1,, 2}")
    test.eq(k, "error")
    test.ok(message:find("unexpected symbol near ','", 1, true), message)
  end)

  test("a string with <eof> inside does not look incomplete", function()
    test.eq(kind("x = \"near '<eof>'\" )"), "error")
  end)
end)

test.describe("locals: top-level locals become the session's", function()
  local function rewrite(input)
    local code, names = complete.locals(input)
    return code, names
  end

  test("local a, b = ... drops the local and names them", function()
    local code, names = rewrite("local a, b = 1, 2")
    test.eq({ code, names }, { "a, b = 1, 2", { "a", "b" } })
  end)

  test("local function f becomes function f", function()
    local code, names = rewrite("local function f(x) return x end")
    test.eq({ code, names }, { "function f(x) return x end", { "f" } })
  end)

  test("local without a value is set to nil", function()
    local code, names = rewrite("local a, b")
    test.eq({ code, names }, { "a, b = nil, nil", { "a", "b" } })
    local code2 = rewrite("local c; local d = 2")
    test.eq(code2, "c = nil; d = 2")
  end)

  test("locals inside blocks and functions stay locals", function()
    for _, input in ipairs({
      "do local a = 1 end",
      "for i = 1, 2 do local x = i end",
      "if y then local z = 1 else local w = 2 end",
      "function g() local a = 1 return a end",
      "local f = function() local b = 2 end",
      "repeat local k = 1 until k",
      "while c do local j = 1 end",
    }) do
      local code, names = rewrite(input)
      local expected = input:gsub("^local ", "")
      test.eq({ input, code, names },
        { input, expected, input:match("^local (%a+)") and { input:match("^local (%a+)") } or {} })
    end
  end)

  test("what is in strings and comments is not code", function()
    local code, names = rewrite("print('local x = 1') -- local y = 2\nlocal z = [[ local w ]]")
    test.eq(code, "print('local x = 1') -- local y = 2\nz = [[ local w ]]")
    test.eq(names, { "z" })
  end)

  test("line numbers do not move", function()
    local code = rewrite("local a = 1\nlocal function f() end\nlocal b")
    test.eq(code, "a = 1\nfunction f() end\nb = nil")
  end)

  test("an entry without locals is the same text", function()
    local code, names = rewrite("x = 1 print(x)")
    test.eq({ code, names }, { "x = 1 print(x)", {} })
  end)

  test("the rewritten code still compiles", function()
    for _, input in ipairs({ "local a, b = 1, 2", "local function f() return f end", "local a\nlocal b = a" }) do
      local code = rewrite(input)
      test.ok(loadstring(code, "=t"), code)
    end
  end)
end)

test.describe("depth: the indentation of the next line", function()
  test("blocks and brackets that are open", function()
    test.eq(complete.depth("x = 1"), 0)
    test.eq(complete.depth("if x then"), 1)
    test.eq(complete.depth("if x then\n  for i = 1, 2 do"), 2)
    test.eq(complete.depth("if x then\n  y()\nelse"), 1)
    test.eq(complete.depth("function f()\n  return {"), 2)
    test.eq(complete.depth("repeat"), 1)
    test.eq(complete.depth("repeat x() until y"), 0)
    test.eq(complete.depth("f(a,"), 1)
    test.eq(complete.depth("t = {\n  {1, 2},"), 1)
  end)

  test("strings and comments do not open anything", function()
    test.eq(complete.depth("x = 'if (' -- do {"), 0)
    test.eq(complete.depth("x = [[ function ( ]]"), 0)
  end)

  test("too many closers do not go below zero", function()
    test.eq(complete.depth("end end )"), 0)
  end)
end)

test.describe("match: the bracket at the cursor", function()
  test("an opener under the cursor, a closer before it", function()
    test.eq({ complete.match("f(a)", 2) }, { 2, 4 })
    test.eq({ complete.match("f(a)", 5) }, { 2, 4 })
    test.eq({ complete.match("f(a)", 4) }, { 2, 4 })
  end)

  test("nested and mixed brackets", function()
    test.eq({ complete.match("t = {f(1), [2]}", 5) }, { 5, 15 })
    test.eq({ complete.match("t = {f(1), [2]}", 7) }, { 7, 9 })
  end)

  test("none: no bracket, an unclosed one, a mismatch", function()
    test.eq({ complete.match("abc", 2) }, {})
    test.eq({ complete.match("f(a", 2) }, {})
    test.eq({ complete.match("(]", 1) }, {})
  end)

  test("brackets in strings and comments are not brackets", function()
    test.eq({ complete.match("f('(') -- )", 2) }, { 2, 6 })
  end)
end)
