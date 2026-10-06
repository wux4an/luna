-- @std.tty: terminals (docs/specs/std-tty.md). Whether a stream is a
-- terminal and its size, the color policy and styles, raw mode that is
-- always restored, keys, cursor and screen, hyperlinks. termios, sizes and
-- reads are in the core (@std.tty.native); the rest is here.
local core = require("@std.tty.native")
local signal = require("@std.signal")
local utf8 = require("@std.utf8")

---@class std.tty
local tty = {}

---A stream: `io.stdout` and the other io files, an `@std.fs` file, or a
---descriptor number. Functions default to stdout, `read_key` to stdin.
---@alias std.tty.stream file*|std.fs.file|integer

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

---Whether the stream is a terminal.
---
---```lua
---if tty.is_terminal(io.stdout) then print(tty.style("ok", {fg = "green"})) end
---```
---@param stream? std.tty.stream
---@return boolean
function tty.is_terminal(stream)
    return core.isatty(fd_of(stream, 1, "is_terminal"))
end

---Columns and rows of the terminal.
---
---```lua
---local cols, rows = assert(tty.size())
---```
---@param stream? std.tty.stream
---@return integer|nil columns
---@return integer|string rows (or the message of an error)
---@return string? code `"not_terminal"`
function tty.size(stream)
    return core.size(fd_of(stream, 1, "size"))
end

---Calls `fn(columns, rows)` when the terminal is resized (SIGWINCH,
---through @std.signal); returns the previous disposition of WINCH.
---
---```lua
---tty.on_resize(function(cols, rows) redraw(cols, rows) end)
---```
---@param fn fun(columns: integer, rows: integer)
---@return std.signal.disposition previous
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

local DEPTHS = {["0"] = 0, ["1"] = 16, ["2"] = 256, ["3"] = 16777216}

---The color depth to use on a stream: 0 (no color), 16, 256 or 16777216.
---`NO_COLOR` (not empty) turns colors off and `FORCE_COLOR` (not empty)
---forces them (`0`–`3` choose the depth); otherwise there are colors
---only on a terminal, as deep as `COLORTERM` and `TERM` say. `env` is a
---table to read the variables from instead of the environment.
---
---```lua
---if tty.colors() >= 256 then … end
---```
---@param stream? std.tty.stream
---@param env? table<string, string>
---@return integer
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

-- Styles --------------------------------------------------------------------

local NAMES = {black = 0, red = 1, green = 2, yellow = 3, blue = 4, magenta = 5, cyan = 6, white = 7, gray = 8,
               grey = 8, bright_black = 8, bright_red = 9, bright_green = 10, bright_yellow = 11, bright_blue = 12,
               bright_magenta = 13, bright_cyan = 14, bright_white = 15}
local ATTRIBUTES = {{"bold", 1}, {"dim", 2}, {"italic", 3}, {"underline", 4}, {"inverse", 7}, {"strike", 9}}
local SPEC_KEYS = {fg = true, bg = true, bold = true, dim = true, italic = true, underline = true, inverse = true,
                   strike = true, depth = true}

-- xterm's default palette for the 16 colors, to downsample to them.
local PALETTE = {{0, 0, 0}, {205, 0, 0}, {0, 205, 0}, {205, 205, 0}, {0, 0, 238}, {205, 0, 205}, {0, 205, 205},
                 {229, 229, 229}, {127, 127, 127}, {255, 0, 0}, {0, 255, 0}, {255, 255, 0}, {92, 92, 255},
                 {255, 0, 255}, {0, 255, 255}, {255, 255, 255}}
local CUBE = {0, 95, 135, 175, 215, 255}

-- The RGB of a 256-color index.
local function rgb_of(index)
    if index < 16 then
        local c = PALETTE[index + 1]
        return c[1], c[2], c[3]
    elseif index < 232 then
        index = index - 16
        return CUBE[math.floor(index / 36) + 1], CUBE[math.floor(index / 6) % 6 + 1], CUBE[index % 6 + 1]
    end
    local level = 8 + (index - 232) * 10
    return level, level, level
end

