-- luna doc's HTML (luna.cmd.doc.html): Markdown of doc comments as the
-- site's HTML: intra-doc links resolved, headings with anchors, Lua
-- highlighted, raw HTML and dangerous links never passed through.
local test = require("@std.test")
local html = require("luna.cmd.doc.html")

local function resolve(name)
  local known = { ["greet.hello"] = "greet.html#greet.hello", User = "User.html" }
  return known[name]
end

test("paragraphs, emphasis, inline code, lists", function()
  test.eq(html.render("Some *text* and `code`.\n\n- a\n- **b**\n"),
    "<p>Some <em>text</em> and <code>code</code>.</p>\n<ul>\n<li>a</li>\n<li><strong>b</strong></li>\n</ul>\n")
end)

test("intra-doc links: [`name`] and [text](name), resolved or left as code", function()
  test.eq(html.render("See [`greet.hello`] and [`nope`].", { resolve = resolve }),
    '<p>See <a href="greet.html#greet.hello"><code>greet.hello</code></a> and <code>nope</code>.</p>\n')
  test.eq(html.render("A [user](User).", { resolve = resolve }), '<p>A <a href="User.html">user</a>.</p>\n')
  test.eq(html.render("[x](https://example.com/a?b=1&c=2)"),
    '<p><a href="https://example.com/a?b=1&amp;c=2">x</a></p>\n')
end)

test("Lua blocks are highlighted; other languages are escaped as they are", function()
  local out = html.render('```lua\nlocal x = "a" -- c\n```\n')
  test.ok(out:find('<pre class="code lua"><code>', 1, true), out)
  test.ok(out:find('<span class="tk-keyword">local</span>', 1, true), out)
  test.ok(out:find('<span class="tk-string">&quot;a&quot;</span>', 1, true), out)
  test.ok(out:find('<span class="tk-comment">-- c</span>', 1, true), out)
  test.eq(html.render("```text\necho <b>\n```\n"), '<pre class="code text"><code>echo &lt;b&gt;\n</code></pre>\n')
end)

test("headings get anchors, shifted by a level", function()
  test.eq(html.render("# Examples\n\n## Two words\n", { heading = 2 }),
    '<h3 id="examples">Examples</h3>\n<h4 id="two-words">Two words</h4>\n')
end)

test("raw HTML is escaped and dangerous links are dropped", function()
  test.eq(html.render("<script>alert(1)</script>\n"), "<p>&lt;script&gt;alert(1)&lt;/script&gt;</p>\n")
  test.eq(html.render("[x](javascript:alert(1))"), "<p>x</p>\n")
end)

test("summary text: inline Markdown only, no paragraph", function()
  test.eq(html.inline("Reads a *whole* file."), "Reads a <em>whole</em> file.")
end)

test("lines of highlighted Lua: a long comment is split at its line breaks", function()
  test.eq(html.lua_lines("local x\n--[[a\nb]]\nreturn x"), {
    '<span class="tk-keyword">local</span> x',
    '<span class="tk-comment">--[[a</span>',
    '<span class="tk-comment">b]]</span>',
    '<span class="tk-keyword">return</span> x',
  })
end)

test("a Lua block's hidden lines (`# `) are not shown", function()
  test.eq(html.render("```lua\n# local x = 1\nx\n```\n"), '<pre class="code lua"><code>x\n</code></pre>\n')
end)

test("a signature: its parameters' and returns' types are types, a named return's name is not", function()
  local out = html.signature('function m.f(name: string, lang?: "en"|"es")\n  -> greeting: string')
  test.ok(out:find('name: <span class="tk-type">string</span>', 1, true), out)
  test.ok(out:find('<span class="tk-string">&quot;en&quot;</span>', 1, true), out)
  test.ok(out:find('-&gt;</span> greeting: <span class="tk-type">string</span>', 1, true), out)
  test.ok(html.signature("function m.g()\n  -> std.fs.file"):find('<span class="tk-type">std.fs.file</span>', 1, true))
end)

test("---@ annotations show their tag, and the name and type after it", function()
  test.eq(html.lua('---@param lang? "en"|"es" the language'), '<span class="tk-comment">---</span>'
    .. '<span class="tk-doctag">@param</span> <span class="tk-docname">lang?</span> '
    .. '<span class="tk-type">&quot;en&quot;|&quot;es&quot;</span><span class="tk-comment"> the language</span>')
  test.eq(html.lua("---@return string greeting"), '<span class="tk-comment">---</span>'
    .. '<span class="tk-doctag">@return</span> <span class="tk-type">string</span>'
    .. '<span class="tk-comment"> greeting</span>')
  test.eq(html.lua("---@since 1.2.0"),
    '<span class="tk-comment">---</span><span class="tk-doctag">@since</span><span class="tk-comment"> 1.2.0</span>')
  test.eq(html.lua("--- Greets."), '<span class="tk-comment">--- Greets.</span>')
end)

test("a link's scheme is read as a browser reads it: no space or control character hides javascript:", function()
  for _, href in ipairs({ "javascript:alert(1)", "java\tscript:alert(1)", "java\nscript:x", "\1javascript:x",
    " JavaScript:x", "data:text/html,x", "vbscript:x" }) do
    test.ok(not html.safe_href(href), href)
  end
  for _, href in ipairs({ "https://example.com", "mailto:a@b.c", "file:///tmp/site/x.html", "greet.html#a", "#x",
    "../x.html", "x/y.html" }) do
    test.ok(html.safe_href(href), href)
  end
  test.eq(html.render("[a](java&#9;script:alert(1))"), "<p>a</p>\n")
  test.eq(html.render("See [`x`].", { resolve = function() return "javascript:alert(1)" end }),
    "<p>See <code>x</code>.</p>\n")
end)

test("an unlabeled block keeps its # lines; only a Lua block hides them", function()
  test.ok(html.render("```\n# install\nmake\n```\n"):find("</span> install", 1, true))
  test.ok(not html.render("```lua\n# local x = 1\nx\n```\n"):find("local x", 1, true))
end)

test("a name breaks only after its separators, never at an underscore", function()
  test.eq(html.breakable("std.archive.extract_options"), "std.<wbr>archive.<wbr>extract_options")
  test.eq(html.breakable("a<b"), "a&lt;b")
end)

test("a heading's anchor keeps the letters outside ASCII", function()
  test.eq(html.slug("Introducción rápida"), "introducción-rápida")
  test.eq(html.slug("Set the [doc] table!"), "set-the-doc-table")
end)
