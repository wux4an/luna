-- @std.embed (docs/specs/std-embed.md). Patterns are relative to this file's
-- directory; under `luna test` the files are read from disk.
local embed = require("@std.embed")
local test = require("@std.test")

local site = embed.files("embed_data/static", "embed_data/templates/*.html", "embed_data/empty.txt")

test.describe("files", function()
    test("paths: sorted, relative to the declaring file", function()
        test.eq(site:paths(), {
            "embed_data/empty.txt",
            "embed_data/static/css/site.css",
            "embed_data/static/img/a.png",
            "embed_data/static/logo.png",
            "embed_data/templates/about.html",
            "embed_data/templates/index.html",
        })
    end)

    test("read: text, binary and empty files", function()
        test.eq(site:read("embed_data/templates/index.html"), "<h1>index</h1>\n")
        test.eq(site:read("embed_data/static/logo.png"), "\137PNG\r\n\26\n\0\1\2\255")
        test.eq(site:read("embed_data/empty.txt"), "")
    end)

    test("read: missing file, directory, file outside the declaration", function()
        test.eq({site:read("embed_data/nope.txt")}, {nil, "embed: embed_data/nope.txt: no such file", "not_found"})
        test.eq({site:read("embed_data/static")}, {nil, "embed: embed_data/static: is a directory", "is_dir"})
        test.eq({site:read("embed_data/templates/notes.txt")}, {nil, "embed: embed_data/templates/notes.txt: no such file", "not_found"})
    end)

    test("exists and size", function()
        test.ok(site:exists("embed_data/static/logo.png"))
        test.ok(site:exists("embed_data/static/img"))
        test.ok(site:exists("embed_data"))
        test.ok(not site:exists("embed_data/static/.hidden"))
        test.ok(not site:exists("embed_data/sta"))
        test.eq(site:size("embed_data/static/logo.png"), 12)
        test.eq(site:size("embed_data/empty.txt"), 0)
        test.eq({site:size("embed_data/static")}, {nil, "embed: embed_data/static: is a directory", "is_dir"})
    end)

    test("list: children sorted by name, directories implied by the files", function()
        test.eq(site:list("embed_data/static"), {
            {name = "css", path = "embed_data/static/css", is_dir = true},
            {name = "img", path = "embed_data/static/img", is_dir = true},
            {name = "logo.png", path = "embed_data/static/logo.png", is_dir = false, size = 12},
        })
        test.eq(site:list(), {{name = "embed_data", path = "embed_data", is_dir = true}})
        test.eq(site:list(""), site:list())
        test.eq(site:list("embed_data/static/"), site:list("embed_data/static"))
    end)

    test("list: a file or a missing directory is an error", function()
        test.eq({site:list("embed_data/empty.txt")}, {nil, "embed: embed_data/empty.txt: not a directory", "not_dir"})
        test.eq({site:list("embed_data/nope")}, {nil, "embed: embed_data/nope: no such directory", "not_found"})
    end)

    test("invalid paths are errors", function()
        for _, path in ipairs({"../x", "/abs", "a//b", "./a", "a/../b"}) do
            test.eq({site:read(path)}, {nil, ("embed: invalid path %q"):format(path), "invalid"})
        end
    end)
end)

test.describe("file", function()
    test("contents of one file", function()
        test.eq(embed.file("embed_data/schema.sql"), "create table t(x);\n")
        test.eq(embed.file("embed_data/.env"), "KEY=1\n")
    end)

    test("a pattern with several files or none is an error", function()
        test.raises(function() embed.file("embed_data/templates/*.html") end,
            'embed.file: pattern "embed_data/templates/*.html" matches 2 files')
        test.raises(function() embed.file("embed_data/nope") end,
            'embed.file: pattern "embed_data/nope": no matching files')
    end)
end)

test("files: errors from the matcher are raised", function()
    test.raises(function() embed.files("embed_data/nope/*") end,
        'embed.files: pattern "embed_data/nope/*": no matching files')
    test.raises(function() embed.files("../x") end, 'embed.files: invalid pattern "../x"')
    test.raises(function() embed.files() end, "embed.files: at least one pattern")
end)

test("the std.embed alias is the same module", function()
    test.ok(require("std.embed") == embed)
end)
