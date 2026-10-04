-- @std.template (docs/specs/std-template.md): tags, escaping, whitespace
-- control, the environment, lines 1:1, includes and layouts (files, a
-- loader, @std.embed), cycles and speed. Run from the repository root.
local embed = require("@std.embed")
local fs = require("@std.fs")
local int64 = require("@std.int64")
local template = require("@std.template")
local test = require("@std.test")

local function render(source, data, opts)
    local fn, err = template.compile(source, opts)
    if not fn then error(err, 2) end
    return fn(data)
end

-- An error's message, from a function that must raise.
local function raised(fn)
    local ok, err = pcall(fn)
    assert(not ok, "expected an error")
    return tostring(err)
end

local PAGE = "<h1>Menu</h1>\n<ul>\n  <li>Tea</li>\n  <li>&lt;Coffee&gt;</li>\n</ul>\n"
local ITEMS = {{name = "Tea"}, {name = "<Coffee>"}}

test.describe("tags", function()
    test("text, escaped and raw values, code, comments", function()
        test.eq(render("plain text"), "plain text")
        test.eq(render(""), "")
        test.eq(render("Hello, <%= name %>!", {name = "<b>world</b>"}), "Hello, &lt;b&gt;world&lt;/b&gt;!")
        test.eq(render("<%- html %>", {html = "<b>x</b>"}), "<b>x</b>")
        test.eq(render("<% for i = 1, 3 do %><%= i %>,<% end %>"), "1,2,3,")
        test.eq(render("<% local x = 2 * 21 %>x=<%= x %>"), "x=42")
        test.eq(render("a<%# a comment\nover lines %>b"), "ab")
        test.eq(render("<%% not a tag %>"), "<% not a tag %>")
        test.eq(render("100%> and %"), "100%> and %")
        test.eq(render("<%= a %><%= b %>", {a = 1}), "1", "nil prints nothing")
    end)

    test("escaping: the five characters, values of any type", function()
        test.eq(render([[<%= s %>]], {s = [[&<>"']]}), "&amp;&lt;&gt;&quot;&#39;")
        test.eq(render("<%= n %> <%= f %> <%= b %>", {n = 42, f = 1.5, b = false}), "42 1.5 false")
        test.eq(render("<%= big %>", {big = int64("9007199254740993")}), "9007199254740993")
        test.eq(render("<%= raw(s) %>|<%- escape(s) %>", {s = "<i>"}), "<i>|&lt;i&gt;")
        test.eq(render("<%= x %>", {x = setmetatable({}, {__tostring = function() return "<obj>" end})}),
            "&lt;obj&gt;")
    end)

    test("-%> drops the line break that follows", function()
        test.eq(render("<% if true then -%>\nyes\n<% end -%>\nend"), "yes\nend")
        test.eq(render("<% if true then -%>\r\nyes\r\n<% end -%>\r\n"), "yes\r\n")
        test.eq(render("<%= 1 -%>\n<%= 2 %>\n"), "12\n")
        test.eq(render("<% x = 1 -%>  \nkept"), "  \nkept", "only a line break right after")
    end)

    test("a code block that ends in a comment", function()
        test.eq(render("<% -- a note %>text <%= 1 -- one %>!"), "text 1!")
        test.eq(render("<% local s = 'x' -- ]] and ]=] %><%= s %>"), "x")
    end)
end)

test.describe("errors", function()
    test("syntax errors and unclosed tags: nil, message, invalid", function()
        local fn, err, code = template.compile("line 1\n<% if x then %>\nno end", {name = "page.lt"})
        test.eq({fn, code}, {nil, "invalid"})
        test.ok(err:find("^page%.lt:3:"), err)
        fn, err, code = template.compile("a\nb <%= x", {name = "t.lt"})
        test.eq({fn, code}, {nil, "invalid"})
        test.eq(err, "t.lt:2: unclosed <%=")
        fn, err = template.compile("<% x = %>")
        test.ok(err:find("^template:1:"), err)
    end)

    test("runtime errors name the template's line (lines 1:1)", function()
        local source = "a\n<%# two\nlines %>\n<%= 'x' %>\n<% if true then -%>\n<%= user.name %>\n<% end %>"
        local fn = assert(template.compile(source, {name = "page.lt"}))
        test.raises(function() fn({}) end, "page.lt:6: attempt to index")
        fn = assert(template.compile("one\ntwo\n\n<%= error('boom') %>", {name = "t"}))
        test.raises(function() fn({}) end, "t:4: boom")
    end)

    test("arguments", function()
        test.raises(function() template.compile(1) end, "string expected")
        test.raises(function() template.compile("x", {loader = 1}) end, "loader")
        test.raises(function() assert(template.compile("x"))(1) end, "table expected")
    end)
end)

test.describe("environment", function()
    test("data, the safe standard library, no program globals", function()
        LUNA_TEMPLATE_GLOBAL = "leak"
        test.eq(render("<%= LUNA_TEMPLATE_GLOBAL %>"), "")
        LUNA_TEMPLATE_GLOBAL = nil
        test.eq(render("<%= string.upper(s) %> <%= #table.concat({'a', 'b'}) %> <%= math.max(1, 2) %>",
            {s = "x"}), "X 2 2")
        test.eq(render("<%= type(os.time()) %> <%= os.execute %> <%= io %>"), "number  ")
        test.eq(render("<%= next %>", {next = "/page/2"}), "/page/2", "data comes first")
        local data = {}
        test.eq(render("<% x = 1 %><%= x %>", data), "1")
        test.eq(data, {}, "assignments do not reach data")
    end)

    test("no require: modules come in through helpers", function()
        test.eq(render("<%= require %>"), "")
        local opts = {helpers = {fmt = require("@std.fmt")}}
        test.eq(render("<%= fmt.ordinal(2) %>", {}, opts), "2nd")
    end)

    test("options: helpers and escape", function()
        local opts = {helpers = {upper = string.upper}}
        test.eq(render("<%= upper(s) %>", {s = "a<"}, opts), "A&lt;")
        local quote = {escape = function(s) return (s:gsub("'", "''")) end}
        test.eq(render("'<%= s %>' <%- s %>", {s = "it's <b>"}, quote), "'it''s <b>' it's <b>")
    end)
end)

test.describe("includes and layouts", function()
    local function loader_of(files)
        return function(name)
            local source = files[name]
            if not source then return nil, name .. ": not found", "not_found" end
            return source
        end
    end

    test("through a loader: relative names, data, nesting", function()
        local loader = loader_of({
            ["views/page"] = "<% layout('../layouts/main', {title = 'T'}) %>[<% include('row', {x = 1}) %><% include('row') %>]",
            ["views/row"] = "<%= x %>;",
            ["layouts/main"] = "<% layout('outer') %><title><%= title %></title><%= content %>",
            ["layouts/outer"] = "<html><%- content %></html>",
        })
        local page = assert(template.compile(assert(loader("views/page")), {name = "views/page", loader = loader}))
        test.eq(page({x = 2}), "<html><title>T</title>[1;2;]</html>",
            "include without data uses the template's data; layouts nest")
    end)

    test("cycles and missing templates raise with the chain", function()
        local loader = loader_of({a = "<% include('b') %>", b = "x\n<% include('a') %>"})
        local a = assert(template.compile("<% include('b') %>", {name = "a", loader = loader}))
        test.raises(function() a({}) end, "b:2: include cycle: a -> b -> a")
        local bad = assert(template.compile("\n<% include('nope') %>", {name = "a", loader = loader}))
        test.raises(function() bad({}) end, "a:2: include 'nope': nope: not found")
        local syntax = assert(template.compile("<% include('s') %>", {loader = loader_of({s = "<% if %>"})}))
        test.raises(function() syntax({}) end, "s:1:")
        local twice = assert(template.compile("<% layout('a') layout('b') %>", {loader = loader}))
        test.raises(function() twice({}) end, "layout already set")
    end)

    test("files: compile_file", function()
        local page = assert(template.compile_file("tests/std/template_data/page.lt"))
        test.eq(page({title = "Menu", items = ITEMS}), "<title>Menu</title>\n" .. PAGE)
        local fn, err, code = template.compile_file("tests/std/template_data/missing.lt")
        test.eq({fn, code}, {nil, "not_found"})
        test.ok(err:find("missing.lt", 1, true), err)
    end)

    test("files: @std.embed", function()
        local views = embed.files("template_data")
        local loader = function(name) return views:read(name) end
        local page = assert(template.compile(assert(loader("template_data/page.lt")),
            {name = "template_data/page.lt", loader = loader}))
        test.eq(page({title = "Menu", items = ITEMS}), "<title>Menu</title>\n" .. PAGE)
    end)
end)

test.describe("render", function()
    test("compiles once per source and renders", function()
        test.eq(template.render("<%= a %>", {a = "<"}), "&lt;")
        test.eq(template.render("<%= a %>", {a = 1}), "1")
        local _, err, code = template.render("<%= a", {})
        test.eq({code, err}, {"invalid", "template:1: unclosed <%="})
    end)

    test("linear time: 100 000 items", function()
        local list = assert(template.compile("<% for _, r in ipairs(rows) do %><li><%= r.name %>: <%= r.price %></li>\n<% end %>"))
        local function timed(count)
            local rows = {}
            for i = 1, count do rows[i] = {name = "item <" .. i .. ">", price = i / 4} end
            local start = os.clock()
            local out = list({rows = rows})
            test.eq(select(2, out:gsub("\n", "")), count)
            return os.clock() - start
        end
        timed(10000) -- warm up
        local small, large = timed(10000), timed(100000)
        -- Ten times the items: about ten times the time (not a hundred, as
        -- quadratic concatenation would take), on any machine or emulator.
        test.ok(large < small * 30 + 0.05, ("10 000 items: %.3f s, 100 000: %.3f s"):format(small, large))
    end)

    test("the alias", function()
        test.ok(require("std.template") == template)
    end)
end)
