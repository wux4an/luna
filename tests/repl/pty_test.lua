-- `luna repl` on a terminal (internals/specs/luna-repl.md): a real pseudo-terminal behind tests/repl/pty_session.c,
-- keys typed at it and its screen read back (lib/screen.lua), with a deadline on every wait. Nothing asserts
-- after a fixed sleep: a test waits for what it expects to see.
local fs = require("@std.fs")
local test = require("@std.test")
local pty = require("pty")

local function version()
  local r = assert(require("@std.process").run({ pty.LUNA, "version" }))
  return r.stdout:match("^luna (%S+)")
end

-- A session that is closed whatever the test does.
local function session(opts, fn)
  local s = pty.start(opts)
  local ok, err = pcall(fn, s)
  s:kill()
  if not (opts and opts.home) then local _ = fs.remove(s.home, { recursive = true }) end
  if not ok then error(err, 0) end
end

local function start(fn, opts)
  session(opts, function(s)
    s:expect_row("> ")
    fn(s)
  end)
end

test.describe("luna repl on a terminal", function()
  test("a banner, then a prompt", function()
    session(nil, function(s)
      s:expect_at(1, ("luna %s · Lua 5.1 · :help for help"):format(version()))
      s:expect_at(2, "> ")
      s:expect_cursor(2, 2)
    end)
  end)

  test("an expression is run and shown, and the prompt comes back", function()
    start(function(s)
      s:send("1 + 1\r")
      s:expect_at(2, "> 1 + 1")
      s:expect_at(3, "2")
      s:expect_at(4, "> ")
      s:expect_cursor(4, 2)
    end)
  end)

  test("code is painted as it is typed, in the colors of luna --explain", function()
    start(function(s)
      s:send("local x = 'a' -- c")
      s:expect_at(2, "> local x = 'a' -- c")
      s:expect_raw("\27[1;35mlocal") -- keyword: bold magenta
      s:expect_raw("\27[32m") -- string: green
    end)
  end)

  test("an entry that is not whole continues on the next line, indented", function()
    start(function(s)
      s:send("for i = 1, 3 do\r")
      s:expect_at(3, "…   ")
      s:expect_cursor(3, 4)
      s:send("print(i)\r")
      s:expect_at(4, "…   ")
      s:send("\127\127end\r") -- two backspaces take the indentation back
      s:expect_row("1")
      s:expect_row("2")
      s:expect_row("3")
      s:expect_row("> ")
    end)
  end)

  test("alt+enter adds a line to a whole entry", function()
    start(function(s)
      s:send("x = 1\27\ry = 2\r")
      s:expect_row("… y = 2")
      s:send("x + y\r")
      s:expect_row("3")
    end)
  end)

  test("an empty line after an open entry runs it, and the error shows", function()
    start(function(s)
      s:send("if true then\r\r")
      s:expect_text("'end' expected")
      s:expect_text("error[E0102]")
      -- The error may arrive in several writes: wait for the next prompt, then the cursor on it.
      s:until_true(function(screen)
        local row, col = screen:cursor()
        return col == 2 and screen:row_text(row) == ">"
      end, "the cursor on a fresh prompt")
    end)
  end)

  test("a result, an error and the next prompt", function()
    start(function(s)
      s:send("error('boom')\r")
      s:expect_text("error[E0299]: boom")
      s:send("{1, 2}\r")
      s:expect_row("{1, 2}")
    end)
  end)

  test("locals live on between entries", function()
    start(function(s)
      s:send("local n = 20\r")
      s:send("n * 2 + 2\r")
      s:expect_row("42")
    end)
  end)

  test("Ctrl-D on an empty input quits with 0; with text it deletes", function()
    start(function(s)
      s:send("ab\1\4") -- Ctrl-A, Ctrl-D: the "a" goes
      s:expect_at(2, "> b")
      s:send("\3\4")
      test.eq(s:finish(), 0)
    end)
  end)

  test(":quit quits", function()
    start(function(s)
      s:send(":quit\r")
      test.eq(s:finish(), 0)
    end)
  end)

  -- The help's keys and commands in two columns: the description of every line starts in the same column.
  local KEY_COLUMN = 24 -- 2 + the widest key of the keys ("Ctrl-W Ctrl-U Ctrl-K", 20) + a gap of 2
  local COMMAND_COLUMN = 20 -- 2 + the widest command (":reload [module]", 16) + 2

  local function description_column(line)
    local before = line:match("^(  .-)  %S")
    if not before then return nil end
    return require("@std.tty").width(before) + 2
  end

  -- The lines under a heading of the screen: `count` rows after it.
  local function section(screen, heading, count)
    local rows = screen:rows_text()
    for i, line in ipairs(rows) do
      if line == heading then
        local lines = {}
        for j = i + 1, i + count do lines[#lines + 1] = rows[j] or "" end
        return lines
      end
    end
    error(("no heading %q; the screen is:\n%s"):format(heading, screen:dump()), 2)
  end

  local function help_columns(s, keys_heading, commands_heading)
    s:send(":help\r")
    s:expect_row(keys_heading)
    s:expect_row(commands_heading)
    s:expect_row("> ")
    local screen = s.screen
    local keys = section(screen, keys_heading, 11)
    local commands = section(screen, commands_heading, 7)
    local keys_columns, command_columns = {}, {}
    for i, line in ipairs(keys) do keys_columns[i] = description_column(line) or "none" end
    for i, line in ipairs(commands) do command_columns[i] = description_column(line) or "none" end
    test.eq(keys_columns, { KEY_COLUMN, KEY_COLUMN, KEY_COLUMN, KEY_COLUMN, KEY_COLUMN, KEY_COLUMN, KEY_COLUMN,
      KEY_COLUMN, KEY_COLUMN, KEY_COLUMN, KEY_COLUMN }, table.concat(screen:rows_text(), "\n"))
    test.eq(command_columns, { COMMAND_COLUMN, COMMAND_COLUMN, COMMAND_COLUMN, COMMAND_COLUMN, COMMAND_COLUMN,
      COMMAND_COLUMN, COMMAND_COLUMN }, table.concat(screen:rows_text(), "\n"))
    return keys, commands
  end

  test(":help shows two sections, the keys and the commands, in aligned columns", function()
    start(function(s)
      local keys, commands = help_columns(s, "Keys", "Commands")
      test.ok(keys[1]:find("move along the line", 1, true), keys[1])
      test.ok(keys[8]:find("Ctrl-R", 1, true) and keys[8]:find("search the history", 1, true), keys[8])
      test.ok(commands[1]:find(":help", 1, true) and commands[1]:find("this help", 1, true), commands[1])
    end, { rows = 40 })
  end)

  test(":help is in Spanish, with the same columns", function()
    start(function(s)
      help_columns(s, "Teclas", "Comandos")
    end, { rows = 40, vars = { LUNA_LANG = "es" } })
  end)

  test(":help wraps a description that a narrow terminal cannot hold, under its own column", function()
    start(function(s)
      s:send(":help\r")
      -- 60 columns less the 24 of the keys leave 36 for a description: "or" still fits on the first line.
      s:expect_row("  Ctrl-C" .. (" "):rep(16) .. "clear the input, stop what runs, or")
      s:expect_row((" "):rep(KEY_COLUMN) .. "quit on an empty line")
    end, { cols = 60, rows = 40 })
  end)

  test("Ctrl-C clears the input and goes on", function()
    start(function(s)
      s:send("abc\3")
      s:expect_at(2, "> ")
      s:send("1 + 1\r")
      s:expect_row("2")
    end)
  end)

  test("Ctrl-C with text clears it, the REPL goes on, and Ctrl-C on the empty input quits", function()
    start(function(s)
      s:send("abc\3")
      s:expect_at(2, "> ")
      s:send("1 + 1\r")
      s:expect_row("2")
      s:expect_cursor(4, 2)
      s:send("\3") -- empty now: the REPL ends
      s:expect_text("Mission complete. Safe travels, astronaut.")
      test.eq(s:finish(), 0)
    end)
  end)

  test("Ctrl-C on an empty input quits with 0 and says goodbye, as Ctrl-D does", function()
    start(function(s)
      s:send("\3")
      s:expect_text("Mission complete. Safe travels, astronaut.")
      test.eq(s:finish(), 0)
    end)
  end)

  test("Ctrl-L clears the screen and draws the input at the top", function()
    start(function(s)
      s:send("1\r")
      s:expect_row("1")
      s:send("abc\12")
      s:expect_at(1, "> abc")
      s:expect_cursor(1, 5)
    end)
  end)

  test("Emacs keys: moving, killing, yanking", function()
    start(function(s)
      s:send("hello world")
      s:send("\1") -- Ctrl-A
      s:expect_cursor(2, 2)
      s:send("\27f") -- Alt-F
      s:expect_cursor(2, 7)
      s:send("\11") -- Ctrl-K
      s:expect_at(2, "> hello")
      s:send("\25") -- Ctrl-Y
      s:expect_at(2, "> hello world")
      s:send("\27[D\27[D\27[3~") -- left, left, delete
      s:expect_at(2, "> hello word")
      s:send("\5") -- Ctrl-E
      s:expect_cursor(2, 12)
    end)
  end)

  test("a long line wraps, and the cursor follows it", function()
    start(function(s)
      s:send(("a"):rep(50))
      s:expect_at(2, "> " .. ("a"):rep(38))
      s:expect_at(3, ("a"):rep(12))
      s:expect_cursor(3, 12)
      s:send("\27[D")
      s:expect_cursor(3, 11)
    end, { cols = 40 })
  end)

  test("wide characters keep the cursor in place", function()
    start(function(s)
      s:send("日本語")
      s:expect_at(2, "> 日本語")
      s:expect_cursor(2, 8)
      s:send("\127")
      s:expect_cursor(2, 6)
      s:expect_at(2, "> 日本")
    end)
  end)

  test("a bracket and its partner are bold", function()
    start(function(s)
      s:send("f(1)\27[D") -- the cursor is on the closer
      s:expect_raw("\27[1m(") -- the opener, bold
    end)
  end)

  test("a bracketed paste is one input, its lines in the editor, run on Enter", function()
    start(function(s)
      s:send("\27[200~a = 1\rb = 2\27[201~")
      s:expect_at(2, "> a = 1")
      s:expect_at(3, "… b = 2")
      s:send("\r")
      s:send("a + b\r")
      s:expect_row("3")
    end)
  end)

  test("history: Up and Down by what is typed, kept between sessions", function()
    local home = assert(fs.temp_dir())
    local opts = { home = home }
    session(opts, function(s)
      s:expect_row("> ")
      s:send("a = 1\rabc = 2\rprint(3)\r b = 4\r")
      s:expect_row("> ")
      s:send(":quit\r")
      test.eq(s:finish(), 0)
    end)
    local lines = {}
    for line in assert(fs.lines(home .. "/state/luna/history")) do lines[#lines + 1] = line end
    test.eq(lines, { "a = 1", "abc = 2", "print(3)", ":quit" })
    assert(fs.write(home .. "/keep", "x"))
    local again = pty.start({ home = home })
    local ok, err = pcall(function()
      again:expect_row("> ")
      again:send("a\27[A") -- what starts with a: the latest
      again:expect_at(2, "> abc = 2")
      again:send("\27[A")
      again:expect_at(2, "> a = 1")
      again:send("\27[B\27[B")
      again:expect_at(2, "> a")
    end)
    again:kill()
    local _ = fs.remove(home, { recursive = true })
    if not ok then error(err, 0) end
  end)

  test("history: Ctrl-R searches", function()
    start(function(s)
      s:send("alpha = 1\rbeta = 2\r")
      s:send("\18") -- Ctrl-R
      s:send("alp")
      s:expect_text("(search) 'alp':")
      s:expect_row("> alpha = 1")
      s:send("\r")
      s:until_true(function(screen)
        local row = screen:cursor()
        return screen:row_text(row) == "> alpha = 1" and
          not table.concat(screen:rows_text(), "\n"):find("(search)", 1, true)
      end, "the match taken into the prompt")
    end)
  end)

  test("what is typed with a leading space is not kept", function()
    local home = assert(fs.temp_dir())
    session({ home = home }, function(s)
      s:expect_row("> ")
      s:send(" secret = 1\r")
      s:send("public = 2\r")
      s:expect_row("> ")
      s:send("\4")
      test.eq(s:finish(), 0)
    end)
    test.eq(fs.read(home .. "/state/luna/history"), "public = 2\n")
    test.eq(assert(fs.stat(home .. "/state/luna/history")).mode, "600")
    local _ = fs.remove(home, { recursive = true })
  end)

  test("a history that cannot be written warns once, and the REPL goes on", function()
    local home = assert(fs.temp_dir())
    assert(fs.write(home .. "/file", "x"))
    session({ home = home, vars = { XDG_STATE_HOME = home .. "/file" } }, function(s)
      s:expect_row("> ")
      s:send("a = 1\rb = 2\r")
      s:expect_text("warning[W1301]")
      s:send("a + b\r")
      s:expect_row("3")
      local count = select(2, table.concat(s.screen:all(), "\n"):gsub("warning%[W1301%]", ""))
      test.eq(count, 1)
    end)
  end)

  test("tasks run while you type, and what they print goes above the prompt", function()
    start(function(s)
      s:send("local async = require('@std.async')\r")
      s:send("t = async.spawn(function() async.sleep(0.3) print('tick') end)\r")
      s:send("abc")
      s:expect_row("tick")
      s:expect_row("> abc")
      -- the prompt follows the output, with the cursor at the end of the typed text
      s:until_true(function(screen)
        local row, col = screen:cursor()
        return screen:row_text(row) == "> abc" and col == 5
      end, "the prompt below tick")
    end)
  end)

  test("a task at the top level is waited at the prompt", function()
    start(function(s)
      s:send("local async = require('@std.async')\r")
      s:send("async.spawn(function() async.sleep(0.1) return 42 end)\r")
      s:expect_row("42")
    end)
  end)

  test("Ctrl-C while an entry runs stops it, and the session is as it was", function()
    start(function(s)
      s:send("keep = 5\r")
      s:send("print('running') while true do end\r")
      s:expect_row("running")
      s:send("\3")
      s:expect_text("interrupted")
      s:send("keep\r")
      s:expect_row("5")
    end)
  end)

  test("Ctrl-C while :load runs a file stops it: interrupted, not the end of the REPL", function()
    start(function(s)
      assert(fs.write(s.home .. "/loops.lua", "print('looping') while true do end\n"))
      s:send(":load " .. s.home .. "/loops.lua\r")
      s:expect_row("looping")
      s:send("\3")
      s:expect_text("interrupted")
      s:send("1 + 1\r")
      s:expect_row("2")
    end)
  end)

  test("a second Ctrl-C ends the REPL with 130 when the code is stuck in one C function", function()
    start(function(s)
      s:send("print('stuck') string.rep('a', 100000):find('.-.-.-.-b')\r")
      s:expect_row("stuck")
      s:send("\3")
      s:expect_text("^C") -- the terminal took the first one (and the program has it, or will at once)
      -- The second one must reach the program after the first one was handled (together they would be one
      -- signal): it is sent again until the program ends, all within the second the two have.
      local code
      for _ = 1, 6 do
        s:send("\3")
        local result = s.child:wait(0.15)
        if result then
          code = result.code
          break
        end
      end
      test.eq(code, 130)
    end)
  end)

  test("a second Ctrl-C after the first one worked is nothing special", function()
    start(function(s)
      -- The terminal echoes ^C wherever the cursor is (maybe between `one` and its newline): count the
      -- interruptions and wait for a fresh prompt instead of fixed rows.
      local function interrupted(n)
        s:until_true(function(screen)
          local _, count = table.concat(screen:all(), "\n"):gsub("interrupted", "")
          local row, col = screen:cursor()
          return count == n and col == 2 and screen:row_text(row) == ">"
        end, ("%d interruption(s) and a prompt"):format(n))
      end
      s:send("print('one') while true do end\r")
      s:expect_row("one")
      s:send("\3")
      interrupted(1)
      s:send("print('two') while true do end\r")
      s:expect_row("two")
      s:send("\3")
      interrupted(2)
      s:send("1 + 1\r")
      s:expect_row("2")
    end)
  end)

  test("a resized terminal redraws the input at the new width", function()
    start(function(s)
      s:send(("b"):rep(30))
      s:expect_at(2, "> " .. ("b"):rep(30))
      s:send("\27]R20;24\7")
      s:expect_at(2, "> " .. ("b"):rep(18))
      s:expect_at(3, ("b"):rep(12))
      s:expect_cursor(3, 12)
    end)
  end)

  test("the screen is left as the terminal was: raw mode and paste mode end with the entry", function()
    start(function(s)
      s:send("1\r")
      s:expect_row("1")
      s:expect_raw("\27[?2004l")
    end)
  end)

  test("luna alone, on a terminal, is the REPL", function()
    session({ args = {} }, function(s)
      s:expect_row("> ")
      s:send("6 * 7\r")
      s:expect_row("42")
    end)
  end)

  test("the prompt is there at once: the REPL starts without loading the command line", function()
    local time = require("@std.time")
    pty.helper()
    local started = time.monotonic()
    session(nil, function(s)
      s:expect_row("> ")
      -- (about 20 ms: a loaded machine gets a very wide margin; the point is a prompt before the command line loads)
      test.ok(time.monotonic() - started < 5.0, "the prompt took " .. (time.monotonic() - started) .. " s")
    end)
  end)
end)

-- A model of @std takes a while the first time (LuaLS builds it); the cache of the tests keeps it after.
local DOCS = 180

test.describe("the terminal is restored when the REPL is ended from outside", function()
  test.each({ { name = "TERM", number = 15 }, { name = "HUP", number = 1 } }, function(case)
    session({ vars = { PTY_SIGNAL = tostring(case.number) } }, function(s)
      local status = s:finish()
      test.ok(s.raw:find("\27[?2004l", 1, true), "bracketed paste was left on: " .. s.raw:gsub("\27", "<ESC>"))
      test.eq(status, 128 + case.number)
    end)
  end)
end)

test.describe("completion on a terminal", function()
  test("one candidate is inserted", function()
    start(function(s)
      s:send("string.fo\t")
      s:expect_at(2, "> string.format")
      s:expect_cursor(2, 15)
    end)
  end)

  test("several candidates: the common prefix, a menu under the line, tab moves, enter takes", function()
    start(function(s)
      s:send("string.re\t")
      s:expect_at(2, "> string.re")
      s:expect_at(3, "rep      reverse")
      s:expect_text("rep  function")
      s:send("\t")
      s:expect_text("reverse  function")
      s:send("\r")
      s:expect_at(2, "> string.reverse")
      s:expect_at(3, "")
      s:send("(\"abc\")\r")
      s:expect_row('"cba"')
    end)
  end)

  test("escape closes the menu and leaves the text", function()
    start(function(s)
      s:send("string.re\t")
      s:expect_at(3, "rep      reverse")
      s:send("\27")
      s:expect_at(4, "")
      s:expect_at(3, "")
      s:expect_at(2, "> string.re")
    end)
  end)

  test("the session's names, locals included, and fields of values", function()
    start(function(s)
      s:send("local zebra_stripes = 7\r")
      s:send("zebra_s\t")
      s:expect_row("> zebra_stripes")
      s:send("\3t = {alpha = 1}\rt.al\t")
      s:expect_row("> t.alpha")
    end)
  end)

  test("require strings: @std's modules", function()
    start(function(s)
      s:send('require("@std.js\t')
      s:expect_row('> require("@std.json')
    end)
  end)

  test("the menu names a function's kind and its summary from luna doc's model", function()
    start(function(s)
      s:send('local fs = require("@std.fs")\r')
      s:send("fs.rea\t")
      s:expect_at(3, "> fs.rea")
      s:expect_text("readlink", 5)
      -- The documentation arrives while the menu is open: the detail line then has the summary.
      s:until_true(function(screen)
        for _, line in ipairs(screen:rows_text()) do
          if line:find("^read%(path.-%)  function  %u") then return true end
        end
      end, "the signature and the summary of read", DOCS)
    end)
  end)

  test("a signature hint, dim, after the line inside a call of a documented function", function()
    start(function(s)
      s:send('local fs = require("@std.fs")\r')
      s:send("fs.read(")
      s:expect_text("@std.fs.read(path", DOCS)
      s:expect_cursor(3, 10)
      s:send("\3")
      s:send("fs.read\r")
      s:expect_text("function: @std.fs.read(path")
    end)
  end)
end)

test.describe("the welcome and the goodbye on a terminal", function()
  -- The editor is back: the cursor is after a prompt (what was typed meanwhile would meet a terminal not in raw mode).
  local function at_prompt(s)
    s:until_true(function(screen)
      local row, column = screen:cursor()
      return screen:row_text(row) == ">" and column == 2
    end, "the prompt")
  end

  local function plaque(opts)
    opts = opts or {}
    opts.plaque = true
    return opts
  end

  test("a framed plaque at a wide terminal: the moon of the day, the four lines, luna's label, the help", function()
    session(plaque({ vars = { LUNA_REPL_DATE = "2000-01-21" } }), function(s)
      s:expect_at(1, "╭─ 🌕 " .. ("─"):rep(33) .. "╮")
      s:expect_at(2, "│          July 20, 1969 A.D.          │")
      s:expect_at(3, "│    Here Men from the Planet Earth    │")
      s:expect_at(4, "│     First set Foot upon the Moon     │")
      s:expect_at(5, "│   We came in Peace for all Mankind   │")
      local label = ("luna %s · Lua 5.1"):format(version())
      s:expect_at(6, "╰" .. ("─"):rep(38 - select(2, label:gsub("[^\128-\191]", "")) - 3) .. " " .. label .. " ─╯")
      s:expect_at(7, "  :help for help · Ctrl-D to leave")
      s:expect_at(8, "> ")
      s:expect_raw("\27[1;34mluna") -- the label: the accent colour
    end)
  end)

  test("on July 20 the top border has the anniversary", function()
    session(plaque({ vars = { LUNA_REPL_DATE = "2026-07-20" } }), function(s)
      s:expect_text("57 years ago today")
    end)
  end)

  test("a narrow terminal gets the one line", function()
    session(plaque({ cols = 39 }), function(s)
      s:expect_at(1, ("luna %s · Lua 5.1 · :help for help"):format(version()))
      s:expect_at(2, "> ")
    end)
  end)

  test("without colour, the one line and no colour codes in it", function()
    session(plaque({ vars = { NO_COLOR = "1" } }), function(s)
      s:expect_at(1, ("luna %s · Lua 5.1 · :help for help"):format(version()))
      s:expect_at(2, "> ")
      test.ok(not s.raw:find("\27[3", 1, true) and not s.raw:find("\27[1m", 1, true), "no colours")
    end)
  end)

  test("-q: no welcome, no goodbye", function()
    session({ args = { "repl", "-q" } }, function(s)
      s:expect_at(1, "> ")
      s:send("\4")
      test.eq(s:finish(), 0)
      test.ok(not s.raw:find("Mission", 1, true) and not s.raw:find("luna 0", 1, true), s.raw)
    end)
  end)

  test("Ctrl-D and :quit say goodbye", function()
    start(function(s)
      s:send("\4")
      s:expect_text("Mission complete. Safe travels, astronaut.")
      test.eq(s:finish(), 0)
    end)
    start(function(s)
      s:send(":quit\r")
      s:expect_text("Mission complete. Safe travels, astronaut.")
      test.eq(s:finish(), 0)
    end)
  end)

  test("after a failed entry the goodbye is another", function()
    start(function(s)
      s:send("error('x')\r")
      s:expect_text("error[E0299]")
      at_prompt(s)
      s:send("\4")
      s:expect_text("Houston, we had a problem. Safe travels, astronaut.")
    end)
    start(function(s)
      s:send("error('x')\r")
      s:expect_text("error[E0299]")
      s:send("1\r")
      s:expect_row("1")
      at_prompt(s)
      s:send("\4")
      s:expect_text("Mission complete.")
    end)
  end)
end)