local function nearest16(r, g, b)
    local best, best_distance = 0, math.huge
    for i, c in ipairs(PALETTE) do
        local distance = (r - c[1]) ^ 2 + (g - c[2]) ^ 2 + (b - c[3]) ^ 2
        if distance < best_distance then
            best, best_distance = i - 1, distance
        end
    end
    return best
end

-- The nearest 256-color index (the cube or the gray ramp).
local function nearest256(r, g, b)
    local function level(v)
        if v < 48 then return 0 elseif v < 115 then return 1 end
        return math.floor((v - 35) / 40)
    end
    local ri, gi, bi = level(r), level(g), level(b)
    local cube = 16 + 36 * ri + 6 * gi + bi
    local cr, cg, cb = CUBE[ri + 1], CUBE[gi + 1], CUBE[bi + 1]
    local average = (r + g + b) / 3
    local gray = average > 238 and 23 or math.max(0, math.floor((average - 3) / 10))
    local gv = 8 + gray * 10
    local cube_distance = (r - cr) ^ 2 + (g - cg) ^ 2 + (b - cb) ^ 2
    local gray_distance = (r - gv) ^ 2 + (g - gv) ^ 2 + (b - gv) ^ 2
    return gray_distance < cube_distance and 232 + gray or cube
end

-- The SGR parameters of a color for a depth; background when bg.
local function color_codes(color, depth, bg, func)
    local base = bg and 40 or 30
    local kind = type(color)
    if kind == "string" and NAMES[color] then
        local index = NAMES[color]
        return tostring(index < 8 and base + index or base + 60 + index - 8)
    end
    local r, g, b, index
    if kind == "number" and color >= 0 and color <= 255 and color % 1 == 0 then
        index = color
    elseif kind == "string" and color:match("^#%x%x%x%x%x%x$") then
        r, g, b = tonumber(color:sub(2, 3), 16), tonumber(color:sub(4, 5), 16), tonumber(color:sub(6, 7), 16)
    else
        error(("%s: invalid color %s"):format(func, tostring(color)), 4)
    end
    if depth >= 16777216 and r then
        return ("%d;2;%d;%d;%d"):format(base + 8, r, g, b)
    end
    if depth >= 256 then
        return ("%d;5;%d"):format(base + 8, index or nearest256(r, g, b))
    end
    if index and index < 16 then
        return tostring(index < 8 and base + index or base + 60 + index - 8)
    end
    if index then
        r, g, b = rgb_of(index)
    end
    local nearest = nearest16(r, g, b)
    return tostring(nearest < 8 and base + nearest or base + 60 + nearest - 8)
end

