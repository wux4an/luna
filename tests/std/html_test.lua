-- @std.html (docs/specs/std-html.md): escaping, references, HTML5 parsing,
-- selectors, changes, node lifetimes, and html5lib's tree-construction
-- tests (fetched into build/testdata/ through scripts/deps.lock; tests run
-- from the repository root).
local fs = require("@std.fs")
local html = require("@std.html")
local test = require("@std.test")

local HTML5LIB = "build/testdata/html5lib-tests/tree-construction"

local PAGE = [[<!DOCTYPE html>
<html><head><title>Menu</title></head>
<body>
<article id="main" class="post featured">
  <h1>Teas</h1>
  <ul>
    <li><a href="/green">Green</a></li>
    <li class="sold-out"><a href="/black">Black</a></li>
    <li><a>No link</a></li>
  </ul>
  <p>Fresh <b>every</b> day</p>
</article>
<div id="ads">buy</div>
</body></html>]]

test.describe("escape and unescape", function()
    test("escape", function()
        test.eq(html.escape([[<a href="x">Tom & 'Jerry'</a>]]),
            "&lt;a href=&quot;x&quot;&gt;Tom &amp; &#39;Jerry&#39;&lt;/a&gt;")
        test.eq(html.escape("plain"), "plain")
    end)

    test("unescape: named, numeric, legacy, invalid", function()
        test.eq(html.unescape("caf&eacute; &#x1F319; &amp; &#233; &lt;b&gt;"), "café 🌙 & é <b>")
        test.eq(html.unescape("&amp &copy 1"), "& © 1", "legacy names without ';'")
        test.eq(html.unescape("&notit; &notin;"), "¬it; ∉")
        test.eq(html.unescape("&#0; &#x110000; &#128;"), "\239\191\189 \239\191\189 \226\130\172",
            "NUL and out-of-range are U+FFFD; 128 maps to €")
        test.eq(html.unescape("&unknown; & a"), "&unknown; & a")
        test.eq(html.unescape("\nline"), "\nline", "a leading newline is kept")
        test.eq(html.unescape("<b>x</b>"), "<b>x</b>", "markup stays text")
    end)
end)

