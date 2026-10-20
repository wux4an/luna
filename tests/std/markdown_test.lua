-- @std.markdown (docs/specs/std-markdown.md): the syntax tree, the HTML
-- renderer, safe defaults, heading ids, front matter, and every example
-- of the CommonMark specification and of md4c's extension files
-- (fetched into build/testdata/ through scripts/deps.lock; tests run from
-- the repository root).
local fs = require("@std.fs")
local html = require("@std.html")
local markdown = require("@std.markdown")
local test = require("@std.test")

local EXAMPLES = "build/testdata/md4c"

test.describe("the tree", function()
    test("blocks, spans and text", function()
        test.eq(markdown.parse("Some *text* &amp; `co&de`"), {type = "document",
            {type = "paragraph", {type = "text", text = "Some "},
                {type = "emphasis", {type = "text", text = "text"}}, {type = "text", text = " & "},
                {type = "code", text = "co&de"}}})
        local tree = markdown.parse("# T\n\n> q\n\n1. a\n2. b\n\n---\n\n```lua x\ncode\n```\n")
        test.eq(tree[1], {type = "heading", level = 1, {type = "text", text = "T"}})
        test.eq(tree[2], {type = "blockquote", {type = "paragraph", {type = "text", text = "q"}}})
        test.eq(tree[3], {type = "list", ordered = true, tight = true, start = 1, delimiter = ".",
            {type = "item", {type = "text", text = "a"}}, {type = "item", {type = "text", text = "b"}}})
        test.eq(tree[4], {type = "thematic_break"})
        test.eq(tree[5], {type = "code_block", fenced = true, info = "lua x", lang = "lua", text = "code\n"})
    end)

    test("links, images, breaks, GFM nodes", function()
        local p = markdown.parse('[a](/u "t") ![i](/p.png)\\\nx\ny ~~d~~')[1]
        test.eq(p[1], {type = "link", href = "/u", title = "t", {type = "text", text = "a"}})
        test.eq(p[3], {type = "image", src = "/p.png", {type = "text", text = "i"}})
        test.eq({p[4].type, p[6].type, p[8].type}, {"hardbreak", "softbreak", "strikethrough"})
        local items = markdown.parse("- [x] a\n- [ ] b\n")[1]
        test.eq({items[1].task, items[1].checked, items[2].checked}, {true, true, false})
        local cell = markdown.parse("| a |\n|:-:|\n| 1 |\n")[1][1][1][1]
        test.eq({cell.type, cell.header, cell.align}, {"table_cell", true, "center"})
        test.eq(markdown.parse("www.x.org")[1][1].autolink, true)
        test.eq(markdown.parse("www.x.org", {gfm = false})[1][1].type, "text")
    end)
end)

