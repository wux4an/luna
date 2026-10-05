-- @std.xml (docs/specs/std-xml.md): trees, namespaces, whitespace,
-- streaming, queries, writing, hostile documents, and James Clark's XML
-- tests from the W3C suite (fetched into build/testdata/ through
-- scripts/deps.lock; tests run from the repository root).
local fs = require("@std.fs")
local test = require("@std.test")
local xml = require("@std.xml")

local XMLTEST = "build/testdata/xmltest"

local FEED = [[<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0">
  <channel>
    <title>Luna &amp; co</title>
    <item id="1"><title>One</title><link href="/1"/><tag>a</tag><tag>b</tag></item>
    <item id="2"><title>Two</title><link href="/2"/><!-- note --></item>
    <item><title>Three <b>bold</b></title></item>
  </channel>
</rss>]]

local function decode(text, opts)
    local root, err = xml.decode(text, opts)
    if not root then error(err, 2) end
    return root
end

test.describe("trees", function()
    test("elements, attributes, text, children", function()
        local rss = decode(FEED)
        test.eq({rss.tag, rss.attrs}, {"rss", {version = "2.0"}})
        local channel = rss:children()[1]
        test.eq(#channel:children("item"), 3)
        test.eq(channel:children("title")[1]:text(), "Luna & co")
        test.eq(channel:children("item")[3]:text(), "Three bold")
        test.eq(decode("<a>x<![CDATA[<y>]]>z&#65;&lt;</a>")[1], "x<y>zA<", "text runs are merged")
    end)

    test("whitespace and comments", function()
        test.eq(#decode("<a>\n  <b/>\n</a>"), 1)
        test.eq(decode("<a>\n  <b/>\n</a>", {whitespace = true})[1], "\n  ")
        local a = decode("<a><!-- one --><b/></a>", {comments = true})
        test.eq(a[1], {comment = " one "})
        test.eq(#decode("<a><!-- one --></a>"), 0)
    end)

    test("namespaces, as written or resolved", function()
        local text = '<feed xmlns="urn:atom" xmlns:m="urn:m"><m:x m:y="1" z="2"/></feed>'
        local plain = decode(text)
        test.eq({plain.tag, plain[1].tag, plain.attrs.xmlns}, {"feed", "m:x", "urn:atom"})
        local resolved = decode(text, {namespaces = true})
        test.eq({resolved.tag, resolved[1].tag, resolved.attrs}, {"{urn:atom}feed", "{urn:m}x", {}})
        test.eq(resolved[1].attrs, {["{urn:m}y"] = "1", z = "2"})
    end)

    test("encodings: UTF-16 with a BOM, ISO-8859-1", function()
        local utf16 = "\255\254" .. ("<a>é</a>"):gsub("[\128-\255][\128-\191]*", "\233"):gsub(".", "%0\0")
        test.eq(decode(utf16)[1], "é")
        test.eq(decode('<?xml version="1.0" encoding="ISO-8859-1"?><a>\233</a>')[1], "é")
    end)

    test("errors have line and column", function()
        test.eq({xml.decode("<a>\n<b></a>")}, {nil, "xml.decode: line 2, column 6: mismatched tag", "invalid"})
        test.eq(select(2, xml.decode("")), "xml.decode: line 1, column 1: no element found")
        test.eq(select(2, xml.decode("<a></a><b/>")), "xml.decode: line 1, column 8: junk after document element")
        test.eq(select(2, xml.decode("<a x='1' x='2'/>")), "xml.decode: line 1, column 10: duplicate attribute")
    end)
end)

test.describe("safety", function()
    test("billion laughs is rejected", function()
        local lines = {'<?xml version="1.0"?>', "<!DOCTYPE lolz [", '<!ENTITY lol "lol">'}
        for i = 1, 9 do
            local refs = ("&lol%s;"):format(i == 1 and "" or i - 1):rep(10)
            lines[#lines + 1] = ('<!ENTITY lol%d "%s">'):format(i, refs)
        end
        lines[#lines + 1] = "]><lolz>&lol9;</lolz>"
        local root, err, code = xml.decode(table.concat(lines, "\n"))
        test.eq({root, code}, {nil, "invalid"})
        test.ok(err:find("amplification", 1, true), err)
    end)

    test("external entities are never loaded", function()
        local secret = assert(fs.temp_file())
        assert(fs.write(secret, "SECRET"))
        local text = ('<!DOCTYPE a [<!ENTITY x SYSTEM "file://%s">]><a>&x;</a>'):format(secret)
        local root = xml.decode(text)
        test.ok(root == nil or not root:text():find("SECRET", 1, true), "the file was read")
        local doc = ('<!DOCTYPE a SYSTEM "file://%s"><a/>'):format(secret)
        test.eq(decode(doc).tag, "a", "an external DTD is ignored")
        fs.remove(secret)
    end)
end)

test.describe("streaming", function()
    test("handlers, in pieces of any size", function()
        local text = '<?pi data?><!DOCTYPE r><r a="1"><x>hello <!-- c --> world</x><y/></r>'
        for _, size in ipairs({1, 2, 7, #text}) do
            local log = {}
            local parser = xml.parser({
                start = function(tag, attrs) log[#log + 1] = "start " .. tag .. (attrs.a or "") end,
                finish = function(tag) log[#log + 1] = "finish " .. tag end,
                text = function(s) log[#log + 1] = "text " .. s end,
                comment = function(s) log[#log + 1] = "comment" .. s end,
                pi = function(target, data) log[#log + 1] = "pi " .. target .. " " .. data end,
                doctype = function(name) log[#log + 1] = "doctype " .. name end,
            })
            for i = 1, #text, size do assert(parser:feed(text:sub(i, i + size - 1))) end
            assert(parser:close())
            test.eq(log, {"pi pi data", "doctype r", "start r1", "start x", "text hello ", "comment c ",
                "text  world", "finish x", "start y", "finish y", "finish r"}, "pieces of " .. size)
        end
    end)

    test("errors stop the parser", function()
        local seen = {}
        local parser = xml.parser({start = function(tag) seen[#seen + 1] = tag end})
        local ok, err, code = parser:feed("<a><b></c>")
        test.eq({ok, code, seen}, {nil, "invalid", {"a", "b"}})
        test.eq(err, "xml.parser: line 1, column 9: mismatched tag")
        test.eq(select(2, parser:feed("<d/>")), err)
        test.eq(select(3, xml.parser({}):close()), "invalid", "an empty document is not well formed")
    end)

    test("a large document, fed in uneven pieces", function()
        local parts = {"<log>"}
        for i = 1, 20000 do parts[#parts + 1] = ('<e n="%d">line %d &amp; more</e>'):format(i, i) end
        parts[#parts + 1] = "</log>"
        local text = table.concat(parts)
        local count, sum = 0, 0
        local parser = xml.parser({start = function(tag, attrs)
            if tag == "e" then count, sum = count + 1, sum + tonumber(attrs.n) end
        end})
        local i, step = 1, 1
        while i <= #text do
            assert(parser:feed(text:sub(i, i + step - 1)))
            i, step = i + step, step % 4093 + 37
        end
        assert(parser:close())
        test.eq({count, sum}, {20000, 20000 * 20001 / 2})
    end)
end)

test.describe("queries", function()
    local rss = decode(FEED)

    test("children, descendants, *, .., predicates", function()
        test.eq(#xml.find_all(rss, "channel/item"), 3)
        test.eq(#xml.find_all(rss, "//item"), 3)
        test.eq(#xml.find_all(rss, "//title"), 4)
        test.eq(#xml.find_all(rss, "channel/*"), 4)
        test.eq(xml.find(rss, "channel/item[2]/title"):text(), "Two")
        test.eq(xml.find(rss, "//item[@id='1']/tag[2]"):text(), "b")
        test.eq(#xml.find_all(rss, "//item[@id]"), 2)
        test.eq(xml.find(rss, "//link/../title"):text(), "One")
        test.eq(xml.find(rss, "/rss/channel/title"):text(), "Luna & co")
        test.eq(xml.find(rss, "/feed"), nil)
        test.eq(xml.find(rss, "channel/item[4]"), nil)
        test.eq(#xml.find_all(rss, "//tag[1]"), 1, "positions count per context")
    end)

    test("attributes and text()", function()
        test.eq(xml.find_all(rss, "//link/@href"), {"/1", "/2"})
        test.eq(xml.find(rss, "//item[3]/title/text()"), "Three ")
        test.eq(xml.find_all(rss, "channel/item/title/text()"), {"One", "Two", "Three "})
    end)

    test("invalid paths raise", function()
        test.raises(function() xml.find(rss, "a[") end, "unclosed [")
        test.raises(function() xml.find(rss, "a[x=1]") end, "predicate [x=1]")
        test.raises(function() xml.find(rss, "a/") end, "ends with /")
        test.raises(function() xml.find("rss", "a") end, "element expected")
    end)
end)

test.describe("writing", function()
    test("escaping, sorted attributes, empty elements", function()
        test.eq(xml.encode({tag = "a", attrs = {z = "1", b = [[x"<&>'y]]}, "1 < 2 & 3", {tag = "br"}}),
            [[<a b="x&quot;&lt;&amp;&gt;&apos;y" z="1">1 &lt; 2 &amp; 3<br/></a>]])
        test.eq(xml.escape([[a < b & "c"]]), "a &lt; b &amp; &quot;c&quot;")
        test.eq(xml.encode({tag = "a", attrs = {t = "x\ny\tz"}}), '<a t="x&#10;y&#9;z"/>')
    end)

    test("pretty and the declaration; mixed content is kept", function()
        local svg = {tag = "svg", attrs = {width = "10"}, {tag = "rect", attrs = {x = "1"}},
            {tag = "text", "Hi ", {tag = "tspan", "you"}}, {comment = " end "}}
        test.eq(xml.encode(svg, {pretty = true, declaration = true}), table.concat({
            '<?xml version="1.0" encoding="UTF-8"?>',
            '<svg width="10">',
            '  <rect x="1"/>',
            "  <text>Hi <tspan>you</tspan></text>",
            "  <!-- end -->",
            "</svg>", ""}, "\n"))
    end)

    test("round trips", function()
        local rss = decode(FEED, {comments = true})
        test.eq(decode(xml.encode(rss), {comments = true}), rss)
        test.eq(decode(xml.encode(rss, {pretty = true}), {comments = true}), rss)
    end)

    test("invalid elements raise", function()
        test.raises(function() xml.encode({tag = "a b"}) end, "invalid element name")
        test.raises(function() xml.encode({tag = "a", attrs = {["1x"] = "v"}}) end, "invalid attribute name")
        test.raises(function() xml.encode({tag = "a", {comment = "x--y"}}) end, "cannot contain --")
        local a = {tag = "a"}
        a[1] = a
        test.raises(function() xml.encode(a) end, "a cycle")
        test.raises(function() xml.encode({tag = "a", 1}) end, "a child cannot be a number")
        test.raises(function() xml.encode("a") end, "element expected")
    end)

    test("the alias", function()
        test.ok(require("std.xml") == xml)
    end)
end)

-- James Clark's canonical form: what the parser reports, with &, <, >, ",
-- TAB, LF and CR escaped, attributes sorted, processing instructions kept,
-- comments and the doctype dropped.
local CANONICAL = {["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;",
    ["\t"] = "&#9;", ["\n"] = "&#10;", ["\r"] = "&#13;"}

local function canonical(text)
    local out = {}
    local function escape(s) return (s:gsub("[&<>\"\t\n\r]", CANONICAL)) end
    local parser = xml.parser({
        start = function(tag, attrs)
            local names = {}
            for name in pairs(attrs) do names[#names + 1] = name end
            table.sort(names)
            out[#out + 1] = "<" .. tag
            for _, name in ipairs(names) do out[#out + 1] = (' %s="%s"'):format(name, escape(attrs[name])) end
            out[#out + 1] = ">"
        end,
        finish = function(tag) out[#out + 1] = "</" .. tag .. ">" end,
        text = function(s) out[#out + 1] = escape(s) end,
        pi = function(target, data) out[#out + 1] = ("<?%s %s?>"):format(target, data) end,
    })
    local ok, err = parser:feed(text)
    if ok then ok, err = parser:close() end
    if not ok then return nil, err end
    return table.concat(out)
end

test("James Clark's XML tests (W3C suite): valid documents and their canonical form", function()
    local dir = XMLTEST .. "/valid/sa"
    local ran, failures = 0, {}
    for _, name in ipairs(assert(fs.list(dir), "xmltest missing: build with xmake, run from the root")) do
        if name:match("%.xml$") then
            ran = ran + 1
            local got, err = canonical(assert(fs.read(dir .. "/" .. name)))
            local expected = fs.read(dir .. "/out/" .. name)
            if got == nil then
                failures[#failures + 1] = name .. ": " .. err
            -- An output that starts with the doctype is Clark's second
            -- canonical form (NOTATION declarations, which the parser does
            -- not report): the document must parse, its output is not compared.
            elseif expected and not expected:match("^<!DOCTYPE") and got ~= expected then
                failures[#failures + 1] = name .. ": " .. got
            end
        end
    end
    test.ok(ran > 100, "documents: " .. ran)
    test.eq(failures, {})
end)

test("James Clark's XML tests (W3C suite): documents that are not well formed", function()
    local dir = XMLTEST .. "/not-wf/sa"
    local ran, accepted = 0, {}
    for _, name in ipairs(assert(fs.list(dir))) do
        if name:match("%.xml$") then
            ran = ran + 1
            if xml.decode(assert(fs.read(dir .. "/" .. name))) then accepted[#accepted + 1] = name end
        end
    end
    test.ok(ran > 100, "documents: " .. ran)
    test.eq(accepted, {})
end)
