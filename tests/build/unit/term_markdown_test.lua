-- luna's Markdown for the terminal (luna.cmd.lib.markdown) and its Lua
-- highlighter (luna.cmd.lib.highlight), used by `luna --explain`.
local test = require("@std.test")
local highlight = require("luna.cmd.lib.highlight")
local md = require("luna.cmd.lib.markdown")

local function join(tokens)
  local parts = {}
  for _, token in ipairs(tokens) do parts[#parts + 1] = token[2] end
  return table.concat(parts)
end

test("highlight: each kind of token", function()
  local tokens = highlight.tokens('local s = "a\\"b" -- note\nprint(0x1F, 1.5e3, nil, self)')
  local kinds = {}
  for _, token in ipairs(tokens) do kinds[#kinds + 1] = token[1] .. "=" .. token[2] end
  test.eq(kinds, { "keyword=local", "normal= s ", "operator==", "normal= ", 'string="a\\"b"', "normal= ",
    "comment=-- note", "normal=\n", "function=print", "normal=(", "number=0x1F", "normal=, ", "number=1.5e3",
    "normal=, ", "literal=nil", "normal=, ", "keyword2=self", "normal=)" })
end)

test("highlight: long strings and comments with levels, keywords before a call", function()
  local tokens = highlight.tokens("--[==[ a ]] b ]==] x = [[s]] if(x) then end")
  test.eq(tokens[1], { "comment", "--[==[ a ]] b ]==]" })
  test.eq(tokens[5], { "string", "[[s]]" })
  test.eq(tokens[7], { "keyword", "if" })
end)

test("highlight: the tokens join to the input, whatever it is", function()
  for _, code in ipairs({ "", "\"unclosed", "[[unclosed", "--[[", "'a\\", "\0\1\255", "a.b:c(...)" }) do
    test.eq(join(highlight.tokens(code)), code)
  end
  math.randomseed(7)
  for _ = 1, 200 do
    local bytes = {}
    for i = 1, math.random(0, 64) do bytes[i] = string.char(math.random(0, 255)) end
    local code = table.concat(bytes)
    test.eq(join(highlight.tokens(code)), code)
  end
end)

test("render without colors keeps the layout: margin, wrap, lists, quotes, code, tables", function()
  local out = md.render(table.concat({
    "# Title", "", "## Part", "",
    "Some `code` and *more* words that wrap at the width given to the renderer.", "",
    "- one", "- two", "", "3. three", "", "> quoted", "",
    "```lua", "local x = 1", "```", "", "[luna](https://x.y)", "", "| a | bb |", "|---|---|", "| 1 | 2 |", "",
    "---", "",
  }, "\n"), { width = 40, depth = 0 })
  test.eq(out, table.concat({
    "   Title ", "", "  ## Part", "",
    "  Some code and more words that wrap at", "  the width given to the renderer.", "",
    "  • one", "  • two", "", "  3. three", "", "  │ quoted", "",
    "    lua", "    │ local x = 1", "", "  luna (https://x.y)", "",
    "  a │ bb", "  ──┼───", "  1 │ 2", "", "  " .. ("─"):rep(38), "",
  }, "\n"))
end)

test("render: a document never writes an escape sequence of its own", function()
  local out = md.render("x \27]0;title\7 \27[2J\n\n```lua\nprint('\27[31m')\n```\n", { depth = 256 })
  test.ok(not out:find("\27]", 1, true), out)
  test.ok(not out:find("\27[2J", 1, true), out)
  test.ok(not out:find("\27[31m'", 1, true), out)
  test.ok(out:find("^[]0;title^G", 1, true), out)
end)

test("render with colors: styles and highlighted Lua", function()
  local out = md.render("`a` **b**\n\n```lua\nlocal x\n```\n", { depth = 16 })
  test.ok(out:find("\27[36ma\27[0m", 1, true), out)
  test.ok(out:find("\27[1mb\27[0m", 1, true), out)
  test.ok(out:find("\27[1;35mlocal\27[0m", 1, true), out)
end)

-- The adversarial review's cases (2026-10-19): bytes that are not UTF-8,
-- C1 controls, deep nesting, lines wider than the width, long code.
local tty = require("@std.tty")

local function widest(out)
  local most = 0
  for line in out:gmatch("[^\n]*") do most = math.max(most, tty.width(tty.strip(line)) or #line) end
  return most
end

test("render: bytes that are not UTF-8 and C1 controls show as text", function()
  for _, depth in ipairs({ 0, 256 }) do
    local out = md.render("caf\233 \255\254 a\155[2Jb x\194\155[2J `\194\155[1m` [l](http://a/\194\155x)\n\n"
      .. "```\n\194\155[31mX\n```\n\n| \194\155 | b |\n|---|---|\n| 1 | 2 |\n", { depth = depth, width = 60 })
    test.ok(not out:find("\194[\128-\159]") and not out:find("[\128-\159]", 1) or not out:find("\155", 1, true), out)
    test.ok(not out:find("\155[", 1, true), out)
    test.ok(out:find("<U+009B>[2J", 1, true) and out:find("\\xE9", 1, true), out)
  end
end)

test("render: however deep a document nests, it is drawn (deep parts as their text)", function()
  for _, source in ipairs({ ("> "):rep(20000) .. "x\n", ("- "):rep(20000) .. "x\n",
    ("*"):rep(100000) .. "x" .. ("*"):rep(100000) .. "\n" }) do
    local out = md.render(source, { width = 40, depth = 256 })
    test.ok(out:find("x", 1, true) and widest(out) <= 40, source:sub(1, 10))
  end
end)

test("render: every line fits the width (but code and words longer than it)", function()
  local cases = {
    "# " .. ("lorem ipsum dolor sit amet "):rep(10),
    "> # " .. ("lorem ipsum "):rep(20),
    "| a | b |\n|---|---|\n| " .. ("word "):rep(40) .. " | c |\n",
    ("> "):rep(40) .. "deep text here",
    "`%d %i %o %u %x %X %e %E %f %g %G %q %s %%`",
    "---",
  }
  for _, width in ipairs({ 24, 40 }) do
    for _, source in ipairs(cases) do
      test.ok(widest(md.render(source, { width = width, depth = 256 })) <= width, source)
    end
  end
  test.ok(widest(md.render("text here", { width = 40, margin = 50 })) <= 40)
end)

test("highlight: time grows linearly with the code", function()
  -- Best of several runs (a loaded machine only ever adds time), sizes 32 times apart: linear
  -- work gives a ratio near 32, quadratic work near 1024. The limit (160) sits far from both.
  local function time(n)
    local source, best = ("x, @ "):rep(n), math.huge
    for _ = 1, 5 do
      local clock = os.clock()
      highlight.tokens(source)
      best = math.min(best, os.clock() - clock)
    end
    return best
  end
  local small, large = time(1000), time(32000)
  test.ok(large < math.max(small, 0.0005) * 160, ("%.4f s, then %.4f s for 32 times as much"):format(small, large))
end)

test("render: tabs become spaces, an autolink prints its URL once", function()
  test.eq(md.render("`a\tb`", { depth = 0 }), "  a b\n")
  test.eq(md.render("<http://x.y>", { depth = 0 }), "  http://x.y\n")
end)
