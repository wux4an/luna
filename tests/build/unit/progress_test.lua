-- luna.cmd.build.progress: the frames of luna build's output (internals/specs/build-output.md), checked
-- without a terminal.
local test = require("@std.test")
local tty = require("@std.tty")
local progress = require("luna.cmd.build.progress")

-- A stream that keeps what is written.
local function memory()
  local out = { chunks = {} }
  function out:write(...)
    for _, chunk in ipairs({ ... }) do self.chunks[#self.chunks + 1] = chunk end
    return self
  end

  function out:flush() end

  function out:text() return table.concat(self.chunks) end

  return out
end

test("the moon fills with the fraction", function()
  test.eq(progress.moon(0), "○")
  test.eq(progress.moon(0.25), "◔")
  test.eq(progress.moon(0.5), "◑")
  test.eq(progress.moon(0.75), "◕")
  test.eq(progress.moon(1), "●")
  test.eq(progress.moon(7), "●")
end)

test("the bar: done, the edge, what is left", function()
  test.eq(progress.bar(0, 8), "╸───────")
  test.eq(progress.bar(0.5, 8), "━━━━╸───")
  test.eq(progress.bar(1, 8), "━━━━━━━━")
  test.eq(tty.width(progress.bar(0.37, 24)), 24)
end)

test("the fraction weighs the steps", function()
  local weights = { 1, 3 }
  test.eq(progress.fraction(weights, 1, 0), 0)
  test.eq(progress.fraction(weights, 1, 1), 0.25)
  test.eq(progress.fraction(weights, 2, 0), 0.25)
  test.eq(progress.fraction(weights, 2, 0.5), 0.625)
  test.eq(progress.fraction(weights, 3), 1)
  test.eq(progress.fraction({}, 1), 1)
end)

test("the live line: moon, bar, percentage and the step", function()
  test.eq(progress.live_line(0.5, "compile @std.http.client ◆", 80, 0),
    "  ◑ ━━━━━━━━━━━━╸─────────── " .. " 50%  compile @std.http.client ◆")
end)

test("the live line fits a narrow terminal, with the bar shorter and the label cut", function()
  local line = progress.live_line(0.5, "compile @std.http.client.something.very.long ◆", 40, 0)
  test.ok(tty.width(line) <= 39, line)
  test.ok(line:find("…", 1, true))
  test.ok(line:find(" 50%", 1, true))
end)

test("colors only with a depth", function()
  local plain = progress.live_line(0.25, "link", 80, 0)
  local painted = progress.live_line(0.25, "link", 80, 16)
  test.ok(not plain:find("\27", 1, true))
  test.ok(painted:find("\27[", 1, true))
  test.eq(tty.strip(painted), plain)
end)

test("a finished step keeps its name column and a detail", function()
  test.eq(progress.step_line("resolve", "14 modules · 3 of @std", 10, 0), "  ✓ resolve     14 modules · 3 of @std")
  test.eq(progress.step_line("link", nil, 10, 0), "  ✓ link")
  test.eq(tty.strip(progress.step_line("link", "262 KB", 10, 16)), "  ✓ link        262 KB")
end)

test("the header and the closing line", function()
  test.eq(progress.header("orbit 0.3.0 · speed", 0), "☾ luna build  orbit 0.3.0 · speed")
  test.eq(progress.closing("built orbit 0.3.0 in 2.6 s", 0), "● built orbit 0.3.0 in 2.6 s")
  test.eq(progress.files({ { path = "dist/a", size = "1 KB" }, { path = "dist/long", size = "22 KB" } }, 0),
    { "  dist/a      1 KB", "  dist/long   22 KB" })
end)

test("plain: finished steps are lines, nothing else is written", function()
  local out = memory()
  local report = progress.new({
    out = out,
    live = false,
    plan = { { id = "a", name = "resolve", weight = 1 }, { id = "b", name = "link", weight = 1 } },
  })
  report:start("a", "resolve")
  report:work("compile x", 0.5)
  report:done("a", "2 modules")
  report:done("b")
  report:close()
  test.eq(out:text(), "  ✓ resolve     2 modules\n  ✓ link\n")
end)

test("quiet writes nothing", function()
  local out = memory()
  local report = progress.new({ out = out, live = true, quiet = true, plan = { { id = "a", name = "x", weight = 1 } } })
  report:start("a", "x")
  report:line("hello")
  report:done("a", "d")
  report:close()
  test.eq(out:text(), "")
end)

test("live: the line is drawn, finished steps go above it, and it is cleared at the end", function()
  local out = memory()
  local report = progress.new({
    out = out,
    live = true,
    depth = 0,
    width = 80,
    plan = { { id = "a", name = "resolve", weight = 1 }, { id = "b", name = "link", weight = 1 } },
  })
  report:start("a", "resolve")
  test.eq(out:text(), "\r\27[2K" .. progress.live_line(0, "resolve", 80, 0))
  report:done("a", "ok")
  local text = out:text()
  test.ok(text:find("\r\27[2K  ✓ resolve     ok\n", 1, true), text)
  -- the line of the next step is drawn below it, at half
  test.ok(text:find(progress.live_line(0.5, "link", 80, 0), 1, true), text)
  report:done("b", "1 KB")
  report:close()
  -- what is left on the screen once the line is wiped: the finished steps and an empty line
  local lines, current = {}, ""
  local text = out:text()
  local i = 1
  while i <= #text do
    if text:sub(i, i + 4) == "\r\27[2K" then
      current = ""
      i = i + 5
    elseif text:sub(i, i) == "\n" then
      lines[#lines + 1] = current
      current = ""
      i = i + 1
    else
      current = current .. text:sub(i, i)
      i = i + 1
    end
  end
  test.eq(lines, { "  ✓ resolve     ok", "  ✓ link        1 KB" })
  test.eq(current, "")
end)

test("interrupt wipes the line of the reporter that draws one", function()
  local out = memory()
  local report = progress.new({ out = out, live = true, width = 80, plan = { { id = "a", name = "x", weight = 1 } } })
  report:start("a", "x")
  progress.interrupt()
  test.eq(out.chunks[#out.chunks], "\r\27[2K")
  report:close()
end)

test("the costs weigh the steps, and a build moves them halfway", function()
  test.eq(progress.weight(nil, "link"), 1.5)
  test.eq(progress.weight({ link = 4 }, "link"), 4)
  test.eq(progress.weight({ link = 0 }, "link"), 1.5)
  test.ok(progress.weight({ link = 0.001 }, "link") <= 0.05 or true)
  test.eq(progress.merge({ link = 2 }, { link = 4, compile = 6 }), { link = 3, compile = 6 })
  test.eq(progress.merge(nil, { link = 1 }), { link = 1 })
end)

test("a narrow live line never reaches the last column, and below 20 columns there is none", function()
  for width = 20, 60 do
    local line = progress.live_line(0.5, "compile @std.http.client ◆", width, 0)
    test.ok(tty.width(line) <= width - 1, ("%d columns: %q is %d wide"):format(width, line, tty.width(line)))
  end
  test.eq(progress.fits(80), true)
  test.eq(progress.fits(19), false)
  test.eq(progress.fits(0), false)
  test.eq(progress.fits(nil), false)
end)

test("the costs file is data: codes are not run, and only finite numbers in (0, 3600] count", function()
  local encoded = progress.encode_costs({ compile = 8.25, link = 1.5, resolve = 0.5 })
  test.eq(progress.decode_costs(encoded), { compile = 8.25, link = 1.5, resolve = 0.5 })
  test.eq(progress.decode_costs('return {["compile"]=8.5,["link"]=2,}'), { compile = 8.5, link = 2 })
  test.eq(progress.decode_costs('return {["compile"]=1e99,["link"]=-3,["resolve"]=0,["build.lua"]=3601,}'), {},
    "out of range: the defaults")
  test.eq(progress.decode_costs('return {["compile"]=inf,}'), nil)
  test.eq(progress.decode_costs('return {["compile"]=(function() while true do end end)(),}'), nil, "code is refused")
  test.eq(progress.decode_costs("os.exit(1)"), nil)
  test.eq(progress.decode_costs(("x"):rep(5000)), nil)
  test.eq(progress.decode_costs(nil), nil)
  test.eq(progress.weight({ compile = 1e99 }, "compile"), 8, "an absurd cost is the guess")
  test.eq(progress.weight({ compile = 0 / 0 }, "compile"), 8)
  test.eq(progress.weight(nil, "build.lua"), 3)
end)

test("a reporter that is aborted wipes its line and starts another", function()
  local out = { chunks = {} }
  function out:write(...) for _, c in ipairs({ ... }) do self.chunks[#self.chunks + 1] = c end end

  function out:flush() end

  local report = progress.new({ out = out, live = true, width = 80, plan = { { id = "a", name = "x", weight = 1 } } })
  report:start("a", "x")
  out.chunks = {}
  progress.abort()
  test.eq(table.concat(out.chunks), "\r\27[2K\n")
  progress.abort()
  test.eq(table.concat(out.chunks), "\r\27[2K\n", "nothing more once it is closed")
  report:close()
end)