test.describe("parsing and reading", function()
    test("the document, implied elements, types", function()
        local doc = html.parse("<p>One<p>Two")
        test.eq(doc.type, "document")
        test.eq(doc:html(), "<html><head></head><body><p>One</p><p>Two</p></body></html>")
        local body = doc:select_one("body")
        test.eq({body.type, body.tag, body.namespace}, {"element", "body", "html"})
        test.eq(#body:children(), 2)
        local first = body:children()[1]
        test.eq(first:children()[1].type, "text")
        test.eq(tostring(first), "<p>One</p>")
    end)

    test("navigation, attributes, text", function()
        local doc = html.parse(PAGE)
        local article = doc:select_one("#main")
        test.eq(article:attr("class"), "post featured")
        test.eq(article:attr("missing"), nil)
        test.eq(article:attrs(), {id = "main", class = "post featured"})
        test.eq(doc:select_one("p"):text(), "Fresh every day")
        test.eq(doc:select_one("p"):inner_html(), "Fresh <b>every</b> day")
        test.ok(doc:select_one("h1"):parent() == article, "the same node is the same userdata")
        test.eq(doc:select_one("h1"):next().type, "text")
        test.eq(doc:select_one("ul"):previous():previous().tag, "h1")
        test.eq(doc:children()[1]:doctype(), {name = "html", public_id = "", system_id = ""})
        test.eq(doc:select_one("title"):text(), "Menu")
        test.eq(html.parse(""):html(), "<html><head></head><body></body></html>")
    end)

    test("CSS selectors", function()
        local doc = html.parse(PAGE)
        local links = {}
        for _, a in ipairs(doc:select("article a[href]")) do links[#links + 1] = a:attr("href") end
        test.eq(links, {"/green", "/black"})
        test.eq(#doc:select("li"), 3)
        test.eq(doc:select_one("li.sold-out a"):text(), "Black")
        test.eq(#doc:select("li:not(.sold-out)"), 2)
        test.eq(doc:select_one("article:has(h1) > h1"):text(), "Teas")
        test.eq(#doc:select("li:nth-child(2)"), 1)
        test.eq(#doc:select("li, li.sold-out"), 3, "no duplicates")
        local ul = doc:select_one("ul")
        test.eq(#ul:select("ul"), 0, "descendants only")
        test.eq(doc:select_one("table"), nil)
        test.raises(function() doc:select("li[") end, "invalid selector")
    end)

    test("fragments", function()
        local nodes = html.fragment("<li>a</li><li>b</li>text")
        test.eq(#nodes, 3)
        test.eq({nodes[1].tag, nodes[3].type, nodes[1]:parent()}, {"li", "text", nil})
        local rows = html.fragment("<tr><td>1</td></tr>", "tbody")
        test.eq(rows[1].tag, "tr")
        test.eq(html.fragment("<tr><td>1</td></tr>")[1].type, "text", "a <tr> outside a table is dropped")
    end)
end)

test.describe("changes", function()
    test("attributes and text", function()
        local doc = html.parse(PAGE)
        local h1 = doc:select_one("h1")
        h1:set_attr("data-x", 1):set_attr("class", "big"):set_text("New <title>")
        test.eq(tostring(h1), '<h1 data-x="1" class="big">New &lt;title&gt;</h1>')
        h1:remove_attr("data-x")
        test.eq(h1:attrs(), {class = "big"})
    end)

    test("inner HTML, insertions, removal, replacement", function()
        local doc = html.parse("<ul><li>1</li></ul><div id=ads>x</div>")
        local ul = doc:select_one("ul")
        ul:append("<li>2</li><li>3</li>"):prepend("<li>0</li>")
        test.eq(ul:inner_html(), "<li>0</li><li>1</li><li>2</li><li>3</li>")
        local one = ul:select("li")[2]
        one:before("<li>0.5</li>"):after("<li>1.5</li>")
        test.eq(ul:inner_html(), "<li>0</li><li>0.5</li><li>1</li><li>1.5</li><li>2</li><li>3</li>")
        doc:select_one("#ads"):remove()
        test.eq(doc:select_one("#ads"), nil)
        ul:select_one("li"):replace("<li>zero</li>")
        test.eq(ul:select_one("li"):text(), "zero")
        ul:set_inner_html("<li>only</li>")
        test.eq(ul:inner_html(), "<li>only</li>")
    end)

    test("moving nodes; errors", function()
        local doc = html.parse("<ul><li>a</li><li>b</li></ul><ol></ol>")
        local a = doc:select_one("li")
        doc:select_one("ol"):append(a)
        test.eq(doc:select_one("ol"):inner_html(), "<li>a</li>")
        test.eq(#doc:select("ul li"), 1)
        local removed = doc:select_one("ul li"):remove()
        doc:select_one("ol"):prepend(removed)
        test.eq(doc:select_one("ol"):inner_html(), "<li>b</li><li>a</li>")
        local other = html.parse("<p>x</p>")
        test.raises(function() doc:select_one("ol"):append(other:select_one("p")) end, "another document")
        test.raises(function() doc:select_one("ol"):append(doc:select_one("body")) end, "itself")
        test.raises(function() doc:select_one("ol"):append(1) end, "HTML text or a node")
    end)
end)

test.describe("lifetimes", function()
    test("nodes keep their document alive; detached nodes stay valid", function()
        local p
        do
            local doc = html.parse("<div><p>kept</p></div>")
            p = doc:select_one("p")
            doc:select_one("div"):set_inner_html("<span>new</span>") -- p is detached, not destroyed
        end
        collectgarbage()
        collectgarbage()
        test.eq(p:text(), "kept")
        test.eq(p:parent(), nil)
        local nodes = {}
        for i = 1, 200 do
            local doc = html.parse(("<p>%d</p>"):format(i))
            nodes[i] = doc:select_one("p")
        end
        collectgarbage()
        test.eq(nodes[200]:text(), "200")
    end)
end)

-- The attributes a foreign element gets in a namespace (HTML5's "adjust
-- foreign attributes"); html5lib shows them as "prefix name".
local NAMESPACED = {}
for name in ([[xlink:actuate xlink:arcrole xlink:href xlink:role xlink:show xlink:title xlink:type
    xml:lang xml:space xmlns:xlink]]):gmatch("%S+") do NAMESPACED[name] = true end

-- html5lib's tree format: "| " + two spaces per level.
local function dump(node, depth, out)
    for _, child in ipairs(node:children()) do
        local pad = "| " .. ("  "):rep(depth)
        if child.type == "element" then
            local name = child.tag
            if child.namespace == "svg" or child.namespace == "math" then name = child.namespace .. " " .. name end
            out[#out + 1] = pad .. "<" .. name .. ">"
            local foreign = child.namespace ~= "html"
            local attrs, shown = child:attrs(), {}
            for k, v in pairs(attrs) do
                local name = k
                if foreign and NAMESPACED[k] then name = k:gsub(":", " ") end
                shown[#shown + 1] = {name, v}
            end
            table.sort(shown, function(a, b) return a[1] < b[1] end)
            for _, a in ipairs(shown) do
                out[#out + 1] = pad .. "  " .. a[1] .. '="' .. a[2] .. '"'
            end
            dump(child, depth + 1, out)
        elseif child.type == "text" then
            out[#out + 1] = pad .. '"' .. child:text() .. '"'
        elseif child.type == "comment" then
            out[#out + 1] = pad .. "<!-- " .. child:text() .. " -->"
        elseif child.type == "doctype" then
            local d = child:doctype()
            if d.public_id ~= "" or d.system_id ~= "" then
                out[#out + 1] = ('%s<!DOCTYPE %s "%s" "%s">'):format(pad, d.name, d.public_id, d.system_id)
            else
                out[#out + 1] = pad .. "<!DOCTYPE " .. d.name .. ">"
            end
        end
    end
    return out
end

-- The tests of a .dat file: {data, document, flags}.
local function cases(text)
    local list, current, section = {}, nil, nil
    for line in (text .. "\n"):gmatch("(.-)\n") do
        if line == "#data" then
            current = {data = {}, document = {}, flags = {}}
            list[#list + 1] = current
            section = "data"
        elseif line:match("^#") and current and (line == "#errors" or line == "#new-errors" or line == "#document"
            or line:match("^#document%-fragment") or line == "#script-on" or line == "#script-off") then
            section = line == "#document" and "document" or "other"
            current.flags[line:match("^#(%S+)")] = true
        elseif current and section == "data" then
            current.data[#current.data + 1] = line
        elseif current and section == "document" then
            current.document[#current.document + 1] = line
        end
    end
    for _, c in ipairs(list) do
        c.data = table.concat(c.data, "\n")
        while c.document[#c.document] == "" do c.document[#c.document] = nil end
        c.document = table.concat(c.document, "\n")
    end
    return list
end

-- Cases where lexbor 3.0.0 differs from the spec, by input.
local KNOWN = {
    -- A formatting tag whose element sits behind a marker (here <marquee>'s,
    -- left in the list when </table> pops it): the adoption agency finds no
    -- formatting element and must act as "any other end tag", which lexbor
    -- skips (lexbor/html/tree/insertion_mode/in_body.c, commented out).
    ["<nobr><table><marquee></table><nobr>"] = true,
}

test("html5lib tree-construction (documents without scripting, templates or fragments)", function()
    local files = assert(fs.list(HTML5LIB), "html5lib-tests missing: build with xmake, run from the root")
    local ran, failures = 0, {}
    for _, name in ipairs(files) do
        if name:match("%.dat$") then
            for _, c in ipairs(cases(assert(fs.read(HTML5LIB .. "/" .. name)))) do
                if not (c.flags["script-on"] or c.flags["document-fragment"] or c.data:find("<template", 1, true)
                    or KNOWN[c.data]) then
                    ran = ran + 1
                    local got = table.concat(dump(html.parse(c.data), 0, {}), "\n")
                    if got ~= c.document then failures[#failures + 1] = name .. ": " .. c.data end
                end
            end
        end
    end
    test.ok(ran > 1000, "cases run: " .. ran)
    test.eq(failures, {})
end)

test("the alias", function()
    test.ok(require("std.html") == html)
end)
