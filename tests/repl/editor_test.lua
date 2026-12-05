-- The REPL's editor without a terminal (src/cmd/repl/editor.lua): keys go in, the text, the cursor and the
-- rows it would draw come out.
local test = require("@std.test")
local editor = require("luna.cmd.repl.editor")

local function chars(text)
  local keys = {}
  for ch in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do keys[#keys + 1] = ch end
  return keys
end

-- An editor holding `text` (put in as a paste, so it may have line breaks), then the keys.
local function with(text, more)
  local ed = editor.new()
  ed:paste(text)
  for _, key in ipairs(more or {}) do ed:key(key) end
  return ed
end

test.describe("typing and deleting", function()
  test("characters are inserted at the cursor, UTF-8 included", function()
    local ed = with("héllo")
    test.eq({ ed.text, ed.pos }, { "héllo", 7 })
    ed:key("left")
    ed:key("left")
    ed:key("x")
    test.eq(ed.text, "hélxlo")
  end)

  test("backspace and delete take whole characters", function()
    local ed = with("aé日", { "backspace" })
    test.eq(ed.text, "aé")
    ed:key("left")
    ed:key("delete")
    test.eq(ed.text, "a")
    local empty = with("")
    empty:key("backspace")
    empty:key("delete")
    test.eq(empty.text, "")
  end)

  test("control characters are not inserted", function()
    test.eq(with("a", { "ctrl+x", "escape", "f1", "b" }).text, "ab")
  end)

  test("ctrl+d deletes a character, or ends the input when it is empty", function()
    local ed = with("abc", { "home", "ctrl+d" })
    test.eq(ed.text, "bc")
    test.eq(with(""):key("ctrl+d"), "eof")
  end)
end)

test.describe("moving", function()
  test("home, end, ctrl+a, ctrl+e", function()
    local ed = with("abc def", { "home" })
    test.eq(ed.pos, 1)
    ed:key("end")
    test.eq(ed.pos, 8)
    ed:key("ctrl+a")
    test.eq(ed.pos, 1)
    ed:key("ctrl+e")
    test.eq(ed.pos, 8)
  end)

  test("alt+b and alt+f jump words", function()
    local ed = with("one two_x three")
    ed:key("alt+b")
    test.eq(ed.pos, 11)
    ed:key("alt+b")
    test.eq(ed.pos, 5)
    ed:key("alt+f")
    test.eq(ed.pos, 10)
    ed:key("ctrl+left")
    test.eq(ed.pos, 5)
    ed:key("ctrl+right")
    test.eq(ed.pos, 10)
  end)

  test("home and end work on the line of the cursor", function()
    local ed = with("ab\ncd", { "left", "home" })
    test.eq(ed.pos, 4)
    ed:key("end")
    test.eq(ed.pos, 6)
  end)

  test("up and down move between the lines of a text, keeping the column", function()
    local ed = with("abcd\nef\nghijk", { "up" })
    test.eq(ed.pos, 8) -- "ef" is short: its end
    ed:key("up")
    test.eq(ed.pos, 3)
    ed:key("down")
    ed:key("down")
    test.eq(ed.pos, 11)
  end)
end)

test.describe("killing", function()
  test("ctrl+k, ctrl+u, ctrl+w, alt+d cut, ctrl+y pastes the last cut", function()
    local ed = with("hello big world", { "alt+b" })
    ed:key("ctrl+k")
    test.eq({ ed.text, ed.kill }, { "hello big ", "world" })
    ed:key("ctrl+w")
    test.eq({ ed.text, ed.kill }, { "hello ", "big " })
    ed:key("ctrl+y")
    test.eq(ed.text, "hello big ")
    ed:key("home")
    ed:key("alt+d")
    test.eq({ ed.text, ed.kill }, { " big ", "hello" })
    ed:key("end")
    ed:key("ctrl+u")
    test.eq({ ed.text, ed.kill }, { "", " big " })
  end)

  test("alt+backspace cuts a word of letters, ctrl+w up to a space", function()
    local ed = with("f(abc.def)", { "left", "alt+backspace" })
    test.eq(ed.text, "f(abc.)")
    local other = with("f(abc.def)", { "left", "ctrl+w" })
    test.eq(other.text, ")")
  end)

  test("ctrl+k at the end of a line takes the line break", function()
    local ed = with("ab\ncd", { "up", "end", "ctrl+k" })
    test.eq(ed.text, "abcd")
  end)
end)

test.describe("history", function()
  test("up and down walk the entries that start with what is typed", function()
    local ed = editor.new({ history = { "a = 1", "print(2)", "abc = 3" } })
    for _, key in ipairs(chars("a")) do ed:key(key) end
    ed:key("up")
    test.eq(ed.text, "abc = 3")
    ed:key("up")
    test.eq(ed.text, "a = 1")
    ed:key("up")
    test.eq(ed.text, "a = 1")
    ed:key("down")
    test.eq(ed.text, "abc = 3")
    ed:key("down")
    test.eq(ed.text, "a")
  end)

  test("with nothing typed every entry is a candidate; typing leaves the walk", function()
    local ed = editor.new({ history = { "one", "two" } })
    ed:key("up")
    test.eq(ed.text, "two")
    ed:key("x")
    test.eq(ed.text, "twox")
    ed:key("up")
    test.eq(ed.text, "twox") -- nothing starts with "twox"
  end)

  test("a multi-line entry is walked through as one, then up leaves it", function()
    local ed = editor.new({ history = { "a = 1", "if x then\n  y()\nend" } })
    ed:key("up")
    test.eq(ed.text, "if x then\n  y()\nend")
    ed:key("up")
    test.eq(ed.text, "a = 1")
  end)

  test("ctrl+r searches backwards, enter takes the match, escape gives it up", function()
    local ed = editor.new({ history = { "alpha = 1", "beta = 2", "alpine = 3" } })
    for _, key in ipairs(chars("x")) do ed:key(key) end
    ed:key("ctrl+r")
    for _, key in ipairs(chars("alp")) do ed:key(key) end
    test.eq(ed:shown(), "alpine = 3")
    ed:key("ctrl+r")
    test.eq(ed:shown(), "alpha = 1")
    ed:key("enter")
    test.eq({ ed.text, ed.search }, { "alpha = 1", nil })
    local other = editor.new({ history = { "alpha = 1" } })
    for _, key in ipairs(chars("keep")) do other:key(key) end
    other:key("ctrl+r")
    for _, key in ipairs(chars("alp")) do other:key(key) end
    other:key("escape")
    test.eq(other.text, "keep")
  end)

  test("a search that finds nothing shows what was typed", function()
    local ed = editor.new({ history = { "alpha" } })
    for _, key in ipairs(chars("z")) do ed:key(key) end
    ed:key("ctrl+r")
    for _, key in ipairs(chars("q")) do ed:key(key) end
    test.eq(ed:shown(), "z")
    local rows = ed:layout().rows
    test.ok(rows[#rows].segments[1][2]:find("q", 1, true))
  end)
end)

test.describe("lines", function()
  test("accept: a whole entry runs, an open one gets a line indented by its blocks", function()
    local ed = with("x = 1")
    test.eq(ed:accept(), "run")
    local open = with("if x then")
    test.eq(open:accept(), "more")
    test.eq(open.text, "if x then\n  ")
    for _, key in ipairs(chars("for i = 1, 2 do")) do open:key(key) end
    test.eq(open:accept(), "more")
    test.eq(open.text, "if x then\n  for i = 1, 2 do\n    ")
  end)

  test("an empty line after an open entry runs it as it is", function()
    local ed = with("if x then")
    ed:accept()
    test.eq(ed:accept(), "run")
  end)

  test("nothing typed is empty", function()
    test.eq(with("  "):accept(), "empty")
  end)

  test("alt+enter adds a line even when the input is whole", function()
    local ed = with("t = {")
    test.eq(ed:key("alt+enter"), "newline")
    test.eq(ed.text, "t = {\n  ")
    local whole = with("x = 1")
    whole:key("alt+enter")
    test.eq(whole.text, "x = 1\n")
  end)

  test("a paste is one insertion: line breaks stay, tabs are spaces, controls go", function()
    local ed = with("ab", { "left" })
    ed:paste("x = 1\r\n\ty = 2\27[")
    test.eq(ed.text, "ax = 1\n  y = 2[b")
  end)

  test("ctrl+c clears the input", function()
    local ed = with("abc")
    test.eq(ed:key("ctrl+c"), "clear")
    test.eq({ ed.text, ed.pos }, { "", 1 })
  end)

  test("ctrl+c on an empty input ends it, as ctrl+d does", function()
    test.eq(editor.new():key("ctrl+c"), "eof")
    test.eq(editor.new():key("ctrl+d"), "eof")
  end)

  test("ctrl+c on a multi-line input clears it", function()
    local ed = with("a\nb")
    test.eq(ed:key("ctrl+c"), "clear")
    test.eq(ed.text, "")
  end)
end)

local function row_text(row)
  local parts = {}
  for _, segment in ipairs(row.segments) do parts[#parts + 1] = segment[2] end
  return table.concat(parts)
end

test.describe("the rows it draws", function()
  test("a prompt, the text, the cursor after it", function()
    local layout = with("x = 1"):layout(40)
    test.eq(#layout.rows, 1)
    test.eq(row_text(layout.rows[1]), "> x = 1")
    test.eq(layout.cursor, { 0, 7 })
  end)

  test("a line break starts a row with the continuation prompt", function()
    local layout = with("if x then\n  y()"):layout(40)
    test.eq({ row_text(layout.rows[1]), row_text(layout.rows[2]) }, { "> if x then", "…   y()" })
    test.eq(layout.cursor, { 1, 7 })
  end)

  test("a long line wraps at the width, and the cursor follows", function()
    local layout = with(("a"):rep(30)):layout(20)
    test.eq({ row_text(layout.rows[1]), row_text(layout.rows[2]) }, { "> " .. ("a"):rep(18), ("a"):rep(12) })
    test.eq(layout.cursor, { 1, 12 })
  end)

  test("a cursor at the end of a full row is on the next one", function()
    local layout = with(("a"):rep(18)):layout(20)
    test.eq(#layout.rows, 2)
    test.eq(layout.cursor, { 1, 0 })
  end)

  test("wide characters count two columns and never split", function()
    local layout = with("日本語"):layout(20)
    test.eq(layout.cursor, { 0, 8 })
    local narrow = with("日本語"):layout(7)
    test.eq({ row_text(narrow.rows[1]), row_text(narrow.rows[2]) }, { "> 日本", "語" })
    test.eq(narrow.cursor, { 1, 2 })
  end)

  test("control bytes of a history entry are drawn as text, never sent to the terminal", function()
    local ed = editor.new({ history = { "x = '\27[2J\1\127\194\155'" } })
    ed:key("up")
    local row = ed:layout(60).rows[1]
    local drawn = row_text(row)
    test.ok(not drawn:find("[%z\1-\31\127]") and not drawn:find("\194\155", 1, true), (drawn:gsub("\27", "<ESC>")))
    test.eq(drawn, "> x = '\\x1B[2J\\x01\\x7F\\xC2\\x9B'")
    test.eq(ed:layout(60).cursor, { 0, #drawn })
    test.eq(row.width, #drawn)
  end)

  test("the cursor in the middle of the text", function()
    local ed = with("abcdef", { "left", "left" })
    test.eq(ed:layout(40).cursor, { 0, 6 })
  end)

  test("code is split into styled segments; a bracket and its partner are bold", function()
    local ed = with("f(1)", { "left" })
    local styles = {}
    for _, segment in ipairs(ed:layout(40).rows[1].segments) do styles[#styles + 1] = segment[1] .. ":" .. segment[2] end
    test.ok(table.concat(styles, "|"):find("!:", 1, true) or table.concat(styles, "|"):find("!", 1, true),
      table.concat(styles, "|"))
    local plain = with("f(1)", { "home" })
    local found = false
    for _, segment in ipairs(plain:layout(40).rows[1].segments) do
      if segment[1]:find("!", 1, true) then found = true end
    end
    test.eq(found, false)
  end)
end)

test.describe("the bytes it writes", function()
  test("a first draw writes the rows and puts the cursor back", function()
    local ed = with("ab")
    test.eq(ed:render(), "\r\27[J> ab\r\27[4C")
    local two = with("if x then\n  y")
    test.eq(two:render(), "\r\27[J> if x then\r\n…   y\r\27[5C")
    test.eq(two.cursor_row, 1)
  end)

  test("the next draw goes back up to the first row", function()
    local ed = with("if x then\n  y")
    ed:render()
    ed:key("up")
    local bytes = ed:render()
    test.eq(bytes:sub(1, 5), "\27[1A\r") -- one row up from where the cursor was
    test.eq(ed.cursor_row, 0)
  end)

  test("finish moves below what is drawn", function()
    local ed = with("if x then\n  y", { "up" })
    ed:render()
    test.eq(ed:finish(), "\27[1B\r\n")
    test.eq(with("x"):finish(), "\r\n") -- (nothing drawn yet: one row)
  end)

  test("with colors, keywords are painted", function()
    local ed = with("local x", {})
    ed.depth = 16
    test.ok(ed:render():find("\27[1;35mlocal", 1, true), ed:render())
  end)
end)

local function completer(items)
  return function(text, pos)
    local partial = text:sub(1, pos - 1):match("[%w_]*$")
    local found = {}
    for _, item in ipairs(items) do
      if item.name:sub(1, #partial) == partial then found[#found + 1] = item end
    end
    return { start = pos - #partial, partial = partial, items = found }
  end
end

local ITEMS = {
  { name = "read", kind = "function", sig = "(path)", summary = "Reads a file." },
  { name = "read_lines", kind = "function" },
  { name = "remove", kind = "function" },
  { name = "write", kind = "function" },
}

local function completing(text, keys)
  local ed = editor.new({ complete = completer(ITEMS), width = 40 })
  ed:paste(text)
  for _, key in ipairs(keys or {}) do ed:key(key) end
  return ed
end

test.describe("completion", function()
  test("one candidate is inserted", function()
    local ed = completing("wr", { "tab" })
    test.eq({ ed.text, ed.pos, ed.menu }, { "write", 6, nil })
  end)

  test("several insert what they share and open the menu", function()
    local ed = completing("re", { "tab" })
    test.eq(ed.text, "re")
    test.eq(#ed.menu.items, 3)
    local one = completing("rea", { "tab" })
    test.eq(one.text, "read")
    test.eq(#one.menu.items, 2)
  end)

  test("nothing to complete leaves the text; at the start of a line a tab indents", function()
    test.eq(completing("zz", { "tab" }).text, "zz")
    test.eq(completing("", { "tab" }).text, "  ")
    test.eq(completing("x = ", { "tab" }).text, "x = ")
  end)

  test("tab and the arrows move in the menu, around; enter takes the name; escape closes", function()
    local ed = completing("re", { "tab", "tab" })
    test.eq(ed.menu.selected, 2)
    ed:key("down")
    test.eq(ed.menu.selected, 3)
    ed:key("tab")
    test.eq(ed.menu.selected, 1)
    ed:key("up")
    test.eq(ed.menu.selected, 3)
    ed:key("shift+tab")
    test.eq(ed.menu.selected, 2)
    test.eq(ed:key("enter"), nil)
    test.eq({ ed.text, ed.menu }, { "read_lines", nil })
    local closed = completing("re", { "tab", "escape" })
    test.eq({ closed.text, closed.menu }, { "re", nil })
  end)

  test("any other key closes the menu and does its own work", function()
    local ed = completing("re", { "tab", "a" })
    test.eq({ ed.text, ed.menu }, { "rea", nil })
  end)

  test("the menu is drawn under the line: columns, the selected inverse, its detail", function()
    local ed = completing("re", { "tab" })
    local layout = ed:layout()
    test.eq(#layout.rows, 3) -- the line, one row of names (they fit), the detail
    test.eq(layout.rows[2].segments[1], { "selected", "read        " })
    test.eq(layout.rows[2].segments[2], { "menu", "read_lines  " })
    test.eq(layout.rows[3].segments[1], { "detail", "read(path)  function  Reads a file." })
    test.eq(layout.cursor, { 0, 4 })
    ed.depth = 16
    local bytes = ed:render()
    test.ok(bytes:find("\27[7m", 1, true), "the selected name is inverse")
  end)

  test("a long menu shows a few rows, the page of the selected one", function()
    local items = {}
    for i = 1, 40 do items[i] = { name = ("name%02d_xxxxxxxxxxxxxxxxxxxxx"):format(i), kind = "value" } end
    local ed = editor.new({ complete = completer(items), width = 40 })
    ed:paste("na")
    ed:key("tab")
    test.eq(#ed:layout().rows, 1 + 6 + 1)
    for _ = 1, 39 do ed:key("tab") end
    test.eq(ed.menu.selected, 40)
    local rows = ed:layout().rows
    test.ok(rows[#rows - 1].segments[1][2]:find("name40", 1, true) or rows[#rows - 1].segments[1][1] == "selected")
  end)

  test("the hint is dim text after the line when it fits; the documentation arriving refreshes it", function()
    local hints = { value = nil }
    local ed = editor.new({
      width = 60,
      hint = function() return hints.value end,
      complete = completer(ITEMS),
    })
    ed:paste("fs.read(")
    ed:update_hint()
    test.eq(ed.hint_text, nil)
    hints.value = { key = "@std.fs.read", sig = "(path)", summary = "Reads a file." }
    ed:refresh()
    local layout = ed:layout()
    test.eq(layout.rows[1].segments[#layout.rows[1].segments], { "hint", "  @std.fs.read(path)  Reads a file." })
    test.eq(layout.cursor, { 0, 10 })
    ed.width = 20
    local narrow = ed:layout().rows[1]
    test.ok(narrow.width <= 20)
  end)
end)
