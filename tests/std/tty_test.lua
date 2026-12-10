-- binaries.sh: skip-on macos (the tests start luna, which a macOS binary test has not: quick-macos runs this file with `luna test`)
-- @std.tty (internals/specs/std-tty.md). The color policy, styles and key
-- decoding are pure; size, raw mode and keys run on a real pseudo-terminal:
-- tests/std/tty_data/pty_helper.c, compiled with `luna cc` on the spot,
-- runs `luna run` on a small script with a pty as its terminal (see the
-- helper for its protocol). Run from the repository root.
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")
local tty = require("@std.tty")

local LUNA = os.getenv("LUNA") or assert(env.executable())

-- A stream that is not a terminal: an @std.fs file.
local plain_path = assert(fs.temp_file())
local plain = assert(fs.open(plain_path, "w"))

test.describe("colors", function()
  -- On a stream that is not a terminal: the depth comes from the
  -- environment only through FORCE_COLOR (terminals are on the pty below).
  test.each({
    { name = "no terminal: none", env = { TERM = "xterm-256color" }, depth = 0 },
    { name = "NO_COLOR wins over a terminal's depth", env = { NO_COLOR = "1", TERM = "xterm-256color" }, depth = 0 },
    { name = "an empty NO_COLOR is not set", env = { NO_COLOR = "", FORCE_COLOR = "1" }, depth = 16 },
    { name = "FORCE_COLOR wins over NO_COLOR", env = { NO_COLOR = "1", FORCE_COLOR = "1" }, depth = 16 },
    { name = "FORCE_COLOR=0 turns them off", env = { FORCE_COLOR = "0", TERM = "xterm" }, depth = 0 },
    { name = "FORCE_COLOR=2 is 256", env = { FORCE_COLOR = "2" }, depth = 256 },
    { name = "FORCE_COLOR=3 is truecolor", env = { FORCE_COLOR = "3" }, depth = 16777216 },
    { name = "FORCE_COLOR=true takes the detected depth", env = { FORCE_COLOR = "true", TERM = "xterm-256color" }, depth = 256 },
    { name = "FORCE_COLOR=true is at least 16", env = { FORCE_COLOR = "true", TERM = "dumb" }, depth = 16 },
    { name = "COLORTERM=truecolor", env = { FORCE_COLOR = "yes", COLORTERM = "truecolor", TERM = "xterm" }, depth = 16777216 },
    { name = "COLORTERM=24bit", env = { FORCE_COLOR = "yes", COLORTERM = "24bit" }, depth = 16777216 },
  }, function(case)
    test.eq(tty.colors(plain, case.env), case.depth)
  end)
end)