---Text with a style: `fg` and `bg` (a name such as `"red"` or
---`"bright_blue"`, 0–255, or `"#rrggbb"`, downsampled to the depth) and
---`bold`, `dim`, `italic`, `underline`, `inverse`, `strike`. `depth`
---defaults to `tty.colors()`; at 0 the text is returned as it is. Styles
---can be nested.
---
---```lua
---print(tty.style("error", {fg = "red", bold = true}))
---```
---@param text string
---@param spec {fg?: string|integer, bg?: string|integer, bold?: boolean, dim?: boolean, italic?: boolean, underline?: boolean, inverse?: boolean, strike?: boolean, depth?: integer}
---@return string
function tty.style(text, spec)
    if type(text) ~= "string" then
        error(("bad argument #1 to 'style' (string expected, got %s)"):format(type(text)), 2)
    end
    if type(spec) ~= "table" then
        error(("bad argument #2 to 'style' (table expected, got %s)"):format(type(spec)), 2)
    end
    for key in pairs(spec) do
        if not SPEC_KEYS[key] then
            error(("tty.style: unknown key '%s'"):format(tostring(key)), 2)
        end
    end
    local depth = spec.depth or tty.colors()
    if depth == 0 then
        return text
    end
    local codes = {}
    for _, attribute in ipairs(ATTRIBUTES) do
        if spec[attribute[1]] then codes[#codes + 1] = tostring(attribute[2]) end
    end
    if spec.fg ~= nil then codes[#codes + 1] = color_codes(spec.fg, depth, false, "tty.style") end
    if spec.bg ~= nil then codes[#codes + 1] = color_codes(spec.bg, depth, true, "tty.style") end
    if #codes == 0 then
        return text
    end
    local open = "\27[" .. table.concat(codes, ";") .. "m"
    -- A nested style ends with a reset: this style starts again after it.
    return open .. text:gsub("\27%[0m", "\27[0m" .. open) .. "\27[0m"
end

---The text without terminal escape sequences (CSI and OSC).
---
---```lua
---print(tty.strip(tty.style("x", {bold = true, depth = 16}))) --> x
---```
---@param text string
---@return string
function tty.strip(text)
    if type(text) ~= "string" then
        error(("bad argument #1 to 'strip' (string expected, got %s)"):format(type(text)), 2)
    end
    text = text:gsub("\27%][^\7\27]*\7", ""):gsub("\27%][^\7\27]*\27\\", "")
    return (text:gsub("\27%[[\48-\63]*[\32-\47]*[\64-\126]", ""))
end

---The width of the text on a terminal, in columns (escapes take none;
---wide characters such as CJK and emoji take two).
---
---```lua
---print(tty.width("日本")) --> 4
---```
---@param text string
---@return integer
function tty.width(text)
    return utf8.width(tty.strip(text))
end

-- Raw mode and keys ---------------------------------------------------------

local raw_depth = 0
local queue = {}

---Runs `fn` with the terminal on stdin in raw mode (keys arrive one by
---one, without echo; Ctrl-C is a key) and restores it when `fn` returns
---or raises, or the process gets INT, TERM or HUP (then the signal does
---what it did before). On TSTP the terminal is restored while stopped.
---Returns what `fn` returns; without a terminal, `nil, message,
---"not_terminal"`.
---
---```lua
---tty.raw(function()
---    repeat local key = tty.read_key() until key == "q" or key == "ctrl+c"
---end)
---```
---@param fn fun(): ...
---@return any ...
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
    for _, name in ipairs({"INT", "TERM", "HUP"}) do previous[name] = signal.on(name, on_end) end
    previous.TSTP = signal.on("TSTP", on_stop)
    local ok, err = core.makeraw(0)
    if not ok then
        leave()
        return nil, err
    end
    raw_depth = 1
    local results = {pcall(fn)}
    leave()
    if not results[1] then
        error(results[2], 0)
    end
    return unpack(results, 2, table.maxn(results))
end

local CSI_KEYS = {A = "up", B = "down", C = "right", D = "left", H = "home", F = "end", P = "f1", Q = "f2", R = "f3",
                  S = "f4", Z = "shift+tab"}
local TILDE_KEYS = {["1"] = "home", ["2"] = "insert", ["3"] = "delete", ["4"] = "end", ["5"] = "pageup",
                    ["6"] = "pagedown", ["7"] = "home", ["8"] = "end", ["11"] = "f1", ["12"] = "f2", ["13"] = "f3",
                    ["14"] = "f4", ["15"] = "f5", ["17"] = "f6", ["18"] = "f7", ["19"] = "f8", ["20"] = "f9",
                    ["21"] = "f10", ["23"] = "f11", ["24"] = "f12"}
local MODIFIERS = {["2"] = "shift+", ["3"] = "alt+", ["4"] = "alt+shift+", ["5"] = "ctrl+", ["6"] = "ctrl+shift+",
                   ["7"] = "ctrl+alt+", ["8"] = "ctrl+alt+shift+"}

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

---The keys in a sequence of bytes as a terminal sends them: characters
---(UTF-8), and names: `enter`, `tab`, `backspace`, `escape`, `up`, `down`,
---`left`, `right`, `home`, `end`, `insert`, `delete`, `pageup`,
---`pagedown`, `f1`–`f12`, `shift+tab`, `ctrl+<letter>`, `alt+<key>`, and
---modifiers on the others (`ctrl+up`, `shift+f5`). An unknown escape
---sequence is returned as it is.
---
---```lua
---print(table.concat(tty.decode_keys("a\27[A\3"), " ")) --> a up ctrl+c
---```
---@param bytes string
---@return string[]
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

---Waits for one key on stdin (see `decode_keys`). `opts.timeout` limits
---the wait, in seconds. Use it inside `tty.raw` (otherwise the terminal
---delivers whole lines).
---
---```lua
---local key, _, code = tty.read_key({timeout = 1})
---if code == "timeout" then … end
---```
---@param opts? {timeout?: number}
---@return string|nil key
---@return string? message
---@return string? code `"timeout"`, `"not_terminal"`, `"closed"` (end of input)
function tty.read_key(opts)
    opts = opts or {}
    if #queue > 0 then
        return table.remove(queue, 1)
    end
    if not core.isatty(0) then
        return nil, "tty.read_key: descriptor 0 is not a terminal", "not_terminal"
    end
    local timeout = opts.timeout and math.floor(opts.timeout * 1000 + 0.5) or -1
    local bytes, message, code = core.read(0, timeout)
    if bytes == false then
        return nil, "tty.read_key: timeout", "timeout"
    elseif not bytes then
        return nil, message, code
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

---Cursor control (escape sequences written to stdout).
---@class std.tty.cursor
tty.cursor = {}

---Moves the cursor to a column and row (1-based).
---
---```lua
---tty.cursor.move(1, 1)
---```
---@param col integer
---@param row integer
function tty.cursor.move(col, row)
    write(("\27[%d;%dH"):format(count(row, "move"), count(col, "move")))
end
---@param n? integer
function tty.cursor.up(n) write(("\27[%dA"):format(count(n, "up"))) end
---@param n? integer
function tty.cursor.down(n) write(("\27[%dB"):format(count(n, "down"))) end
---@param n? integer
function tty.cursor.right(n) write(("\27[%dC"):format(count(n, "right"))) end
---@param n? integer
function tty.cursor.left(n) write(("\27[%dD"):format(count(n, "left"))) end
function tty.cursor.hide() write("\27[?25l") end
function tty.cursor.show() write("\27[?25h") end
function tty.cursor.save() write("\27" .. "7") end
function tty.cursor.restore() write("\27" .. "8") end

---Asks the terminal where the cursor is: column and row, or `nil,
---message, code` (`"not_terminal"`, or `"timeout"` after a second
---without an answer).
---
---```lua
---local col, row = tty.cursor.position()
---```
---@return integer|nil col
---@return integer|string row (or the message of an error)
---@return string? code
function tty.cursor.position()
    local results = {tty.raw(function()
        write("\27[6n")
        local buffer = ""
        while true do
            local bytes = core.read(0, 1000)
            if not bytes then
                return nil, "tty.cursor.position: no answer from the terminal", "timeout"
            end
            buffer = buffer .. bytes
            local row, col = buffer:match("\27%[(%d+);(%d+)R")
            if row then
                return tonumber(col), tonumber(row)
            end
        end
    end)}
    return unpack(results, 1, 3)
end

---Screen control (escape sequences written to stdout).
---@class std.tty.screen
tty.screen = {}

---Clears the screen and moves the cursor home.
function tty.screen.clear() write("\27[2J\27[H") end
---Clears the line the cursor is on.
function tty.screen.clear_line() write("\27[2K\r") end

---Runs `fn` on the alternate screen (as full-screen programs do) and
---comes back to the normal one, with its content, even if `fn` raises.
---
---```lua
---tty.screen.alternate(function() draw(); tty.read_key() end)
---```
---@param fn fun(): ...
---@return any ...
function tty.screen.alternate(fn)
    write("\27[?1049h")
    local results = {pcall(fn)}
    write("\27[?1049l")
    if not results[1] then
        error(results[2], 0)
    end
    return unpack(results, 2, table.maxn(results))
end

---A hyperlink (OSC 8) to `url` showing `text`, or `text` alone when the
---stream has no colors (`tty.colors`: not a terminal, `NO_COLOR`, `dumb`).
---
---```lua
---io.write(tty.hyperlink("https://www.lua.org", "Lua"), "\n")
---```
---@param url string
---@param text? string defaults to the url
---@param stream? std.tty.stream
---@return string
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
