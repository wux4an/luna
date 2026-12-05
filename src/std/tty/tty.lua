-- Terminal programs: whether a stream is a terminal and its size, colors that
-- follow the user's settings, raw mode, keys, the cursor and the screen, and
-- hyperlinks.
--
-- Styled text on a stream without colors is the plain text, so one program
-- can print to a file and to a terminal. [`raw`] restores the terminal however
-- its function ends, also on the signals `INT`, `TERM` and `HUP`. A call that
-- needs a terminal and finds none returns `nil, message, "not_terminal"`; a
-- wrong argument raises.
--
-- # Examples
--
-- ```lua
-- local tty = require("@std.tty")
-- local line = tty.style("saved", {fg = "green", bold = true, depth = 16})
-- line --> "\27[1;32msaved\27[0m"
-- tty.strip(line) --> "saved"
-- tty.width(line) --> 5
-- ```
--
-- # Topics
--
-- ## Terminals
-- - [`is_terminal`]
-- - [`size`]
-- - [`on_resize`]
-- - [`std.tty.stream`]
--
-- ## Colors and styles
-- - [`colors`]
-- - [`background`]
-- - [`style`]
-- - [`strip`]
-- - [`width`]
-- - [`hyperlink`]
--
-- ## Keys and raw mode
-- - [`raw`]
-- - [`read_key`]
-- - [`decode_keys`]
--
-- ## Cursor and screen
-- - [`cursor`]
-- - [`cursor.move`]
-- - [`cursor.up`]
-- - [`cursor.down`]
-- - [`cursor.left`]
-- - [`cursor.right`]
-- - [`cursor.hide`]
-- - [`cursor.show`]
-- - [`cursor.save`]
-- - [`cursor.restore`]
-- - [`cursor.position`]
-- - [`screen`]
-- - [`screen.clear`]
-- - [`screen.clear_line`]
-- - [`screen.alternate`]

-- Developer notes: a mixed module. Its core (src/std/tty/native.c,
-- @std.tty.native) reads termios, sizes and keys; colors and styles are
-- @std.color's, and widths are @std.utf8's. The spec is
-- internals/specs/std-tty.md.
local color = require("@std.color")
local signal = require("@std.signal")
local core = require("@std.tty.native")
local utf8 = require("@std.utf8")

---@class std.tty
local tty = {}

---A stream: `io.stdout` and the other io files, an `@std.fs` file, or a descriptor number.
---
---Functions use stdout when no stream is given; [`read_key`] and [`raw`] use stdin.
---@alias std.tty.stream
---| file* # an io file, such as `io.stdout`
---| std.fs.file # a file of `@std.fs`
---| integer # a descriptor number

local function fd_of(stream, default, func)
  if stream == nil then
    return default
  end
  local kind = type(stream)
  if kind == "number" then
    return stream
  end
  if kind == "table" or kind == "userdata" then
    local ok, fd = pcall(function() return stream:fd() end)
    if ok and type(fd) == "number" then
      return fd
    end
    ok, fd = pcall(core.fd, stream)
    if ok then
      return fd
    end
  end
  error(("bad argument #1 to '%s' (stream expected, got %s)"):format(func, kind), 3)
end

---Returns `true` if the stream is a terminal.
---
---Checks stdout when `stream` is nil. A regular file is never a terminal.
---
---# Examples
---
---```lua
---local file = assert(io.open("notes.txt", "w"))
---tty.is_terminal(file) --> false
---file:close()
---```
---@param stream? std.tty.stream the stream to check; stdout when nil
---@return boolean terminal
function tty.is_terminal(stream)
  return core.isatty(fd_of(stream, 1, "is_terminal"))
end