test.describe("styles", function()
  test("attributes and colors at each depth", function()
    test.eq(tty.style("x", { bold = true, fg = "red", depth = 16 }), "\27[1;31mx\27[0m")
    test.eq(tty.style("x", { fg = "bright_blue", bg = "white", depth = 16 }), "\27[94;47mx\27[0m")
    test.eq(tty.style("x", { fg = 208, depth = 256 }), "\27[38;5;208mx\27[0m")
    test.eq(tty.style("x", { fg = "#ff8700", depth = 16777216 }), "\27[38;2;255;135;0mx\27[0m")
    test.eq(tty.style("x", { underline = true, italic = true, dim = true, inverse = true, strike = true, depth = 16 }),
      "\27[2;3;4;7;9mx\27[0m")
  end)

  test("colors are downsampled to the depth", function()
    test.eq(tty.style("x", { fg = "#ff8700", depth = 256 }), "\27[38;5;208mx\27[0m")
    test.eq(tty.style("x", { fg = "#808080", depth = 256 }), "\27[38;5;244mx\27[0m")
    test.eq(tty.style("x", { fg = "#ff0000", depth = 16 }), "\27[91mx\27[0m")
    test.eq(tty.style("x", { fg = 196, depth = 16 }), "\27[91mx\27[0m")
    test.eq(tty.style("x", { bg = 4, depth = 16 }), "\27[44mx\27[0m")
  end)

  test("no color: the text as it is", function()
    test.eq(tty.style("x", { fg = "red", bold = true, depth = 0 }), "x")
    test.eq(tty.style("x", { fg = "red" }), "x") -- stdout is not a terminal here
  end)

  test("nested styles start again after the inner one", function()
    local inner = tty.style("b", { fg = "red", depth = 16 })
    test.eq(tty.style("a" .. inner .. "c", { bold = true, depth = 16 }), "\27[1ma\27[31mb\27[0m\27[1mc\27[0m")
  end)

  test("bad specs raise", function()
    test.raises(function() tty.style("x", { fg = "purpel", depth = 16 }) end, "invalid color purpel")
    test.raises(function() tty.style("x", { fg = 256, depth = 256 }) end, "invalid color 256")
    test.raises(function() tty.style("x", { colour = "red" }) end, "unknown key 'colour'")
  end)

  test("strip and width", function()
    local styled = tty.style("日本", { fg = "#102030", bold = true, depth = 16777216 })
    test.eq(tty.strip(styled), "日本")
    test.eq(tty.width(styled), 4)
    test.eq(tty.strip("\27]8;;https://x\27\\link\27]8;;\27\\ \27]0;title\7ok"), "link ok")
    test.eq(tty.width("e\204\129"), 1) -- e + combining acute
  end)

  test("hyperlinks are plain text without a terminal", function()
    test.eq(tty.hyperlink("https://www.lua.org", "Lua"), "Lua")
    test.eq(tty.hyperlink("https://www.lua.org"), "https://www.lua.org")
  end)
end)

test.describe("keys", function()
  test.each({
    { name = "characters, UTF-8 included", bytes = "añ€😀", keys = { "a", "ñ", "€", "😀" } },
    {
      name = "control keys",
      bytes = "\r\n\t\127\8\0\1\3\26",
      keys = { "enter", "enter", "tab", "backspace", "backspace", "ctrl+space",
        "ctrl+a", "ctrl+c", "ctrl+z" },
    },
    { name = "escape alone", bytes = "\27", keys = { "escape" } },
    { name = "arrows, CSI and SS3", bytes = "\27[A\27[B\27[C\27[D\27OA\27OD", keys = { "up", "down", "right", "left", "up", "left" } },
    { name = "home, end and editing keys", bytes = "\27[H\27[F\27[1~\27[4~\27[2~\27[3~\27[5~\27[6~", keys = { "home", "end", "home", "end", "insert", "delete", "pageup", "pagedown" } },
    { name = "function keys", bytes = "\27OP\27OS\27[15~\27[21~\27[24~", keys = { "f1", "f4", "f5", "f10", "f12" } },
    {
      name = "modifiers",
      bytes = "\27[1;5A\27[1;2C\27[3;3~\27[15;6~\27[Z",
      keys = { "ctrl+up", "shift+right", "alt+delete",
        "ctrl+shift+f5", "shift+tab" },
    },
    { name = "alt + a key", bytes = "\27x\27\1\27é", keys = { "alt+x", "alt+ctrl+a", "alt+é" } },
    { name = "an unknown sequence as it is", bytes = "\27[99~a", keys = { "\27[99~", "a" } },
  }, function(case)
    test.eq(tty.decode_keys(case.bytes), case.keys)
  end)
end)

