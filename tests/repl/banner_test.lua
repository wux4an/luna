-- The REPL's welcome and goodbye (src/cmd/repl/banner.lua): the moon's phase, the plaque's layout and its fallbacks.
local test = require("@std.test")
local tty = require("@std.tty")
local banner = require("luna.cmd.repl.banner")

-- The epoch of a date, as `banner.today` reads it.
local function epoch(date)
  local code = ("return require('luna.cmd.repl.banner').today()")
  local fn = assert(loadstring(code))
  local saved = os.getenv
  os.getenv = function(name)
    if name == "LUNA_REPL_DATE" then return date end
    return saved(name)
  end
  local ok, value = pcall(fn)
  os.getenv = saved
  assert(ok, value)
  return value
end

test.describe("the moon", function()
  test("the phase of known days", function()
    test.eq((banner.phase(epoch("2000-01-06"))), 1) -- new moon
    test.eq((banner.phase(epoch("2000-01-21"))), 5) -- full moon, 2000-01-21
    test.eq((banner.phase(epoch("2000-01-14"))), 3) -- first quarter
    test.eq((banner.phase(epoch("2000-01-28"))), 7) -- last quarter
    test.eq((banner.phase(epoch("2024-04-08"))), 1) -- the eclipse: a new moon
    test.eq((banner.phase(epoch("2025-12-04"))), 5) -- a full moon
    test.eq(select(2, banner.phase(epoch("2000-01-21"))), "🌕")
  end)

  test("every phase comes round in a month, in order", function()
    local seen = {}
    for day = 0, 29 do
      local phase = banner.phase(epoch("2000-01-06") + day * 86400)
      seen[#seen + 1] = phase
    end
    test.eq(seen[1], 1)
    for i = 2, #seen do
      test.ok(seen[i] == seen[i - 1] or seen[i] == seen[i - 1] % 8 + 1, "phases advance one at a time")
    end
    local distinct = {}
    for _, phase in ipairs(seen) do distinct[phase] = true end
    local count = 0
    for _ in pairs(distinct) do count = count + 1 end
    test.eq(count, 8)
  end)

  test("today reads LUNA_REPL_DATE as noon UTC", function()
    test.eq(epoch("2000-01-06"), 947160000)
    test.eq(epoch("1970-01-01"), 43200)
  end)
end)

test.describe("the welcome", function()
  local function rows(text)
    local out = {}
    for line in text:gmatch("([^\n]*)\n") do out[#out + 1] = line end
    return out
  end

  test("a framed plaque with the moon in the top border and luna's version in the bottom one", function()
    local text = banner.welcome({ version = "1.2.3", columns = 80, depth = 0, epoch = epoch("2000-01-21") })
    -- Without colour the plaque is the one-line banner...
    test.eq(text, "luna 1.2.3 · Lua 5.1 · :help for help\n")
    -- ... and with colour the frame, whose rows are all as wide.
    local drawn = banner.welcome({ version = "1.2.3", columns = 80, depth = 16, epoch = epoch("2000-01-21") })
    local lines = rows((drawn:gsub("\27%[[%d;]*m", "")))
    test.eq(#lines, 7)
    test.ok(lines[1]:sub(1, #"╭─ 🌕 ") == "╭─ 🌕 " and lines[1]:sub(- #"─╮") == "─╮", lines[1])
    test.ok(lines[2]:find("July 20, 1969 A.D.", 1, true))
    test.ok(lines[5]:find("We came in Peace for all Mankind", 1, true))
    test.ok(lines[6]:find(" luna 1.2.3 · Lua 5.1 ─╯", 1, true) and lines[6]:sub(1, 3) == "╰", lines[6])
    test.eq(lines[7], "  :help for help · Ctrl-D to leave")
    local wide = tty.width(lines[1])
    for i = 1, 6 do test.eq(tty.width(lines[i]), wide, "row " .. i) end
    test.ok(drawn:find("\27[1;34m", 1, true) or drawn:find("\27[34;1m", 1, true) or drawn:find("\27[1;", 1, true),
      "the label is in the accent colour")
  end)

  test("on July 20 the top border says how long ago", function()
    local drawn = banner.welcome({ version = "1", columns = 80, depth = 16, epoch = epoch("2026-07-20") })
    test.ok(drawn:gsub("\27%[[%d;]*m", ""):find("57 years ago today", 1, true))
    local other = banner.welcome({ version = "1", columns = 80, depth = 16, epoch = epoch("2026-07-21") })
    test.ok(not other:find("years ago", 1, true))
  end)

  test("a narrow terminal, or one without colour, gets the one line", function()
    local line = "luna 1 · Lua 5.1 · :help for help\n"
    test.eq(banner.welcome({ version = "1", columns = 39, depth = 16, epoch = epoch("2026-07-20") }), line)
    test.eq(banner.welcome({ version = "1", columns = 80, depth = 0, epoch = epoch("2026-07-20") }), line)
    test.ok(banner.welcome({ version = "1", columns = 40, depth = 16, epoch = epoch("2026-07-20") }):find("╭", 1, true))
  end)
end)

test.describe("the goodbye", function()
  test("two lines, in the accent colour on a terminal that has colour", function()
    test.eq(banner.goodbye({ depth = 0 }), "Mission complete. Safe travels, astronaut.\n")
    test.eq(banner.goodbye({ depth = 0, failed = true }), "Houston, we had a problem. Safe travels, astronaut.\n")
    test.ok(banner.goodbye({ depth = 16 }):find("\27[", 1, true))
  end)
end)
