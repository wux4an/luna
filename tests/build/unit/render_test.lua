-- luna.cmd.diagnostics.render: rustc's layout for every diagnostic luna
-- prints (internals/specs/luna-lint.md), and its short and JSON forms.
local fs = require("@std.fs")
local json = require("@std.json")
local test = require("@std.test")
local render = require("luna.cmd.diagnostics.render")

local DIR = assert(fs.temp_dir())
local function file(name, text)
  local path = DIR .. "/" .. name
  assert(fs.write(path, text))
  return path
end

local APP = file("app.lua", "local fs = require(\"@std.fs\")\n\nlocal function load(path)\n"
  .. "    local text = fs.raed(path)\n    return text\nend\n\nload(\"x\")\nprint(1)\nprint(2)\n")

test("rustc's layout: header, location, the line, carets, help and notes", function()
  local text = render.pretty({
    level = "error",
    code = "E0204",
    message = "attempt to call a nil value (field 'raed')",
    file = APP,
    line = 4,
    column = 18,
    end_column = 24,
    label = "`fs` has no field `raed`",
    help = { "did you mean `fs.read`?" },
    notes = { "`luna --explain E0204`" },
  }, { display = "app.lua" })
  test.eq(text, table.concat({
    "error[E0204]: attempt to call a nil value (field 'raed')",
    "  --> app.lua:4:18",
    "   |",
    " 4 |     local text = fs.raed(path)",
    "   |                  ^^^^^^^ `fs` has no field `raed`",
    "   |",
    "   = help: did you mean `fs.read`?",
    "   = note: `luna --explain E0204`",
    "",
  }, "\n"))
end)

test("the gutter takes the width of the largest line number", function()
  local text = render.pretty({
    level = "warning",
    code = "L3001",
    message = "unused",
    file = APP,
    line = 10,
    column = 1,
    end_column = 5,
  }, { display = "app.lua" })
  test.eq(text, table.concat({
    "warning[L3001]: unused",
    "   --> app.lua:10:1",
    "    |",
    " 10 | print(2)",
    "    | ^^^^^",
    "",
  }, "\n"))
end)

test("a span over several lines: the first and the last, with an ellipsis between", function()
  local text = render.pretty({
    level = "error",
    code = "E0102",
    message = "'end' expected",
    file = APP,
    line = 3,
    column = 1,
    end_line = 6,
    end_column = 3,
    label = "this function",
  }, { display = "app.lua" })
  test.eq(text, table.concat({
    "error[E0102]: 'end' expected",
    "  --> app.lua:3:1",
    "   |",
    " 3 | local function load(path)",
    "   | ^^^^^^^^^^^^^^^^^^^^^^^^^",
    "...",
    " 6 | end",
    "   | ^^^ this function",
    "",
  }, "\n"))
end)

test("tabs and wide characters keep the carets under the text", function()
  local path = file("wide.lua", "\tlocal 名前 = nil + 1\n")
  local text = render.pretty({
    level = "error",
    code = "E0205",
    message = "arithmetic on nil",
    file = path,
    line = 1,
    column = 17,
    end_column = 19,
  }, { display = "wide.lua" })
  -- The tab shows as 4 columns, each of 名前 as 2: "nil" starts at column 18.
  test.eq(text, table.concat({
    "error[E0205]: arithmetic on nil",
    "  --> wide.lua:1:17",
    "   |",
    " 1 |     local 名前 = nil + 1",
    "   | " .. (" "):rep(17) .. "^^^",
    "",
  }, "\n"))
end)

test("a line without a column: its text underlined, the location without a column", function()
  local text = render.pretty({
    level = "error",
    code = "E0204",
    message = "attempt to call field 'raed'",
    file = APP,
    line = 4,
  }, { display = "app.lua" })
  test.eq(text, table.concat({
    "error[E0204]: attempt to call field 'raed'",
    "  --> app.lua:4",
    "   |",
    " 4 |     local text = fs.raed(path)",
    "   |     ^^^^^^^^^^^^^^^^^^^^^^^^^^",
    "",
  }, "\n"))
end)

test("no source to show: the location only", function()
  local text = render.pretty({
    level = "error",
    code = "E0301",
    message = "module not found: x",
    file = DIR .. "/missing.lua",
    line = 3,
    column = 1,
  }, { display = "missing.lua" })
  test.eq(text, "error[E0301]: module not found: x\n  --> missing.lua:3:1\n")
  test.eq(render.pretty({ level = "error", code = "E0601", message = "no project" }), "error[E0601]: no project\n")
end)

test("colors only when asked: the level, the gutter, the carets", function()
  local plain = render.pretty({
    level = "warning",
    code = "L3001",
    message = "unused",
    file = APP,
    line = 10,
    column = 1,
    end_column = 5,
  }, { display = "app.lua" })
  local colored = render.pretty({
    level = "warning",
    code = "L3001",
    message = "unused",
    file = APP,
    line = 10,
    column = 1,
    end_column = 5,
  }, { display = "app.lua", depth = 16 })
  test.neq(colored, plain)
  test.eq((colored:gsub("\27%[[%d;]*m", "")), plain)
end)

test("short and JSON forms", function()
  local d = {
    level = "warning",
    code = "L2050",
    name = "unchecked-result",
    message = "the error is never checked",
    file = APP,
    line = 4,
    column = 5,
    end_column = 9,
  }
  test.eq(render.short(d, { display = "app.lua" }), "app.lua:4:5: warning[L2050]: the error is never checked")
  local decoded = json.decode(render.json(d, { display = "app.lua" }))
  test.eq({ decoded.file, decoded.line, decoded.column, decoded.code, decoded.name, decoded.level },
    { "app.lua", 4, 5, "L2050", "unchecked-result", "warning" })
end)

test("bad input raises", function()
  test.raises(function() render.pretty({ level = "fatal", message = "x" }) end, "render")
  test.raises(function() render.pretty({ level = "error" }) end, "render")
end)

fs.remove(DIR, { recursive = true })