test.describe("without a terminal", function()
  test("is_terminal, size", function()
    test.eq(tty.is_terminal(plain), false)
    test.eq(tty.is_terminal(plain:fd()), false)
    local cols, message, code = tty.size(plain)
    test.eq({ cols, code }, { nil, "not_terminal" })
    assert(message:find("not a terminal", 1, true), message)
    test.eq(tty.is_terminal(io.stdout), false)
    test.raises(function() tty.is_terminal("stdout") end, "stream expected")
  end)

  test("raw and read_key are not_terminal", function()
    local dir = assert(fs.temp_dir())
    assert(fs.write(dir .. "/s.lua", [[
local tty = require("@std.tty")
print(select(3, tty.raw(function() end)), select(3, tty.read_key()))
]]))
    local result = assert(process.run({ LUNA, "run", dir .. "/s.lua" }, { stdin = "null" }))
    test.eq(result.stdout, "not_terminal\tnot_terminal\n")
    fs.remove(dir, { recursive = true })
  end)
end)

test.describe("on a pseudo-terminal", function()
  local dir = assert(fs.temp_dir())
  local helper = dir .. "/pty_helper"
  local built = assert(process.run({ LUNA, "cc", "-O2", "-o", helper, "tests/std/tty_data/pty_helper.c" }))

  -- Runs source on a 100x30 pty; input is written and sig (a number)
  -- sent once the script writes "\1". -> output (CRLF as LF), status,
  -- termios ("same" or "changed").
  local function on_pty(source, input, sig)
    local script = dir .. "/script.lua"
    assert(fs.write(script, 'local tty = require("@std.tty")\nlocal signal = require("@std.signal")\n' .. source))
    assert(fs.exists(helper), "the pty helper did not build: " .. tostring(built.stderr))
    local result = assert(process.run({ helper, "100", "30", input or "", tostring(sig or 0), LUNA, "run", script },
      { timeout = 60, env = { TERM = "xterm" } }))
    local output, status, termios = result.stdout:match("^(.*)\n%-%-\nstatus=(%S+)\ntermios=(%S+)\n$")
    assert(output, result.stdout)
    return (output:gsub("\r\n", "\n")), status, termios
  end

  test("is_terminal and size", function()
    test.eq({ on_pty("print(tty.is_terminal(), tty.is_terminal(io.stdin), tty.size())") },
      { "true\ttrue\t100\t30\n", "exit:0", "same" })
  end)

  test("raw mode reads keys one by one, without echo, and restores the terminal", function()
    local output, status, termios = on_pty([[
local keys = tty.raw(function()
    io.write("\1"); io.stdout:flush()
    local keys = {}
    for i = 1, 4 do keys[i] = assert(tty.read_key({timeout = 10})) end
    return keys
end)
print(table.concat(keys, " "))
]], "a\27[A\3\27[1;5C")
    test.eq({ output, status, termios }, { "a up ctrl+c ctrl+right\n", "exit:0", "same" })
  end)

  -- macOS delivers what the master writes to the slave tens of milliseconds late (measured on both runners: the pieces
  -- written 5 ms apart reach the program 33 to 47 ms after each other, and read_key waits 30 ms for the rest of a
  -- sequence), so a cut that is joined elsewhere reaches it as keys of its own.
  local joins = require("@std.env").os == "macos" and function(name, fn)
    test.skip(name .. " (skipped on macOS: its pty delivers a second write 33 to 47 ms late)", fn)
  end or test
  joins("read_key joins a sequence that a read cut", function()
    local source = [[
local time = require("@std.time")
local gaps = {}
local keys = tty.raw(function()
    io.write("\1"); io.stdout:flush()
    local keys, last = {}, time.monotonic()
    for i = 1, 5 do
      keys[i] = assert(tty.read_key({timeout = 10}))
      local now = time.monotonic()
      gaps[i] = ("%.0f"):format((now - last) * 1000)
      last = now
    end
    return keys
end)
print(table.concat(keys, " "))
print("gaps in ms: " .. table.concat(gaps, " "))
]]
    -- "ESC [" then "D", "ESC" then "O" then "A", "ESC [ 1 ; 5" then "C", "ESC" then "[" then "C", and a letter.
    local script = dir .. "/split.lua"
    assert(fs.write(script, 'local tty = require("@std.tty")\n' .. source))
    local result = assert(process.run(
      { helper, "100", "30", "\27[|D\27|OA\27[1;5|C|\27|[|C|x", "0", LUNA, "run", script },
      { timeout = 60, env = { TERM = "xterm", PTY_PAUSE_MS = "5" } }))
    local output = result.stdout:match("^(.*)\n%-%-\n")
    local keys, gaps = output:gsub("\r\n", "\n"):match("^([^\n]*\n)(.*)$")
    -- (the gaps between the reads say whether a piece came late: a terminal that delays its input fails this test)
    test.eq(keys, "left up ctrl+right right x\n", gaps)
  end)

  test("a lone Escape is still a key", function()
    test.eq(
      { on_pty("print(tty.raw(function() io.write('\\1') io.stdout:flush() return tty.read_key({timeout = 10}) end))",
        "\27") }, { "escape\n", "exit:0", "same" })
  end)

  test("read_key times out", function()
    test.eq({ on_pty("print(select(3, tty.raw(function() return tty.read_key({timeout = 0.05}) end)))") },
      { "timeout\n", "exit:0", "same" })
  end)

  test("with @std.async, read_key in a task lets the others run", function()
    local output, status, termios = on_pty([[
local async = require("@std.async")
local ticks = 0
local ticker = async.spawn(function() while true do async.sleep(0.01) ticks = ticks + 1 end end)
local key, missing = tty.raw(function()
    io.write("\1"); io.stdout:flush()
    local key = async.spawn(function() return tty.read_key({timeout = 10}) end):wait()
    local missing = {async.spawn(function() return tty.read_key({timeout = 0.1}) end):wait()}
    return key, missing[3]
end)
ticker:cancel()
print(key, missing, ticks > 5)
]], "x")
    test.eq({ output, status, termios }, { "x\ttimeout\ttrue\n", "exit:0", "same" })
  end)

  test("the terminal is restored after an error", function()
    test.eq({ on_pty('print(pcall(tty.raw, function() error("boom", 0) end))') },
      { "false\tboom\n", "exit:0", "same" })
  end)

  test.each({
    { name = "TERM restores the terminal and ends the program", number = 15 },
    { name = "INT restores the terminal and ends the program", number = 2 },
    { name = "HUP restores the terminal and ends the program", number = 1 },
  }, function(case)
    local number = case.number
    local output, status, termios = on_pty([[
tty.raw(function()
    io.write("\1"); io.stdout:flush()
    while true do end
end)
]], "", number)
    test.eq({ output, status, termios }, { "", "signal:" .. number, "same" })
  end)

  test("a handler of the program still runs, after the terminal is restored", function()
    local output, status, termios = on_pty([[
signal.on("TERM", function() io.write("cleanup\n"); os.exit(3) end)
tty.raw(function()
    io.write("\1"); io.stdout:flush()
    while true do end
end)
]], "", 15)
    test.eq({ output, status, termios }, { "cleanup\n", "exit:3", "same" })
  end)

  test("on_resize", function()
    test.eq({ on_pty('tty.on_resize(function(c, r) print("resized", c, r) end)\nsignal.raise("WINCH")') },
      { "resized\t100\t30\n", "exit:0", "same" })
  end)

  test("styles and hyperlinks on a terminal", function()
    local output = on_pty([[
io.write(tty.colors(), " ", tty.hyperlink("https://x", "x"), " ", tty.style("s", {bold = true}), "\n")
]])
    test.eq(output, "16 \27]8;;https://x\27\\x\27]8;;\27\\ \27[1ms\27[0m\n")
  end)

  test("cursor position", function()
    -- The helper does not answer the terminal's queries: a timeout.
    test.eq({ on_pty("print(select(3, tty.cursor.position()))") }, { "\27[6ntimeout\n", "exit:0", "same" })
  end)

  fs.remove(dir, { recursive = true })
end)

plain:close()
fs.remove(plain_path)
