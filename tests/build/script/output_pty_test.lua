-- `luna build` on a terminal (internals/specs/build-output.md): the live line appears while it builds and is
-- gone at the end, leaving the finished steps and the summary. Driven on a real pseudo-terminal
-- (tests/repl/lib/pty.lua) with a deadline on every wait.
package.path = "tests/repl/lib/?.lua;" .. package.path
local fs = require("@std.fs")
local test = require("@std.test")
local helpers = require("helpers")
local pty = require("pty")

test.after_all(helpers.clean)

local function app()
  return helpers.project({
    ["Luna.toml"] = '[package]\nname = "orbit"\nversion = "0.3.0"\n',
    ["src/main.lua"] = 'print("hi")\n',
  })
end

-- Runs `luna build` on a terminal; the session is killed whatever happens.
local function on_terminal(dir, vars, fn)
  local session = pty.start({ args = { "build" }, cwd = dir, vars = vars, cols = 80, rows = 24 })
  local ok, err = pcall(function()
    local status = session:finish(240)
    fn(session, status)
  end)
  session:kill()
  fs.remove(session.home, { recursive = true })
  if not ok then error(err, 0) end
end

test("the live line is drawn while it builds and wiped at the end", function()
  local dir = app()
  on_terminal(dir, nil, function(session, status)
    test.eq(status, 0, session.screen:dump())
    local raw = session.raw
    -- drawn: erase the line, then moon, bar and percentage
    local at = raw:find("\r\27[2K", 1, true)
    test.ok(at, "no live line")
    test.ok(raw:find("\r\27[2K  ", 1, true), "the live line is not indented as expected")
    test.ok(raw:find("╸", 1, true) or raw:find("━", 1, true), "the live line has no bar")
    test.ok(raw:find("%d%%"), "the live line has no percentage")
    local moon = false
    for _, glyph in ipairs({ "○", "◔", "◑", "◕", "●" }) do moon = moon or raw:find(glyph, 1, true) ~= nil end
    test.ok(moon, "the live line has no moon")
    -- gone: no bar on the screen at the end, the steps and the summary stay
    local text = table.concat(session.screen:all(), "\n")
    test.ok(not text:find("━", 1, true) and not text:find("╸", 1, true), text)
    test.ok(not text:find("%d%%"), text)
    for _, want in ipairs({ "☾ luna build  orbit 0.3.0 · speed", "✓ resolve", "✓ compile", "✓ link", "● built orbit 0.3.0 in",
      "dist/orbit" }) do
      test.ok(text:find(want, 1, true), want .. " is not on the screen:\n" .. text)
    end
    -- the last thing written wipes the line: nothing of it is left under the summary
    test.ok(fs.is_file(dir .. "/dist/orbit"))
  end)
end)

test("NO_COLOR gives plain lines on a terminal too", function()
  local dir = app()
  on_terminal(dir, { NO_COLOR = "1" }, function(session, status)
    test.eq(status, 0, session.screen:dump())
    test.ok(not session.raw:find("\27", 1, true), "an escape sequence with NO_COLOR")
    test.ok(session.raw:find("  ✓ link", 1, true))
    test.ok(session.raw:find("● built orbit 0.3.0 in", 1, true))
  end)
end)