test.describe("rendering", function()
    test("HTML as md4c writes it", function()
        test.eq(markdown.to_html("# Hi *there*\n\nA [link](/a?b=1&c=d \"T\") and `x<y`.\n"),
            '<h1>Hi <em>there</em></h1>\n<p>A <a href="/a?b=1&amp;c=d" title="T">link</a> and <code>x&lt;y</code>.</p>\n')
        test.eq(markdown.to_html("| a | b |\n|:-|-:|\n| 1 | 2 |\n"), table.concat({"<table>", "<thead>", "<tr>",
            '<th align="left">a</th>', '<th align="right">b</th>', "</tr>", "</thead>", "<tbody>", "<tr>",
            '<td align="left">1</td>', '<td align="right">2</td>', "</tr>", "</tbody>", "</table>", ""}, "\n"))
        test.eq(markdown.to_html("- [x] done\n"),
            '<ul>\n<li class="task-list-item"><input type="checkbox" class="task-list-item-checkbox" disabled checked>done</li>\n</ul>\n')
        test.eq(markdown.to_html("a\nb", {hard_breaks = true}), "<p>a<br>\nb</p>\n")
    end)

    test("safe by default: raw HTML escaped, dangerous links dropped", function()
        test.eq(markdown.to_html("<script>alert(1)</script>\n\nx <b>y</b>\n"),
            "<p>&lt;script&gt;alert(1)&lt;/script&gt;</p>\n<p>x &lt;b&gt;y&lt;/b&gt;</p>\n")
        test.eq(markdown.to_html("[a](javascript:alert(1)) [b](JavaScript:x) [c](vbscript:x) [d](data:text/html,x)"),
            '<p><a href="">a</a> <a href="">b</a> <a href="">c</a> <a href="">d</a></p>\n')
        test.eq(markdown.to_html("![a](data:image/png;base64,AA==) [b](https://x.org)"),
            '<p><img src="data:image/png;base64,AA==" alt="a"> <a href="https://x.org">b</a></p>\n')
        test.eq(markdown.to_html("<b>x</b> [a](javascript:x)\n", {html = true}),
            '<p><b>x</b> <a href="javascript:x">a</a></p>\n')
    end)

    test("heading ids, unique in the document", function()
        test.eq(markdown.to_html("# Intro\n## Intro\n# Sobre *Luna*!\n#\n", {heading_ids = true}),
            '<h1 id="intro">Intro</h1>\n<h2 id="intro-1">Intro</h2>\n<h1 id="sobre-luna">Sobre <em>Luna</em>!</h1>\n<h1 id="section"></h1>\n')
    end)

    test("render a changed tree", function()
        local tree = markdown.parse("Hello *world*")
        tree[1][2][1].text = "moon"
        table.insert(tree, 1, {type = "heading", level = 2, {type = "text", text = "Title"}})
        test.eq(markdown.render(tree), "<h2>Title</h2>\n<p>Hello <em>moon</em></p>\n")
        test.raises(function() markdown.render({type = "document", {type = "nope"}}) end, 'unknown node type "nope"')
        test.raises(function() markdown.render("x") end, "node expected")
    end)

    test("deep nesting does not overflow", function()
        local html = markdown.to_html(("> "):rep(5000) .. "deep\n")
        test.eq(select(2, html:gsub("<blockquote>", "")), 5000)
    end)

    test("parsing never fails, however deep: quotes, lists, emphasis, images", function()
        for _, source in ipairs({
            ("> "):rep(20000) .. "x\n",
            ("- "):rep(20000) .. "x\n",
            ("*"):rep(100000) .. "x" .. ("*"):rep(100000) .. "\n",
            ("!["):rep(10000) .. "x" .. ("](u)"):rep(10000) .. "\n",
        }) do
            local tree = markdown.parse(source)
            test.eq(tree.type, "document")
            assert(markdown.to_html(source))
        end
        test.eq(select(2, markdown.to_html(("> "):rep(20000) .. "x\n"):gsub("<blockquote>", "")), 20000)
    end)
end)

test.describe("front matter", function()
    test("YAML and TOML", function()
        local meta, body, format = markdown.frontmatter("---\ntitle: Hi\ntags: [a, b]\n---\n# Body\n")
        test.eq({meta.title, meta.tags[2], body, format}, {"Hi", "b", "# Body\n", "yaml"})
        meta, body, format = markdown.frontmatter("+++\ntitle = 'T'\n+++\nbody")
        test.eq({meta.title, body, format}, {"T", "body", "toml"})
        meta, body = markdown.frontmatter("---\n---\nx")
        test.eq({meta, body}, {{}, "x"})
    end)

    test("absent or malformed", function()
        test.eq({markdown.frontmatter("# no front matter\n")}, {nil, "# no front matter\n"})
        test.eq({markdown.frontmatter("---\nnot closed\n")}, {nil, "---\nnot closed\n"})
        test.eq({markdown.frontmatter("----\nx\n----\n")}, {nil, "----\nx\n----\n"})
        local meta, err, code = markdown.frontmatter("---\n[a\n---\n")
        test.eq({meta, code}, {nil, "invalid"})
        test.ok(err:find("^markdown.frontmatter: yaml.decode"), err)
        test.eq(select(3, markdown.frontmatter("---\njust text\n---\n")), "invalid")
    end)

    test("arguments and the alias", function()
        test.raises(function() markdown.to_html(1) end, "string expected")
        test.ok(require("std.markdown") == markdown)
    end)
end)