---Returns the columns and rows of the terminal of a stream.
---
---The size is read at each call. After a resize, [`on_resize`] reports the size again.
---
---# Examples
---
---```lua no-run
---local cols, rows = assert(tty.size())
---```
---
---A stream that is not a terminal has no size:
---
---```lua
---local file = assert(io.open("notes.txt", "w"))
---local cols, message, code = tty.size(file)
---code --> "not_terminal"
---file:close()
---```
---
---# Errors
---
---Returns `nil, message, code`:
---
---- `not_terminal`: the stream is not a terminal.
---@param stream? std.tty.stream the terminal to read; stdout when nil
---@return integer|nil columns the columns; nil on an error
---@return integer|string rows the rows, or the message of the error
---@return string? code `"not_terminal"` when the stream is not a terminal
function tty.size(stream)
  return core.size(fd_of(stream, 1, "size"))
end

---Calls `fn` with the size at each resize; returns the previous `WINCH` disposition.
---
---It is set through [`@std.signal`]: the handler it replaces is the one returned, and
---[`@std.signal`]'s `restore` brings it back.
---
---# Examples
---
---```lua no-run
---tty.on_resize(function(cols, rows)
---  print("the terminal is now " .. cols .. " by " .. rows)
---end)
---```
---
---# Raises
---
---Raises if `fn` is not a function.
---
---# Notes
---
---- Raises inside an `async.thread`: signals belong to the program's main state.
---@param fn fun(columns: integer, rows: integer) runs with the size at each resize
---@return std.signal.disposition previous the `WINCH` disposition that it replaced
function tty.on_resize(fn)
  if type(fn) ~= "function" then
    error(("bad argument #1 to 'on_resize' (function expected, got %s)"):format(type(fn)), 2)
  end
  return signal.on("WINCH", function()
    local cols, rows = core.size(1)
    if not cols then
      cols, rows = core.size(2)
    end
    if cols then
      fn(cols, rows)
    end
  end)
end

-- Color policy -------------------------------------------------------------

local DEPTHS = { ["0"] = 0, ["1"] = 16, ["2"] = 256, ["3"] = 16777216 }

---Returns the color depth of a stream: 0 (none), 16, 256 or 16777216.
---
---`NO_COLOR` turns colors off unless `FORCE_COLOR` is set. `FORCE_COLOR` forces them: `0` to `3` choose
---the depth, and another value keeps the detected depth, at least 16. Without them, only a terminal
---has colors, as deep as `COLORTERM` and `TERM` say.
---
---# Examples
---
---```lua
---tty.colors(io.stdout, {FORCE_COLOR = "2"}) --> 256
---```
---
---`NO_COLOR` turns colors off, even on a terminal:
---
---```lua
---tty.colors(io.stdout, {NO_COLOR = "1", TERM = "xterm-256color"}) --> 0
---```
---@param stream? std.tty.stream the stream; stdout when nil
---@param env? table<string, string> the variables to read, instead of the environment
---@return integer depth 0, 16, 256 or 16777216
function tty.colors(stream, env)
  local fd = fd_of(stream, 1, "colors")
  local function get(name)
    local value
    if env then value = env[name] else value = os.getenv(name) end
    return value ~= "" and value or nil
  end
  local term, colorterm = get("TERM") or "", (get("COLORTERM") or ""):lower()
  local detected = 0
  if colorterm == "truecolor" or colorterm == "24bit" then
    detected = 16777216
  elseif term:find("256color", 1, true) then
    detected = 256
  elseif term ~= "dumb" and (term:find("^xterm") or term:find("^screen") or term:find("^tmux") or term:find("^vt100")
      or term:find("^vt220") or term:find("^rxvt") or term:find("color") or term:find("ansi") or term:find("^linux")
      or term:find("^cygwin") or term:find("^alacritty") or term:find("^foot") or term:find("^kitty")
      or term:find("^wezterm") or colorterm ~= "") then
    detected = 16
  end
  local force = get("FORCE_COLOR")
  if force then
    return DEPTHS[force] or math.max(detected, 16)
  end
  if get("NO_COLOR") or not core.isatty(fd) then
    return 0
  end
  return detected
