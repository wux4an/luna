-- luna doc's comments (luna.cmd.doc.comments): the comment of a definition
-- or of a file, its prose and its annotations, as luna doc reads them.
local test = require("@std.test")
local comments = require("luna.cmd.doc.comments")

local function lines(text)
  local out = {}
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do out[#out + 1] = line end
  return out
end

local GREET = lines(table.concat({
  "-- Greetings in several languages.", --  1
  "--", --  2
  "-- ```lua", --  3
  '-- greet.hello("Ada") --> "Hello, Ada!"',
  "-- ```", --  5
  "local greet = {}", --  6
  "", --  7
  "--- Greets someone by name. It knows two languages.",
  "---@since 1.2.0", --  9
  "---@keyword salute, hi", -- 10
  "---@param name string who to greet", -- 11
  '---@param lang? "en"|"es" the language (default "en")',
  "---@return string greeting", -- 13
  "---@see greet.bye", -- 14
  "function greet.hello(name, lang) end",
  "",
  "---@deprecated use greet.hello", -- 17
  "function greet.hi() end", -- 18
  "return greet",
}, "\n"))

test("the block above a definition, its prose and its tags", function()
  local doc = comments.parse(comments.block(GREET, 15))
  test.eq(doc.prose, "Greets someone by name. It knows two languages.")
  test.eq(doc.since, "1.2.0")
  test.eq(doc.keywords, { "salute", "hi" })
  test.eq(doc.see, { "greet.bye" })
  test.eq(doc.params.name, { type = "string", doc = "who to greet", optional = false })
  test.eq(doc.params.lang, { type = '"en"|"es"', doc = 'the language (default "en")', optional = true })
  test.eq(doc.returns, { { type = "string", name = "greeting", doc = nil } })
end)

test("@deprecated with and without its text", function()
  test.eq(comments.parse(comments.block(GREET, 18)).deprecated, "use greet.hello")
  test.eq(comments.parse({ "---@deprecated" }).deprecated, true)
end)

test("a definition without a comment has an empty block", function()
  test.eq(comments.block(GREET, 6), {})
  test.eq(comments.parse({}).prose, "")
end)

test("the file's leading comment is the module's docs", function()
  test.eq(comments.leading(GREET), { "Greetings in several languages.", "", "```lua",
    'greet.hello("Ada") --> "Hello, Ada!"', "```" })
  test.eq(comments.leading(lines("#!/usr/bin/env luna\n-- A tool.\nprint(1)\n")), { "A tool." })
  -- An item's own comment (with tags) at the top is not the module's.
  test.eq(comments.leading(lines("--- A slug.\n---@param s string\nreturn function(s) end\n")), nil)
  test.eq(comments.leading(lines("local x = 1\n")), nil)
end)

test("types with spaces, unions and functions; return names and descriptions", function()
  local doc = comments.parse({
    "---@param f fun(x: integer): string the converter",
    "---@param t {a: string, b?: integer} options",
    "---@param ... any the rest",
    "---@return string? contents",
    "---@return string? err",
    "---@return string? code a stable error code (see the conventions)",
    "---@return table<string, integer> # counts by name",
  })
  test.eq(doc.params.f, { type = "fun(x: integer): string", doc = "the converter", optional = false })
  test.eq(doc.params.t, { type = "{a: string, b?: integer}", doc = "options", optional = false })
  test.eq(doc.params["..."], { type = "any", doc = "the rest", optional = false })
  test.eq(doc.returns[3], { type = "string?", name = "code", doc = "a stable error code (see the conventions)" })
  test.eq(doc.returns[4], { type = "table<string, integer>", name = nil, doc = "counts by name" })
end)

test("@example files, flags and visibility", function()
  local doc = comments.parse({
    "--- Text.", "---@example examples/greet.lua", "---@async", "---@nodiscard", "---@private",
    "---@overload fun(x: integer): integer",
  })
  test.eq(doc.examples, { "examples/greet.lua" })
  test.eq({ doc.async, doc.nodiscard, doc.visibility }, { true, true, "private" })
  test.eq(doc.overloads, { "fun(x: integer): integer" })
end)

test("the summary is the first sentence", function()
  test.eq(comments.summary("Reads a whole file. Then more."), "Reads a whole file.")
  test.eq(comments.summary("Whether `p` is a file (e.g. a link to one).\n\nMore."),
    "Whether `p` is a file (e.g. a link to one).")
  test.eq(comments.summary("No full stop\nhere"), "No full stop here")
  test.eq(comments.summary("```lua\nx()\n```"), "")
  test.eq(comments.summary(""), "")
end)