-- The examples of a spec file: {markdown, html, flags, line}, with → as a tab.
local function examples(text)
    local list, fence = {}, ("`"):rep(32)
    local current, part
    local n = 0
    for line in (text .. "\n"):gmatch("(.-)\n") do
        n = n + 1
        if line == fence .. " example" then
            current, part = {markdown = {}, html = {}, flags = {}, line = n}, "markdown"
        elseif current and line == fence then
            current.markdown = table.concat(current.markdown, "\n"):gsub("→", "\t")
            current.html = table.concat(current.html, "\n"):gsub("→", "\t")
            list[#list + 1] = current
            current = nil
        elseif current and line == "." and part ~= "flags" then
            part = part == "markdown" and "html" or "flags"
        elseif current then
            table.insert(current[part], line)
        end
    end
    for _, e in ipairs(list) do
        if #e.markdown > 0 then e.markdown = e.markdown .. "\n" end
        if #e.html > 0 then e.html = e.html .. "\n" end
    end
    return list
end

-- The HTML normalization of the CommonMark test runner (md4c's
-- test/normalize.py, rule for rule): whitespace collapsed outside <pre>
-- and removed around block tags, attributes sorted, self-closing tags
-- opened, character references as characters except & < > ".
local BLOCK = {}
for tag in ([[article header aside hgroup blockquote hr iframe body li map button object canvas ol caption
    output col p colgroup pre dd progress div section dl table td dt tbody embed textarea fieldset tfoot
    figcaption th figure thead footer tr form ul h1 h2 h3 h4 h5 h6 video script style]]):gmatch("%S+") do
    BLOCK[tag] = true
end
local SPECIAL = {["<"] = "&lt;", [">"] = "&gt;", ["&"] = "&amp;", ['"'] = "&quot;"}
local ATTR_ESCAPE = {["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["'"] = "&#x27;"}

local function normalize(source)
    local out, last, last_tag, in_pre = "", "starttag", "", false
    local function data(text)
        local after_tag = last == "endtag" or last == "starttag"
        if after_tag and last_tag == "br" then text = text:gsub("^\n+", "") end
        if not in_pre then text = text:gsub("%s+", " ") end
        if after_tag and BLOCK[last_tag] and not in_pre then
            text = last == "starttag" and text:gsub("^%s+", "") or text:gsub("^%s+", ""):gsub("%s+$", "")
        end
        out = out .. text
        last = "data"
    end
    local function reference(ref)
        local char = html.unescape(ref)
        out = out .. (char == ref and ref or (SPECIAL[char] or char))
        last = "ref"
    end
    local function start(tag, attrs, closed)
        if tag == "pre" then in_pre = true end
        if BLOCK[tag] then out = out:gsub("%s+$", "") end
        table.sort(attrs, function(a, b) return a[1] < b[1] end)
        local parts = {"<" .. tag}
        for _, a in ipairs(attrs) do
            parts[#parts + 1] = a[2] and (' %s="%s"'):format(a[1], html.unescape(a[2]):gsub("[&<>\"']", ATTR_ESCAPE))
                or " " .. a[1]
        end
        out = out .. table.concat(parts) .. ">"
        last_tag, last = tag, closed and "endtag" or "starttag"
    end
    local function finish(tag)
        if tag == "pre" then in_pre = false elseif BLOCK[tag] then out = out:gsub("%s+$", "") end
        out = out .. "</" .. tag .. ">"
        last_tag, last = tag, "endtag"
    end
    local i, n = 1, #source
    while i <= n do
        if source:sub(i, i + 8) == "<![CDATA[" then
            local e = select(2, source:find("]]>", i, true)) or n
            out = out .. source:sub(i, e)
            i = e + 1
        elseif source:match("^<[%a/!?]", i) and source:find(">", i, true)
            and (source:match("^<[!?/]", i) or source:match("^<[^%s/>]+.->", i)) then
            local e = source:find(">", i, true)
            local tag = source:sub(i, e)
            if tag:sub(1, 4) == "<!--" then
                e = select(2, source:find("-->", i + 4, true)) or n
                out, last = out .. source:sub(i, e), "comment"
            elseif tag:sub(2, 2) == "!" or tag:sub(2, 2) == "?" then
                out, last = out .. tag, "decl"
            elseif tag:sub(2, 2) == "/" then
                finish(tag:match("^</%s*([^%s>]+)"):lower())
            else
                local name, rest = tag:match("^<([^%s/>]+)(.-)>$")
                local closed = rest:sub(-1) == "/"
                if closed then rest = rest:sub(1, -2) end
                local attrs = {}
                for k, v in rest:gmatch('([^%s=]+)%s*=%s*"([^"]*)"') do attrs[#attrs + 1] = {k:lower(), v} end
                for k, v in rest:gmatch("([^%s=]+)%s*=%s*'([^']*)'") do attrs[#attrs + 1] = {k:lower(), v} end
                local bare = rest:gsub('[^%s=]+%s*=%s*"[^"]*"', ""):gsub("[^%s=]+%s*=%s*'[^']*'", "")
                for k, v in bare:gmatch("([^%s=]+)%s*=%s*([^%s]+)") do attrs[#attrs + 1] = {k:lower(), v} end
                for k in bare:gsub("[^%s=]+%s*=%s*[^%s]+", ""):gmatch("[^%s]+") do attrs[#attrs + 1] = {k:lower()} end
                start(name:lower(), attrs, closed)
            end
            i = e + 1
        else
            local e = (source:find("<", i + 1, true) or n + 1) - 1
            local text = source:sub(i, e)
            local pos = 1
            while true do
                local a, b = text:find("&#?%w+;", pos)
                if not a then break end
                if a > pos then data(text:sub(pos, a - 1)) end
                reference(text:sub(a, b))
                pos = b + 1
            end
            if pos <= #text then data(text:sub(pos)) end
            i = e + 1
        end
    end
    return out
end

local GFM_FLAGS = {["--ftables"] = true, ["--fstrikethrough"] = true, ["--ftasklists"] = true,
    ["--fpermissive-url-autolinks"] = true, ["--fpermissive-www-autolinks"] = true,
    ["--fpermissive-email-autolinks"] = true}

local FILES = {"spec.txt", "spec-tables.txt", "spec-strikethrough.txt", "spec-tasklists.txt",
    "spec-permissive-autolinks.txt", "spec-hard-soft-breaks.txt"}

test("the test's normalizer (the docstring of normalize.py)", function()
    test.eq(normalize("<p>a  \t b</p>"), "<p>a b</p>")
    test.eq(normalize("\n\t<p>\n\t\ta  b\t\t</p>\n\t"), "<p>a b</p>")
    test.eq(normalize("<i>a  b</i> "), "<i>a b</i> ")
    test.eq(normalize("<br />"), "<br>")
    test.eq(normalize('<a title="bar" HREF="foo">x</a>'), '<a href="foo" title="bar">x</a>')
    test.eq(normalize("&forall;&amp;&gt;&lt;&quot;"), "\226\136\128&amp;&gt;&lt;&quot;")
    test.eq(normalize("<pre>a  b\n</pre>"), "<pre>a  b\n</pre>")
    test.neq(normalize("<p>a</p>"), normalize("<p>b</p>"))
    test.neq(normalize("<p>a</p>"), normalize("<p><em>a</em></p>"))
    test.neq(normalize("<a href=\"x\">a</a>"), normalize("<a href=\"y\">a</a>"))
end)

test("the CommonMark specification and md4c's extension examples", function()
    local ran, failures = 0, {}
    for _, file in ipairs(FILES) do
        local source = assert(fs.read(EXAMPLES .. "/" .. file), "md4c examples missing: build with xmake, run from the root")
        for _, e in ipairs(examples(source)) do
            local opts = {html = true, gfm = false}
            for _, flag in ipairs(e.flags) do
                if GFM_FLAGS[flag] then opts.gfm = true end
                if flag == "--fhard-soft-breaks" then opts.hard_breaks = true end
            end
            ran = ran + 1
            local got = markdown.to_html(e.markdown, opts)
            if normalize(got) ~= normalize(e.html) then failures[#failures + 1] = ("%s:%d"):format(file, e.line) end
        end
    end
    test.ok(ran > 650, "examples: " .. ran)
    test.eq(failures, {})
end)
