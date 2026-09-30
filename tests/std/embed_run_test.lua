-- binaries.sh: skip (invalid declarations are build errors in a binary)
-- @std.embed under `luna run`: declarations that `luna build` rejects are
-- errors raised at runtime (docs/specs/std-embed.md).
local embed = require("@std.embed")
local test = require("@std.test")

test("a pattern with several files or none is an error", function()
    test.raises(function() embed.file("embed_data/templates/*.html") end,
        'embed.file: pattern "embed_data/templates/*.html" matches 2 files')
    test.raises(function() embed.file("embed_data/nope") end,
        'embed.file: pattern "embed_data/nope": no matching files')
end)

test("files: errors from the matcher are raised", function()
    test.raises(function() embed.files("embed_data/nope/*") end,
        'embed.files: pattern "embed_data/nope/*": no matching files')
    test.raises(function() embed.files("../x") end, 'embed.files: invalid pattern "../x"')
    test.raises(function() embed.files() end, "embed.files: at least one pattern")
end)
