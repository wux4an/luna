-- luna lsp's open documents (luna.cmd.lsp.documents): their text from
-- didOpen and didChange, positions in UTF-16 (LSP's default), UTF-8 or
-- UTF-32 code units.
local test = require("@std.test")
local documents = require("luna.cmd.lsp.documents")

local function range(l1, c1, l2, c2)
  return { start = { line = l1, character = c1 }, ["end"] = { line = l2, character = c2 } }
end

test("a full change replaces the text", function()
  local docs = documents.new()
  docs:open("file:///a.lua", "one\n", 1)
  docs:change("file:///a.lua", { { text = "two\n" } }, 2)
  test.eq(docs:text("file:///a.lua"), "two\n")
end)

test("incremental changes, in order, by line and column", function()
  local docs = documents.new()
  docs:open("u", "local a = 1\nlocal b = 2\n", 1)
  docs:change("u", {
    { range = range(0, 6, 0, 7), text = "x" },
    { range = range(1, 0, 1, 0), text = "-- note\n" },
    { range = range(2, 10, 2, 11), text = "20" },
  }, 2)
  test.eq(docs:text("u"), "local x = 1\n-- note\nlocal b = 20\n")
end)

test("UTF-16 columns: a letter outside the BMP counts as two units", function()
  local docs = documents.new()
  docs:open("u", 'print("é😀x")\n', 1)
  -- p r i n t ( " é 😀(2 units) x
  docs:change("u", { { range = range(0, 10, 0, 11), text = "y" } }, 2)
  test.eq(docs:text("u"), 'print("é😀y")\n')
end)

test("UTF-8 and UTF-32 columns, as the server may negotiate", function()
  local utf8 = documents.new("utf-8")
  utf8:open("u", 'x = "é!"\n', 1)
  utf8:change("u", { { range = range(0, 7, 0, 8), text = "?" } }, 2)
  test.eq(utf8:text("u"), 'x = "é?"\n')
  local utf32 = documents.new("utf-32")
  utf32:open("u", 'x = "😀!"\n', 1)
  utf32:change("u", { { range = range(0, 6, 0, 7), text = "?" } }, 2)
  test.eq(utf32:text("u"), 'x = "😀?"\n')
end)

test("CRLF and a last line without a line break", function()
  local docs = documents.new()
  docs:open("u", "a\r\nb", 1)
  docs:change("u", { { range = range(1, 1, 1, 1), text = "c" } }, 2)
  test.eq(docs:text("u"), "a\r\nbc")
end)

test("positions past a line's end or the text's end are clamped", function()
  local docs = documents.new()
  docs:open("u", "ab\ncd\n", 1)
  docs:change("u", { { range = range(0, 99, 1, 0), text = "" } }, 2)
  test.eq(docs:text("u"), "abcd\n")
  docs:change("u", { { range = range(5, 0, 9, 0), text = "end\n" } }, 3)
  test.eq(docs:text("u"), "abcd\nend\n")
end)

test("the end position of a text, for an edit of all of it", function()
  local docs = documents.new()
  test.eq(docs:end_of("a\nbc"), { line = 1, character = 2 })
  test.eq(docs:end_of("a\n"), { line = 1, character = 0 })
  test.eq(docs:end_of(""), { line = 0, character = 0 })
  test.eq(docs:end_of("x😀"), { line = 0, character = 3 })
end)

test("closed documents are forgotten", function()
  local docs = documents.new()
  docs:open("u", "x\n", 1)
  docs:close("u")
  test.eq(docs:text("u"), nil)
  docs:change("u", { { text = "y" } }, 2) -- not open: ignored
  test.eq(docs:text("u"), nil)
end)

test("a stray lead byte of UTF-8 never swallows a line break", function()
  local docs = documents.new()
  docs:open("u", "ab\240\ncd\n", 1)
  docs:change("u", { { range = range(1, 0, 1, 1), text = "X" } }, 2)
  test.eq(docs:text("u"), "ab\240\nXd\n")
  docs:change("u", { { range = range(0, 3, 0, 9), text = "!" } }, 3)
  test.eq(docs:text("u"), "ab\240!\nXd\n")
end)
