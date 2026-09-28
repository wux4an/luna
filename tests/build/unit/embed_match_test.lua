-- luna.internal.embed_match: the pattern matcher shared by luna build and
-- @std.embed (docs/specs/std-embed.md).
local internal = require("luna.internal")
local test = require("@std.test")

local TREE = "tests/build/fixtures/embed/tree"

local function match(...)
    return internal.embed_match(TREE, {...})
end

test("a directory embeds its tree, sorted, without hidden entries", function()
    test.eq(match("static"), {"static/css/site.css", "static/img/a.png", "static/logo.png"})
end)

test("a glob in the last component", function()
    test.eq(match("templates/*.html"), {"templates/about.html", "templates/index.html"})
end)

test("a glob that matches directories embeds their trees", function()
    test.eq(match("stat*"), {"static/css/site.css", "static/img/a.png", "static/logo.png"})
end)

test("* does not match hidden entries; an explicit . does", function()
    test.eq(match("static/*"), {"static/css/site.css", "static/img/a.png", "static/logo.png"})
    test.eq(match("static/.hidden"), {"static/.hidden"})
    test.eq(match(".env"), {".env"})
    test.eq(match(".*"), {".env"})
end)

test("? and character classes", function()
    test.eq(match("templates/index.htm?"), {"templates/index.html"})
    test.eq(match("templates/[ai]*"), {"templates/about.html", "templates/index.html"})
end)

test("several patterns: union without repetitions", function()
    test.eq(match("*.sql", "schema.sql", "empty.txt"), {"empty.txt", "schema.sql"})
end)

test("a pattern without matches is an error", function()
    local files, err = match("static", "nope/*")
    test.eq(files, nil)
    test.eq(err, 'pattern "nope/*": no matching files')
end)

test("invalid patterns are errors", function()
    for _, pattern in ipairs({"", "/abs", "a/", "a//b", "./a", "a/./b", "../x", "a/../b"}) do
        local files, err = match(pattern)
        test.eq(files, nil)
        test.eq(err, ("invalid pattern %q: it must be a relative path without . or .. components"):format(pattern))
    end
end)

test("a missing base directory is a no-match error", function()
    local files, err = internal.embed_match(TREE .. "/nope", {"x"})
    test.eq(files, nil)
    test.eq(err, 'pattern "x": no matching files')
end)
