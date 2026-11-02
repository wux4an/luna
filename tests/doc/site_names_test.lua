-- luna doc's page names (luna.cmd.doc.site.file_of): a module named like a
-- page of the site's own gets a page of its own name.
local test = require("@std.test")
local site = require("luna.cmd.doc.site")

test("a module never takes the name of a page of the site", function()
  test.eq(site.file_of("greet"), "greet.html")
  test.eq(site.file_of("@std.fs"), "std.fs.html")
  for _, name in ipairs({ "index", "all", "search", "guide.intro", "llms" }) do
    test.eq(site.file_of(name), name .. ".module.html")
  end
end)