end

-- The terminal's background -------------------------------------------------

local background_cache -- "dark", "light" or false (unknown), once asked

-- "rgb:RRRR/GGGG/BBBB" (1–4 hex digits each) -> "dark" | "light" | nil
-- Reads what the terminal sent, as core.read (bytes, false on timeout, or
-- nil, message, code), waiting at most timeout_ms (-1: no limit). With
-- @std.async loaded (never required here), other tasks run meanwhile.
local function read_input(fd, timeout_ms)
  local async = package.loaded["@std.async"]
  if not async then return core.read(fd, timeout_ms) end
  local deadline = timeout_ms >= 0 and async.now() + timeout_ms / 1000 or nil
  while true do
    local left = deadline and math.max(0, deadline - async.now()) or nil
    local ready, _, code = async.readable(fd, left)
    if not ready then
      if code == "timeout" then return false end
      return core.read(fd, left and math.floor(left * 1000 + 0.5) or -1) -- the poller refused it
    end
    local bytes, message, read_code = core.read(fd, 0)
    if bytes ~= false then return bytes, message, read_code end
  end
end

local function background_of(answer)
  local r, g, b = answer:match("rgba?:(%x+)/(%x+)/(%x+)")
  if not r then return nil end
  local function channel(hex) return tonumber(hex, 16) / (16 ^ #hex - 1) * 255 end
  return color.rgb(channel(r), channel(g), channel(b)):is_dark() and "dark" or "light"
end

-- COLORFGBG ("15;0", "default;default;0"): the last number is the
-- background; 0–6 and 8 are dark (rxvt's convention).
local function background_from_env(getenv)
  local value = getenv("COLORFGBG")
  local last = value and tonumber(value:match("(%d+)%s*$"))
  if not last then return nil end
  return (last <= 6 or last == 8) and "dark" or "light"
end

---The options of [`background`].
---@class std.tty.background_options
---@field timeout? number seconds to wait for the terminal's answer (default `0.1`)
---@field refresh? boolean ask the terminal again, instead of keeping its answer (default `false`)
---@field env? table<string, string> the variables to read, instead of the environment; nothing is kept then

---Returns `"dark"` or `"light"` for the terminal's background, or `nil` when it is unknown.
---
---With stdin and stdout on a terminal, the terminal is asked (OSC 11), and a cursor position request
---follows, so a terminal that does not answer ends the wait at once. Otherwise `COLORFGBG` gives the
---answer. The answer is kept for the process; `refresh` asks again.
---
---# Examples
---
---`COLORFGBG` names the background by its last number: `0` to `6` and `8` are dark.
---
---```lua
---tty.background({env = {COLORFGBG = "15;0"}}) --> "dark"
---tty.background({env = {COLORFGBG = "0;15"}}) --> "light"
---```
---
---Choose an accent color for the background:
---
---```lua no-run
---local accent = tty.background() == "light" and "#005f87" or "#5fd7ff"
---```
---@param opts? std.tty.background_options
---@return "dark"|"light"|nil background
function tty.background(opts)
  opts = opts or {}
  if background_cache ~= nil and not opts.refresh and not opts.env then
    return background_cache or nil
  end
  local getenv = opts.env and function(name) return opts.env[name] end or os.getenv
  local result
  if not opts.env and core.isatty(0) and core.isatty(1) then
    local timeout = math.floor((opts.timeout or 0.1) * 1000 + 0.5)
    result = tty.raw(function()
      io.stdout:write("\27]11;?\27\\\27[6n")
      io.stdout:flush()
      local buffer = ""
      for _ = 1, 16 do
        local bytes = read_input(0, timeout)
        if not bytes then break end
        buffer = buffer .. bytes
        if buffer:find("\27%[%d+;%d+R") then break end
      end
      return background_of(buffer)
    end)
  end
  result = result or background_from_env(getenv)
  if not opts.env then background_cache = result or false end
  return result
end

-- Styles --------------------------------------------------------------------

---The style that [`style`] applies. Every field is optional; a missing one is off.
---@class std.tty.style_spec
---@field fg? string|integer|std.color.Color the text color: a name such as `"red"`, 0–255, `"#rrggbb"` or a color of @std.color
---@field bg? string|integer|std.color.Color the background color, in the same forms as `fg`
---@field bold? boolean bold text (default `false`)
---@field dim? boolean dim text (default `false`)
---@field italic? boolean italic text (default `false`)
---@field underline? boolean underlined text (default `false`)
---@field inverse? boolean text with its foreground and background swapped (default `false`)
---@field strike? boolean struck-through text (default `false`)
---@field depth? integer the color depth: 0, 16, 256 or 16777216 (default `tty.colors()` of stdout)

---Returns `text` with a style: colors, and bold, dim, italic, underline, inverse or strike.
---
---`fg` and `bg` take a name such as `"bright_blue"`, a number from 0 to 255, a `"#rrggbb"` string,
---or any color that @std.color reads. Colors fit the depth. A style ends with the text, and styles nest.
---
---# Examples
---
---```lua
---tty.style("error", {fg = "red", bold = true, depth = 16}) --> "\27[1;31merror\27[0m"
---```
---
---At depth 0 the text comes back as it is:
---
---```lua
---tty.style("error", {fg = "red", depth = 0}) --> "error"
---```
---
---# Raises
---
---Raises if `text` is not a string, if `spec` is not a table, if a color is not valid, or if `spec` has
---a key that is not one of its fields.
---
---@param text string
---@param spec std.tty.style_spec
---@return string styled the text with its escape sequences
function tty.style(text, spec)
  if type(text) ~= "string" then
    error(("bad argument #1 to 'style' (string expected, got %s)"):format(type(text)), 2)
  end
  if type(spec) ~= "table" then
    error(("bad argument #2 to 'style' (table expected, got %s)"):format(type(spec)), 2)
  end
  return color._paint(text, spec, spec.depth or tty.colors(), "tty.style")
end

---Returns the text without its terminal escape sequences (CSI and OSC).
---
---# Examples
---
---```lua
---tty.strip(tty.style("x", {bold = true, depth = 16})) --> "x"
---```
---
---# Raises
---
---Raises if `text` is not a string.
---@param text string
---@return string plain the text with no escape sequences
function tty.strip(text)
  if type(text) ~= "string" then
    error(("bad argument #1 to 'strip' (string expected, got %s)"):format(type(text)), 2)
  end
  text = text:gsub("\27%][^\7\27]*\7", ""):gsub("\27%][^\7\27]*\27\\", "")
  return (text:gsub("\27%[[\48-\63]*[\32-\47]*[\64-\126]", ""))
end

---Returns the width of the text on a terminal, in columns.
---
---Escape sequences take no columns. Wide characters, such as CJK ideographs and emoji, take two.
---
---# Examples
---
---```lua
---tty.width("日本") --> 4
---```
---
---Escape sequences take no columns:
---
---```lua
---tty.width(tty.style("ok", {bold = true, depth = 16})) --> 2
---```
---
---# Errors
---
---Returns `nil, message, code` for text that is not UTF-8:
---
---- `invalid`: the text has a byte that is not UTF-8.
---
---```lua
---local columns, message, code = tty.width("\255")
---code --> "invalid"
---```
---@param text string
---@return integer? columns the width; nil for text that is not UTF-8
---@return string? message why the text is not UTF-8
---@return string? code `"invalid"`
function tty.width(text)
  return utf8.width(tty.strip(text))
end

-- Raw mode and keys ---------------------------------------------------------

local raw_depth = 0
local queue = {}

---Runs `fn` with stdin in raw mode, and restores the terminal when `fn` ends.
---
---In raw mode, keys arrive one by one without echo, and `ctrl+c` is a key, not a signal. Output keeps
---its processing, so `print` still starts a line. The terminal is restored when `fn` returns or
---raises, and when the process gets `INT`, `TERM` or `HUP`: the signal then does what it did before.
---On `TSTP`, the terminal is restored while the process is stopped.
---
---# Examples
---
---```lua no-run
---tty.raw(function()
---  repeat
---    local key = assert(tty.read_key())
---  until key == "q" or key == "ctrl+c"
---end)
---```
---
---# Errors
---
---Returns `nil, message, code` when stdin is not a terminal, and runs nothing:
---
---- `not_terminal`: stdin is not a terminal.
---
---# Raises
---
---Raises if `fn` is not a function.
---
---# Notes
---
---- Raises inside an `async.thread`: signals belong to the program's main state.
---@param fn fun(): ...
---@return any ... what `fn` returns
function tty.raw(fn)
  if type(fn) ~= "function" then
    error(("bad argument #1 to 'raw' (function expected, got %s)"):format(type(fn)), 2)
  end
  if raw_depth > 0 then
    return fn()
  end
  local saved, message, code = core.getattr(0)
  if not saved then
    return nil, message, code
  end
  local previous = {}
  local function leave()
    core.setattr(0, saved)
    for name, disposition in pairs(previous) do signal.restore(name, disposition) end
    previous = {}
    raw_depth = 0
  end
  local function on_end(name)
    leave()
    signal.raise(name) -- what it did before: often, end the process
  end
  local function on_stop()
    core.setattr(0, saved)
    local before = signal.default("TSTP")
    signal.raise("TSTP") -- stopped here until CONT
    signal.restore("TSTP", before)
    core.makeraw(0)
  end
  for _, name in ipairs({ "INT", "TERM", "HUP" }) do previous[name] = signal.on(name, on_end) end
  previous.TSTP = signal.on("TSTP", on_stop)
  local ok, err = core.makeraw(0)
  if not ok then
    leave()
    return nil, err
  end
  raw_depth = 1
  local results = { pcall(fn) }
  leave()
  if not results[1] then
    error(results[2], 0)
  end
  return unpack(results, 2, table.maxn(results))
end

local CSI_KEYS = {
  A = "up",
  B = "down",
  C = "right",
  D = "left",
  H = "home",
  F = "end",
  P = "f1",
  Q = "f2",
  R = "f3",
  S = "f4",
  Z = "shift+tab",
}
local TILDE_KEYS = {
  ["1"] = "home",
  ["2"] = "insert",
  ["3"] = "delete",
  ["4"] = "end",
  ["5"] = "pageup",
  ["6"] = "pagedown",
  ["7"] = "home",
  ["8"] = "end",
  ["11"] = "f1",
  ["12"] = "f2",
  ["13"] = "f3",
  ["14"] = "f4",
  ["15"] = "f5",
  ["17"] = "f6",
  ["18"] = "f7",
  ["19"] = "f8",
  ["20"] = "f9",
  ["21"] = "f10",
  ["23"] = "f11",
  ["24"] = "f12",
}
local MODIFIERS = {
  ["2"] = "shift+",
  ["3"] = "alt+",
  ["4"] = "alt+shift+",
  ["5"] = "ctrl+",
  ["6"] = "ctrl+shift+",
  ["7"] = "ctrl+alt+",
  ["8"] = "ctrl+alt+shift+",
}

-- One key at position i of bytes -> name, next position.
local function decode_one(bytes, i)
  local b = bytes:byte(i)
  if b == 27 then
    local rest = bytes:sub(i + 1)
    if rest == "" then
      return "escape", i + 1
    end
    -- CSI: ESC [ parameters final, and SS3: ESC O final.
    local params, final = rest:match("^%[([%d;]*)([A-Za-z~])")
    if params then
      local length = 2 + #params + 1
      local first, modifier = params:match("^(%d*);?(%d*)$")
      local name = final == "~" and TILDE_KEYS[first] or final ~= "~" and CSI_KEYS[final]
      if name then
        return (MODIFIERS[modifier] or "") .. name, i + length
      end
      return "\27" .. rest:sub(1, length - 1), i + length
    end
    local ss3 = rest:match("^O([A-DFHPQRS])")
    if ss3 then
      return CSI_KEYS[ss3], i + 3
    end
    -- ESC then a key: alt+key.
    local key, next_i = decode_one(bytes, i + 1)
    if key == "escape" then
      return "escape", i + 1
    end
    return "alt+" .. key, next_i
  end
  if b == 13 or b == 10 then return "enter", i + 1 end
  if b == 9 then return "tab", i + 1 end
  if b == 127 or b == 8 then return "backspace", i + 1 end
  if b == 0 then return "ctrl+space", i + 1 end
  if b < 32 then return "ctrl+" .. string.char(b + 96), i + 1 end
  -- A character, UTF-8 included (an invalid byte alone).
  local length = b >= 0xF0 and 4 or b >= 0xE0 and 3 or b >= 0xC0 and 2 or 1
  return bytes:sub(i, i + length - 1), i + length
end

---Returns the keys in a string of bytes, named as [`read_key`] names them.
---
---Characters come back as they are, UTF-8 included. A sequence that no name fits comes back unchanged.
---
---# Examples
---
---```lua
---tty.decode_keys("a\27[A\3") --> {"a", "up", "ctrl+c"}
---```
---
---A modifier names the key: `\27[1;5C` is `ctrl+right`:
---
---```lua
---tty.decode_keys("\27[1;5C") --> {"ctrl+right"}
---```
---
---# Raises
---
---Raises if `bytes` is not a string.
---@param bytes string the bytes that a terminal sent
---@return string[] keys
function tty.decode_keys(bytes)
  if type(bytes) ~= "string" then
    error(("bad argument #1 to 'decode_keys' (string expected, got %s)"):format(type(bytes)), 2)
  end
  local keys, i = {}, 1
  while i <= #bytes do
    keys[#keys + 1], i = decode_one(bytes, i)
  end
  return keys
end

-- Does the text end in the start of an escape sequence (ESC, ESC [ and digits, ESC O)? A terminal sends a
-- sequence in one write, but a read may return it cut in two.
local function ends_unfinished(bytes)
  local at = bytes:match(".*()\27")
  if not at then return false end
  local tail = bytes:sub(at)
  return tail == "\27" or tail == "\27O" or tail:find("^\27%[[%d;]*$") ~= nil
end

local SEQUENCE_WAIT_MS = 30 -- how long the rest of a cut sequence is waited for

---The options of [`read_key`].
---@class std.tty.read_options
---@field timeout? number seconds to wait for a key; waits without a limit when nil

---Waits for one key on stdin and returns its name.
---
---A character comes back as it is; other keys have names (see [`decode_keys`]). Keys that arrive
---together are queued and returned one by one. Inside [`raw`], pass `timeout`: otherwise the terminal
---delivers whole lines.
---
---# Examples
---
---```lua no-run
---local key, message, code = tty.read_key({timeout = 1})
---if code == "timeout" then print("no key in one second") end
---```
---
---# Errors
---
---Returns `nil, message, code`:
---
---- `timeout`: no key came within `timeout` seconds.
---- `not_terminal`: stdin is not a terminal.
---- `closed`: the input has ended.
---
---# Notes
---
---- Waits through [`@std.async`] when it is loaded: other tasks run meanwhile.
---- An escape sequence that a read cut (it ended with `ESC`, `ESC [` and digits, or `ESC O`) is completed with
---  one more read of up to 30 ms before it is decoded, so the Escape key itself comes back 30 ms late.
---@param opts? std.tty.read_options
---@return string? key the key's name
---@return string? message why there is no key
---@return string? code `"timeout"`, `"not_terminal"` or `"closed"`
function tty.read_key(opts)
  opts = opts or {}
  if #queue > 0 then
    return table.remove(queue, 1)
  end
  if not core.isatty(0) then
    return nil, "tty.read_key: descriptor 0 is not a terminal", "not_terminal"
  end
  local timeout = opts.timeout and math.floor(opts.timeout * 1000 + 0.5) or -1
  local bytes, message, code = read_input(0, timeout)
  if bytes == false then
    return nil, "tty.read_key: timeout", "timeout"
  elseif not bytes then
    return nil, message, code
  end
  -- A sequence cut by the read (ESC, then `[D`) is completed before it is decoded; a lone Escape key is the
  -- same bytes, so it costs the short wait.
  if ends_unfinished(bytes) then
    local parts = { bytes }
    repeat
      local more = read_input(0, SEQUENCE_WAIT_MS)
      if not more then break end
      parts[#parts + 1] = more
    until not ends_unfinished(table.concat(parts))
    bytes = table.concat(parts)
  end
  queue = tty.decode_keys(bytes)
  return table.remove(queue, 1)
end

-- Cursor and screen -----------------------------------------------------------

local function write(...)
  io.stdout:write(...)
  io.stdout:flush()
end

local function count(n, func)
  n = n == nil and 1 or n
  if type(n) ~= "number" or n < 0 or n % 1 ~= 0 then
    error(("bad argument #1 to '%s' (non-negative integer expected)"):format(func), 3)
  end
  return n
end

---Cursor control: escape sequences, written to stdout, that move and show the cursor.
---
---Each function writes to stdout and flushes it.
---@class std.tty.cursor
tty.cursor = {}

---Moves the cursor to a column and a row, counted from 1 at the top left.
---
---# Examples
---
---```lua no-run
---tty.cursor.move(1, 1)
---```
---
---# Raises
---
---Raises if `col` or `row` is not a non-negative integer. A nil one counts as 1.
---@param col integer the column
---@param row integer the row
function tty.cursor.move(col, row)
  write(("\27[%d;%dH"):format(count(row, "move"), count(col, "move")))
end

---Moves the cursor up `n` rows.
---
---# Examples
---
---```lua no-run
---tty.cursor.up(2)
---```
---
---# Raises
---
---Raises if `n` is not a non-negative integer.
---@param n? integer rows to move; 1 when nil
function tty.cursor.up(n) write(("\27[%dA"):format(count(n, "up"))) end

---Moves the cursor down `n` rows.
---
---# Examples
---
---```lua no-run
---tty.cursor.down(2)
---```
---
---# Raises
---
---Raises if `n` is not a non-negative integer.
---@param n? integer rows to move; 1 when nil
function tty.cursor.down(n) write(("\27[%dB"):format(count(n, "down"))) end

---Moves the cursor right `n` columns.
---
---# Examples
---
---```lua no-run
---tty.cursor.right(4)
---```
---
---# Raises
---
---Raises if `n` is not a non-negative integer.
---@param n? integer columns to move; 1 when nil
function tty.cursor.right(n) write(("\27[%dC"):format(count(n, "right"))) end

---Moves the cursor left `n` columns.
---
---# Examples
---
---```lua no-run
---tty.cursor.left(4)
---```
---
---# Raises
---
---Raises if `n` is not a non-negative integer.
---@param n? integer columns to move; 1 when nil
function tty.cursor.left(n) write(("\27[%dD"):format(count(n, "left"))) end

---Hides the cursor until [`show`] shows it again.
---
---# Examples
---
---```lua no-run
---tty.cursor.hide()
---```
function tty.cursor.hide() write("\27[?25l") end

---Shows a cursor that [`hide`] hid.
---
---# Examples
---
---```lua no-run
---tty.cursor.show()
---```
function tty.cursor.show() write("\27[?25h") end

---Saves the cursor position, for [`restore`].
---
---# Examples
---
---```lua no-run
---tty.cursor.save()
---```
function tty.cursor.save() write("\27" .. "7") end

---Moves the cursor back to the position that [`save`] saved.
---
---# Examples
---
---```lua no-run
---tty.cursor.save()
---tty.cursor.move(1, 1)
---tty.cursor.restore() -- back where it was
---```
function tty.cursor.restore() write("\27" .. "8") end

---Asks the terminal where the cursor is: its column and row, counted from 1.
---
---The answer comes on stdin, so stdin must be a terminal. A terminal that does not answer within a
---second ends the wait with `timeout`.
---
---# Examples
---
---```lua no-run
---local col, row = assert(tty.cursor.position())
---```
---
---# Errors
---
---Returns `nil, message, code`:
---
---- `not_terminal`: stdin is not a terminal.
---- `timeout`: the terminal did not answer within a second.
---@return integer|nil col the column; nil on an error
---@return integer|string row the row, or the message of the error
---@return string? code `"not_terminal"` or `"timeout"`
function tty.cursor.position()
  local results = { tty.raw(function()
    write("\27[6n")
    local buffer = ""
    while true do
      local bytes = read_input(0, 1000)
      if not bytes then
        return nil, "tty.cursor.position: no answer from the terminal", "timeout"
      end
      buffer = buffer .. bytes
      local row, col = buffer:match("\27%[(%d+);(%d+)R")
      if row then
        return tonumber(col), tonumber(row)
      end
    end
  end) }
  return unpack(results, 1, 3)
end

---Screen control: escape sequences, written to stdout, that clear the screen or a line.
---
---Each function writes to stdout and flushes it.
---@class std.tty.screen
tty.screen = {}

---Clears the screen and moves the cursor to the top left.
---
---# Examples
---
---```lua no-run
---tty.screen.clear()
---```
function tty.screen.clear() write("\27[2J\27[H") end

---Clears the line that the cursor is on.
---
---# Examples
---
---```lua no-run
---tty.screen.clear_line()
---```
function tty.screen.clear_line() write("\27[2K\r") end

---Runs `fn` on the alternate screen, then returns to the normal one.
---
---The normal screen comes back with its content, also when `fn` raises.
---
---# Examples
---
---```lua no-run
---tty.screen.alternate(function()
---  tty.screen.clear()
---  print("the normal screen comes back after this")
---  assert(tty.read_key({timeout = 5}))
---end)
---```
---
---# Raises
---
---Raises the error of `fn`, after the normal screen is back.
---@param fn fun(): ...
---@return any ... what `fn` returns
function tty.screen.alternate(fn)
  write("\27[?1049h")
  local results = { pcall(fn) }
  write("\27[?1049l")
  if not results[1] then
    error(results[2], 0)
  end
  return unpack(results, 2, table.maxn(results))
end

---Returns a hyperlink (OSC 8) to `url` that shows `text`.
---
---The result is `text` alone on a stream without colors: a stream that is not a terminal, `NO_COLOR`
---set, or a `dumb` terminal.
---
---# Examples
---
---```lua
---local file = assert(io.open("notes.txt", "w"))
---tty.hyperlink("https://www.lua.org", "Lua", file) --> "Lua"
---file:close()
---```
---
---On a terminal, the text is a link that the terminal can open:
---
---```lua no-run
---io.write(tty.hyperlink("https://www.lua.org", "Lua"), "\n")
---```
---
---# Raises
---
---Raises if `url` is not a string.
---@param url string
---@param text? string the text to show; `url` when nil
---@param stream? std.tty.stream the stream that it is written to; stdout when nil
---@return string link
function tty.hyperlink(url, text, stream)
  if type(url) ~= "string" then
    error(("bad argument #1 to 'hyperlink' (string expected, got %s)"):format(type(url)), 2)
  end
  text = text or url
  if tty.colors(stream) == 0 then
    return text
  end
  return "\27]8;;" .. url .. "\27\\" .. text .. "\27]8;;\27\\"
end

return tty
