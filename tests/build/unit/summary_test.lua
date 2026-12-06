-- luna.cmd.build.summary: build.summary{…} checked and written (internals/specs/build-output.md).
dofile("tests/lib/english.lua") -- the messages compared here are English, whatever the shell's language
local test = require("@std.test")
local summary = require("luna.cmd.build.summary")

test("a summary needs made, and fields of the right type", function()
  test.eq(summary.check({ made = "site" }), { made = "site" })
  test.eq(summary.check({ made = "site", count = 12, unit = "pages", into = "dist", link = "dist/i.html" }),
    { made = "site", count = 12, unit = "pages", into = "dist", link = "dist/i.html" })
  local _, problem = summary.check({ count = 1 })
  test.ok(problem:find("made", 1, true), problem)
  _, problem = summary.check("site")
  test.ok(problem:find("made", 1, true), problem)
  _, problem = summary.check({ made = "x", count = "12" })
  test.ok(problem:find("count", 1, true), problem)
  _, problem = summary.check({ made = "x", count = 1.5 })
  test.ok(problem:find("count", 1, true), problem)
  _, problem = summary.check({ made = "x", extra = "y" })
  test.ok(problem:find("extra", 1, true), problem)
  _, problem = summary.check({ made = 3 })
  test.ok(problem)
end)

test("a message names only fields", function()
  test.ok(summary.check({ made = "x", message = "{made} ready in {into}" }))
  local _, problem = summary.check({ made = "x", message = "{made} and {nothing}" })
  test.ok(problem:find("{nothing}", 1, true), problem)
  _, problem = summary.check({ made = "x", message = "{message}" })
  test.ok(problem)
end)

test("clean keeps colors only when asked, and drops every other control", function()
  local painted = "\27[32mok\27[0m"
  test.eq(summary.clean(painted, false), "ok")
  test.eq(summary.clean(painted, true), painted .. "\27[0m")
  test.eq(summary.clean("a\27]0;title\7b", true), "ab", "an OSC goes with its body")
  test.eq(summary.clean("a\27[2Jb\rc\nd", true), "ab c d", "a CSI goes whole")
  test.eq(summary.clean("x\194\155y", false), "xy")
  test.eq(summary.clean("plain ✓", false), "plain ✓")
end)

test("clean drops whole sequences, raw C1 bytes, bidi controls and zero-width characters", function()
  test.eq(summary.clean("a\27]52;c;SGVsbG8=\27\\b", true), "ab", "an OSC ended by ST")
  test.eq(summary.clean("a\27]0;never ended", true), "a", "an OSC without an end takes the rest")
  test.eq(summary.clean("a\27Pq#0;2;0;0;0\27\\b", true), "ab", "a DCS")
  test.eq(summary.clean("a\27_payload\27\\b\27^x\27\\c", true), "abc", "APC and PM")
  test.eq(summary.clean("a\27[?25lb\27[1;2Hc", true), "abc", "CSI with private parameters")
  test.eq(summary.clean("a\27(Bb\27cd", true), "abd", "ESC with an intermediate, and ESC c")
  test.eq(summary.clean("a\155[2Jb", false), "a[2Jb", "a raw 0x9B byte is not text")
  test.eq(summary.clean("a\226\128\174b\226\129\166c\226\128\171", false), "abc", "bidi overrides and isolates")
  test.eq(summary.clean("a\226\128\139b\226\128\141c\239\187\191d\226\129\160e", false), "abcde",
    "zero-width formatting characters")
  test.eq(summary.clean("é ✓ ●", false), "é ✓ ●", "text stays")
  test.eq(summary.clean("\27[31mred\27[0m", true), "\27[31mred\27[0m\27[0m")
end)

test("a whole number prints as digits, and wrong types have clear messages", function()
  test.eq(summary.lines({ made = "x", count = 2 ^ 53 }, 0), { "● built x: 9007199254740992" })
  test.eq(summary.lines({ made = "x", count = 0 }, 0), { "● built x: 0" })
  local _, problem = summary.check({ made = "x", count = 1.5 })
  test.ok(problem:find("count must be a whole number", 1, true), problem)
  _, problem = summary.check({ made = "x", count = 2 ^ 60 })
  test.ok(problem:find("whole number", 1, true), problem)
  _, problem = summary.check({ made = "x", count = 0 / 0 })
  test.ok(problem:find("whole number", 1, true), problem)
  _, problem = summary.check({ made = "x", unit = 3 })
  test.ok(problem:find("unit must be text", 1, true), problem)
  _, problem = summary.check({ made = "" })
  test.ok(problem:find("made must not be empty", 1, true), problem)
  _, problem = summary.check({ made = "x", extra = 1 })
  test.ok(problem:find("extra is not a field", 1, true), problem)
end)

test("the default line is built from the fields", function()
  test.eq(summary.lines({ made = "site" }, 0), { "● built site" })
  test.eq(summary.lines({ made = "site", count = 12, unit = "pages", into = "dist", link = "dist/index.html" }, 0),
    { "● built site: 12 pages in dist", "  dist/index.html" })
  test.eq(summary.lines({ made = "docs", count = 3 }, 0), { "● built docs: 3" })
end)

test("a message replaces luna's sentence", function()
  test.eq(summary.lines({
    made = "site",
    count = 12,
    unit = "pages",
    into = "dist",
    message = "{made} ready: {count} {unit} in {into}",
  }, 0), { "● site ready: 12 pages in dist" })
end)

test("colors in the fields are kept on a terminal and dropped off one", function()
  local spec = { made = "site", message = "\27[1m{made}\27[0m ready" }
  test.eq(summary.lines(spec, 0), { "● site ready" })
  local lines = summary.lines(spec, 16)
  test.ok(lines[1]:find("\27[1msite", 1, true), lines[1])
  test.eq(require("@std.tty").strip(lines[1]), "● site ready")
end)

test("a script's text cannot move the cursor", function()
  local lines = summary.lines({ made = "x\27[2J\27]52;c;AAAA\7", link = "a\rb" }, 16)
  for _, line in ipairs(lines) do
    test.ok(not line:find("\27[2J", 1, true), line)
    test.ok(not line:find("\27]", 1, true), line)
    test.ok(not line:find("\r", 1, true), line)
  end
end)
