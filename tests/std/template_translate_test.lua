-- binaries.sh: skip (it requires @std.template's internal translator, which only @std code may in a binary)
-- @std.template's translator (src/std/template/internal/translate.lua): the
-- chunk as pieces covering the source, for luna lsp (internals/specs/luna-lsp.md),
-- whose plugin turns them into LuaLS's edits of the template.
local template = require("@std.template")
local translate = require("@std.template.internal.translate")
local test = require("@std.test")

local SOURCES = {
  "Hi <%= name %>",
  "<%\n---@param name string\n---@param items? {n: number}[]\n-%>\nHi <%= name %>\n",
  "<% for _, x in ipairs(xs) do -%>\n  <li><%= x %></li>\n<% end -%>\n",
  "<%# a comment\nover two lines %>after",
  "a <%% literal <%- raw %> and <%= escaped -%>\nnext",
  "<% local x = 1 -- a line comment %><%= x %>",
  "<% ---@param n integer %><%= n * 2 %><%  if n then %>yes<% end %>",
  "<%\n---@param price number\n---@helper money fun(n: number): string\n%><%= money(price) %>",
  "\r\nline\twith \"quotes\" and \\ and \0 and \127<%= 1 %>",
  "",
  "<%=  spaced  %>|<%=x%>",
}

test.each((function()
  local cases = {}
  for i, source in ipairs(SOURCES) do cases[i] = { name = ("source %d"):format(i), source = source } end
  return cases
end)(), function(case)
  local source = case.source
  local chunk = assert(translate.chunk(source, "t"))
  local code, pieces = chunk.code, chunk.pieces
  test.eq(code, template.to_lua(source, { name = "t" }), "the pieces are to_lua's chunk")
  local joined, at = {}, 1
  for i, piece in ipairs(pieces) do
    joined[i] = piece.text
    test.eq(piece.start, at, "the pieces cover the source in order")
    at = piece.finish + 1
    if piece.code then test.eq(piece.text, source:sub(piece.start, piece.finish), "code is the source's own") end
  end
  test.eq(at, #source + 1, "up to its end")
  test.eq(table.concat(joined), code)
  test.eq(select(2, code:gsub("\n", "")), select(2, source:gsub("\n", "")), "lines 1:1")
  test.ok(not code:find(" \n"), "no trailing spaces")
end)

test("the declarations", function()
  test.eq(assert(translate.chunk(SOURCES[8], "t")).decl, {
    params = { { name = "price", optional = false, type = "number", line = 2 } },
    helpers = { { name = "money", optional = false, type = "fun(n: number): string", line = 3 } },
  })
end)

test("errors: nil and the message", function()
  test.eq({ translate.chunk("<%= x", "t") }, { nil, "t:1: unclosed <%=" })
  test.eq({ translate.chunk("<% ---@param a %>", "t") }, { nil, "t:1: bad type for input 'a'" })
end)
