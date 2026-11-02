-- luna doc's doctests (luna.cmd.doc.doctest, luna.cmd.doc.check): the
-- blocks of a comment, the `-->` of a line, the program of a file (its
-- lines where they are in the file) and what a check accepts.
local test = require("@std.test")
local check = require("luna.cmd.doc.check")
local doctest = require("luna.cmd.doc.doctest")

test("blocks: ```lua only, their kind, hidden lines, unclosed ones left out", function()
  local blocks = doctest.blocks({
    "Some text.", "", "```lua", "# local x = 1", "x --> 1", "#t", "```", "```sh", "echo", "```",
    "```lua no-run", "a()", "```", "```lua should-raise", "error()", "```", "```lua ignore", "?", "```",
    "```lua", "unclosed",
  }, 10)
  test.eq(#blocks, 4)
  test.eq(blocks[1].kind, "run")
  test.eq({ blocks[1].open, blocks[1].close }, { 12, 16 })
  test.eq(blocks[1].lines, {
    { text = "local x = 1", line = 13, hidden = true },
    { text = "x --> 1", line = 14 },
    { text = "#t", line = 15 },
  })
  test.eq(doctest.shown(blocks[1]), "x --> 1\n#t")
  test.eq({ blocks[2].kind, blocks[3].kind, blocks[4].kind }, { "no-run", "should-raise", "ignore" })
end)

test("blocks: an indented fence's lines lose its indentation", function()
  local blocks = doctest.blocks({ "  ```lua", "  f() --> 1", "    g()", "  ```" }, 1)
  test.eq(blocks[1].lines[1].text, "f() --> 1")
  test.eq(blocks[1].lines[2].text, "  g()")
end)

test("arrow: outside strings and long strings only", function()
  test.eq({ doctest.arrow('f("a") --> "b"') }, { 'f("a")', '"b"' })
  test.eq({ doctest.arrow('f("-->") -->  2 ') }, { 'f("-->")', "2" })
  test.eq({ doctest.arrow("f([[-->]]) --> 3") }, { "f([[-->]])", "3" })
  test.eq({ doctest.arrow("f('it''s') --> 4") }, { "f('it''s')", "4" })
  test.eq(doctest.arrow("f() -- a comment --> no"), nil)
  test.eq(doctest.arrow("f()"), nil)
end)

-- The lines of a program.
local function lines_of(text)
  local out = {}
  for line in text:gmatch("([^\n]*)\n") do out[#out + 1] = line end
  return out
end

test("program: every line where it is in the file; the module as a local when nothing is required", function()
  local blocks = doctest.blocks({ "Adds.", "```lua", "calc.add(1, 2) --> 3", "local y = calc.add(1, 1) --> 2", "```" }, 3)
  local lines = lines_of(doctest.program("src/calc.lua", { {
    name = "doc: calc.add (block 1)",
    module = "calc",
    block = blocks[1],
  } }))
  test.eq(#lines, 7)
  test.eq(lines[1], 'local __doc = require("luna.cmd.doc.check");')
  test.eq(lines[4], '__doc.test("doc: calc.add (block 1)", function() local calc = require("calc");')
  test.eq(lines[5], '__doc.check("src/calc.lua:5", function() return calc.add(1, 2) end, "3")')
  test.eq(lines[6], 'local y = __doc.check("src/calc.lua:6", function() return calc.add(1, 1) end, "2")')
  test.eq(lines[7], "end)")
end)

test("program: an expression over lines, a block that requires, should-raise", function()
  local blocks = doctest.blocks({
    "```lua", 'local m = require("m")', "m.f(", "  1) --> 2", "```", "```lua should-raise", "error('x')", "```",
  }, 1)
  local lines = lines_of(doctest.program("a.lua", {
    { name = "one", module = "calc", block = blocks[1] },
    { name = "two", module = "calc", block = blocks[2] },
  }))
  -- (It requires another module: its own still comes as a local.)
  test.eq(lines[1],
    'local __doc = require("luna.cmd.doc.check"); __doc.test("one", function() local calc = require("calc");')
  test.eq(lines[3], '__doc.check("a.lua:4", function() return m.f(')
  test.eq(lines[4], "  1) end, \"2\")")
  test.eq(lines[6], '__doc.test("two", function() __doc.raises("a.lua:6", function() local calc = require("calc");')
  test.eq(lines[8], "end) end)")
  test.ok(loadstring(table.concat(lines, "\n")), "the program compiles")
end)

test("check: values deeply, several values, `...`, errors, what is not a literal", function()
  test.eq({ check.check("f:1", function() return { a = { 1 } } end, "{a = {1}}") }, { { a = { 1 } } })
  test.eq({ check.check("f:1", function() return nil, "no", "not_found" end, 'nil, "no"') }, { nil, "no", "not_found" })
  test.raises(function() check.check("f:2", function() return 1 end, "2") end, "f:2: expected 2, got 1")
  test.raises(function() check.check("f:3", function() return { 1 } end, "{2}") end, "f:3: ")
  check.check("f:4", function() return 1 end, "...")
  test.raises(function() check.check("f:4", function() error("boom") end, "...") end, "boom")
  check.check("f:5", function() error("bad input: x") end, "error: input")
  check.check("f:5", function() error("bad input: x") end, "error: bad...")
  test.raises(function() check.check("f:6", function() error("bad") end, "error: good") end, "f:6:")
  test.raises(function() check.check("f:6", function() return 1 end, "error: bad") end, "f:6:")
  test.raises(function() check.check("f:6", function() error("abc") end, "error: b...") end, "f:6:")
  -- Not literals: run, not checked.
  test.eq({ check.check("f:7", function() return 1 end, "table: 0x1234") }, { 1 })
  test.eq({ check.check("f:7", function() return 1 end, "x") }, { 1 })
  test.eq({ check.check("f:7", function() return math.huge end, "math.huge") }, { math.huge })
end)

test("check: should-raise", function()
  check.raises("f:1", function() error("x") end)
  test.raises(function() check.raises("f:2", function() end) end, "f:2:")
end)

test("hidden lines are not shown: in Markdown and in a block's code", function()
  test.eq(doctest.hide("Text\n# not hidden\n```lua\n# local x = 1\nx --> 1\n```\n```sh\n# a comment\n```"),
    "Text\n# not hidden\n```lua\nx --> 1\n```\n```sh\n# a comment\n```")
  test.eq(doctest.hide_lines("# local x = 1\n#\nx\n#t\n"), "x\n#t\n")
end)

test("check: print's output, an int64 against its digits, an ellipsis that shows a value in part", function()
  check.printed("f:1", function() return "a", 2 end, "a  2")
  check.printed("f:1", function() return "hi" end, '"hi"')
  check.printed("f:1", function() return 1.5 end, "1.5")
  check.printed("f:1", function() return os.time() end, "1790000000 (… now)")
  test.raises(function() check.printed("f:2", function() return "a" end, "b") end, "f:2:")
  local int64 = require("@std.int64")
  check.check("f:3", function() return int64("9007199254740993") end, "9007199254740993")
  test.raises(function() check.check("f:3", function() return int64(1) end, "2") end, "f:3:")
  check.check("f:4", function() return "01ARYZ6S41HXVBKN809JJ6V8ZC" end, '"01ARYZ6S41…"')
end)

test("program: print(x) --> checks what print writes; the module local unless the block requires it", function()
  local blocks = doctest.blocks({
    "```lua", "print(m.f()) --> 1  2", "```",
    "```lua", 'local crypto = require("@std.crypto")', "tls.f()", "```",
    "```lua", 'local tls = require("@std.tls")', "```",
  }, 1)
  local lines = lines_of(doctest.program("a.lua", {
    { name = "one", module = "m", block = blocks[1] },
    { name = "two", module = "@std.tls", block = blocks[2] },
    { name = "three", module = "@std.tls", block = blocks[3] },
  }))
  test.eq(lines[2], '__doc.printed("a.lua:2", function() return m.f() end, "1  2")')
  test.ok(lines[4]:find('local tls = require("@std.tls");', 1, true), lines[4])
  test.ok(not lines[7]:find("local tls = require", 1, true), lines[7])
end)

test("program: a keyword module has no local, a newline in a name keeps the lines, a long string's --> is text",
  function()
    local blocks = doctest.blocks({ "```lua", "f() --> 1", "```" }, 1)
    local text = doctest.program("a.lua", { { name = "doc:\nx", module = "repeat", block = blocks[1] } })
    test.ok(not text:find("local repeat", 1, true), text)
    test.ok(loadstring(text), "it compiles")
    test.eq(#lines_of(text), 3)
    blocks = doctest.blocks({ "```lua", "local s = [[", "x --> 1", "]]", "```" }, 1)
    local lines = lines_of(doctest.program("a.lua", { { name = "n", block = blocks[1] } }))
    test.eq(lines[3], "x --> 1")
  end)

test("hidden lines: a # line inside a long string is text, and t[1] = f() --> v is a check", function()
  test.eq(doctest.hidden({ "# local x = 1", "local s = [[", "# Title", "]]" }), { true, false, false, false })
  test.eq(doctest.hide("```lua\nlocal md = [[\n# Title\n]]\n# hidden()\n```"), "```lua\nlocal md = [[\n# Title\n]]\n```")
  local blocks = doctest.blocks({ "```lua", "t[1] = f() --> 5", "```" }, 1)
  local lines = lines_of(doctest.program("a.lua", { { name = "n", block = blocks[1] } }))
  test.eq(lines[2], 't[1] = __doc.check("a.lua:2", function() return f() end, "5")')
end)

test("links: one slash after a base URL, and an inventory's names are text only", function()
  local links = require("luna.cmd.doc.links")
  test.eq({ links.resolver({ pl = "https://x.org/Penlight/" })("pl.List") }, { "https://x.org/Penlight/", true })
  test.eq(links.parse('window.lunaLinks = {"a":"a.html","b":{}};\n'), { a = "a.html" })
end)

test("coverage: a method a class inherits is its parent's, counted once", function()
  local coverage = require("luna.cmd.doc.coverage")
  local rows = coverage.compute({
    modules = { { name = "a", kind = "table", doc = "A.", functions = {}, values = {} } },
    types = {
      { name = "Base", module = "a", doc = "B.", methods = { { path = "Base:d", doc = "D." } }, fields = {} },
      { name = "Child", module = "a", doc = "C.", methods = { { path = "Child:d", doc = "D.", from = "Base" } }, fields = {} },
    },
  })
  test.eq(rows[1].functions, 1)
end)
