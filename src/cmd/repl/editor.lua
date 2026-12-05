-- The REPL's line editor (internals/specs/luna-repl.md), on @std.tty: raw mode, Emacs keys, the input redrawn
-- with luna's highlighter on every key, a bracket and its partner in bold, several lines, history by prefix and
-- Ctrl-R, bracketed paste. It waits for keys through the box, so the tasks the person started keep running
-- while they type, and what they print goes above the prompt.
--
-- Two halves. `Editor` is the text and the screen without any input or output (a key goes in, `render()` gives
-- the bytes that draw it): the tests drive it directly. `editor.read` is the loop on a terminal.
local color = require("@std.color")
local tty = require("@std.tty")
local highlight = require("luna.cmd.lib.highlight")
local t = require("luna.cmd.lib.i18n")
local complete = require("luna.cmd.repl.complete")

local editor = {}

local Editor = {}
Editor.__index = Editor

local PROMPT = "> "
local CONTINUE = "… "
local PROMPT_WIDTH = 2
local INDENT = "  "

-- Styles of what is not code, and of a bracket that has a partner (the kind's own, in bold).
local STYLES = {
  prompt = { bold = true },
  more = { dim = true },
  footer = { dim = true },
  normal = {},
}
for kind, style in pairs(highlight.styles) do STYLES[kind] = style end

local function bold_of(kind)
  local base = STYLES[kind] or {}
  local style = {}
  for key, value in pairs(base) do style[key] = value end
  style.bold = true
  return style
end

-- Text ---------------------------------------------------------------------------------------------------

-- The start of the character before byte `pos`, and of the one after it.
local function prev_char(text, pos)
  if pos <= 1 then return 1 end
  local at = pos - 1
  while at > 1 and text:byte(at) >= 0x80 and text:byte(at) < 0xC0 do at = at - 1 end
  return at
end

local function next_char(text, pos)
  if pos > #text then return #text + 1 end
  local b = text:byte(pos)
  local size = b >= 0xF0 and 4 or b >= 0xE0 and 3 or b >= 0xC0 and 2 or 1
  return math.min(pos + size, #text + 1)
end

local function line_start(text, pos)
  local at = pos - 1
  while at >= 1 and text:sub(at, at) ~= "\n" do at = at - 1 end
  return at + 1
end

local function line_end(text, pos)
  return (text:find("\n", pos, true)) or #text + 1
end

local function is_word(ch)
  return ch:find("^[%w_\128-\255]") ~= nil
end

-- A key's text when it is a character to insert (not a control, not a named key).
local function printable(key)
  if #key == 0 then return nil end
  local b = key:byte(1)
  if b < 32 or b == 127 then return nil end
  if #key > 1 and b < 0x80 then return nil end -- named keys: "left", "ctrl+a"…
  return key
end

---A new editor.
---@param opts? {history?: string[], width?: integer, depth?: integer} the entries of earlier sessions (oldest first), the terminal's columns (80) and the colors' depth (0: none)
---@return table editor
function editor.new(opts)
  opts = opts or {}
  return setmetatable({
    text = "",
    pos = 1, -- the byte the cursor is before
    history = opts.history or {},
    width = opts.width or 80,
    depth = opts.depth or 0,
    kill = "",
    cursor_row = 0, -- the row of the cursor, from the first row of what is drawn
    rows = 0,
  }, Editor)
end

---The text the person sees: the entry, or the one a search found.
function Editor:shown()
  local search = self.search
  if search then return search.found and self.history[search.found] or search.saved end
  return self.text
end

function Editor:insert(text)
  self.text = self.text:sub(1, self.pos - 1) .. text .. self.text:sub(self.pos)
  self.pos = self.pos + #text
end

function Editor:erase(from, to)
  self.text = self.text:sub(1, from - 1) .. self.text:sub(to)
  self.pos = from
end

local function word_back(text, pos, whole)
  local at = pos
  local function in_word(i)
    local ch = text:sub(i, i)
    if whole then return not ch:find("%s") end
    return is_word(ch)
  end
  while at > 1 and not in_word(at - 1) do at = at - 1 end
  while at > 1 and in_word(at - 1) do at = at - 1 end
  return at
end

local function word_forward(text, pos)
  local at = pos
  while at <= #text and not is_word(text:sub(at, at)) do at = at + 1 end
  while at <= #text and is_word(text:sub(at, at)) do at = at + 1 end
  return at
end

-- Kills `from..to-1` into the kill ring.
function Editor:cut(from, to)
  if to <= from then return end
  self.kill = self.text:sub(from, to - 1)
  self:erase(from, to)
end

-- The column of byte `pos` within its line, in characters.
local function column_of(text, pos)
  local start = line_start(text, pos)
  local n, at = 0, start
  while at < pos do
    at = next_char(text, at)
    n = n + 1
  end
  return n
end

local function at_column(text, start, column)
  local at = start
  local stop = line_end(text, start)
  for _ = 1, column do
    if at >= stop then break end
    at = next_char(text, at)
  end
  return at
end

-- Up and Down within a multi-line text: to the same column of the line above or below. False at an edge.
function Editor:move_line(direction)
  local text, pos = self.text, self.pos
  local start = line_start(text, pos)
  if direction < 0 then
    if start == 1 then return false end
    local column = column_of(text, pos)
    self.pos = at_column(text, line_start(text, start - 1), column)
  else
    local stop = line_end(text, pos)
    if stop > #text then return false end
    local column = column_of(text, pos)
    self.pos = at_column(text, stop + 1, column)
  end
  return true
end

-- History by prefix: what was typed up to the cursor when the walk began.
function Editor:walk(direction)
  local nav = self.nav
  if not nav then
    nav = { prefix = self.text:sub(1, self.pos - 1), index = #self.history + 1, live = self.text, live_pos = self.pos }
    self.nav = nav
  end
  local from, to = nav.index + direction, direction < 0 and 1 or #self.history
  for i = from, to, direction do
    local entry = self.history[i]
    if entry:sub(1, #nav.prefix) == nav.prefix and entry ~= self.text then
      nav.index = i
      self.text, self.pos = entry, #entry + 1
      return
    end
  end
  if direction > 0 then
    nav.index = #self.history + 1
    self.text, self.pos = nav.live, nav.live_pos
  end
end

---A multi-line paste, as one insertion: line breaks stay, a tab is two spaces, other controls go.
---@param text string
function Editor:paste(text)
  local clean = text:gsub("\r\n", "\n"):gsub("\r", "\n"):gsub("\t", INDENT):gsub("[%z\1-\9\11-\31\127]", "")
  self.nav = nil
  self:insert(clean)
end

-- Searching (Ctrl-R) -----------------------------------------------------------------------------------

local function find_entry(history, query, from)
  if query == "" then return nil end
  for i = from, 1, -1 do
    if history[i]:find(query, 1, true) then return i end
  end
end

function Editor:search_key(key)
  local search = self.search
  if key == "ctrl+r" then
    search.found = find_entry(self.history, search.query, (search.found or #self.history + 1) - 1) or search.found
  elseif key == "backspace" then
    search.query = search.query:sub(1, prev_char(search.query, #search.query + 1) - 1)
    search.found = find_entry(self.history, search.query, #self.history)
  elseif key == "escape" or key == "ctrl+g" or key == "ctrl+c" then
    self.search = nil
  elseif key == "enter" then
    self:end_search()
  elseif printable(key) then
    search.query = search.query .. key
    search.found = find_entry(self.history, search.query, #self.history)
  else
    self:end_search()
    return self:key(key)
  end
end

-- The match becomes the text; the search is over.
function Editor:end_search()
  local search = self.search
  self.search = nil
  if search.found then
    self.text = self.history[search.found]
    self.pos = #self.text + 1
  end
end

-- Keys -------------------------------------------------------------------------------------------------

local MOTION_KEYS = { up = true, down = true, ["ctrl+p"] = true, ["ctrl+n"] = true }

---Applies a key (a name of @std.tty: a character, `left`, `ctrl+a`, `alt+b`…). Returns what the loop must
---do: `"enter"` (the person asks to run the input), `"eof"` (Ctrl-D on an empty input), `"clear"` (the input
---was cleared), `"screen"` (Ctrl-L) or `"newline"` (a line was added); nil for the rest.
---@param key string
---@return string? action
function Editor:key(key)
  if self.search then return self:search_key(key) end
  if not MOTION_KEYS[key] then self.nav = nil end
  local text, pos = self.text, self.pos
  if key == "left" or key == "ctrl+b" then
    self.pos = prev_char(text, pos)
  elseif key == "right" or key == "ctrl+f" then
    self.pos = next_char(text, pos)
  elseif key == "home" or key == "ctrl+a" then
    self.pos = line_start(text, pos)
  elseif key == "end" or key == "ctrl+e" then
    self.pos = line_end(text, pos)
  elseif key == "alt+b" or key == "ctrl+left" then
    self.pos = word_back(text, pos)
  elseif key == "alt+f" or key == "ctrl+right" then
    self.pos = word_forward(text, pos)
  elseif key == "backspace" then
    if pos > 1 then self:erase(prev_char(text, pos), pos) end
  elseif key == "delete" then
    if pos <= #text then self:erase(pos, next_char(text, pos)) end
  elseif key == "ctrl+d" then
    if text == "" then return "eof" end
    if pos <= #text then self:erase(pos, next_char(text, pos)) end
  elseif key == "ctrl+w" then
    self:cut(word_back(text, pos, true), pos)
  elseif key == "alt+backspace" then
    self:cut(word_back(text, pos), pos)
  elseif key == "alt+d" then
    self:cut(pos, word_forward(text, pos))
  elseif key == "ctrl+u" then
    local start = line_start(text, pos)
    if start == pos and pos > 1 then start = pos - 1 end
    self:cut(start, pos)
  elseif key == "ctrl+k" then
    local stop = line_end(text, pos)
    if stop == pos and pos <= #text then stop = pos + 1 end
    self:cut(pos, stop)
  elseif key == "ctrl+y" then
    self:insert(self.kill)
  elseif key == "ctrl+c" then
    self.text, self.pos = "", 1
    return "clear"
  elseif key == "ctrl+l" then
    return "screen"
  elseif key == "ctrl+r" then
    self.search = { query = "", saved = text }
  elseif key == "up" or key == "ctrl+p" then
    if not self.nav and self:move_line(-1) then return end
    self:walk(-1)
  elseif key == "down" or key == "ctrl+n" then
    if not self.nav and self:move_line(1) then return end
    self:walk(1)
  elseif key == "enter" then
    return "enter"
  elseif key == "alt+enter" then
    self:newline()
    return "newline"
  elseif key == "tab" then
    -- Completion is the next step; for now a tab indents.
    if text:sub(line_start(text, pos), pos - 1):find("^%s*$") then self:insert(INDENT) end
  else
    local ch = printable(key)
    if ch then self:insert(ch) end
  end
end

-- A new line at the cursor, indented by what is open before it.
function Editor:newline()
  local before = self.text:sub(1, self.pos - 1)
  self:insert("\n" .. INDENT:rep(complete.depth(before)))
end

---What Enter does with the text: `"run"` (it is whole, or a mistake that Lua will name), `"more"` (it
---ends too early: a line was added, indented) or `"empty"`. An empty line after a line of an input that is
---still open runs what is there anyway.
---@return "run"|"more"|"empty" action
function Editor:accept()
  local kind = complete.check(self.text)
  if kind == "empty" then return "empty" end
  if kind ~= "incomplete" then return "run" end
  local last = self.text:match("([^\n]*)$")
  if self.text:find("\n", 1, true) and last:find("^%s*$") then return "run" end
  self.pos = #self.text + 1
  self:newline()
  return "more"
end

-- The screen --------------------------------------------------------------------------------------------

---The rows the editor draws at `width` columns, and where the cursor is: `{rows = {{segments, width}…},
---cursor = {row, column}}` with rows and columns from 0; a segment is `{style, text}`.
---@param width? integer
---@return table layout
function Editor:layout(width)
  width = math.max(width or self.width, 4)
  local text = self:shown()
  local first, second
  if not self.search then first, second = complete.match(text, self.pos) end
  local rows, row = {}, { segments = {}, width = 0 }
  local function finish()
    rows[#rows + 1] = row
    row = { segments = {}, width = 0 }
  end
  local function add(style, piece, columns)
    if row.width + columns > width then finish() end
    local last = row.segments[#row.segments]
    if last and last[1] == style then
      last[2] = last[2] .. piece
    else
      row.segments[#row.segments + 1] = { style, piece }
    end
    row.width = row.width + columns
  end
  local cursor
  local function place()
    if row.width >= width then finish() end
    cursor = { #rows, row.width }
  end
  add("prompt", PROMPT, PROMPT_WIDTH)
  local byte = 1
  for _, token in ipairs(highlight.tokens(text)) do
    local kind, chunk = token[1], token[2]
    local at = 1
    while at <= #chunk do
      local following = next_char(chunk, at)
      local ch = chunk:sub(at, following - 1)
      if ch == "\n" then
        if byte == self.pos and not self.search then place() end
        finish()
        add("more", CONTINUE, PROMPT_WIDTH)
      else
        local columns = tty.width(ch) or 1
        if row.width + columns > width then finish() end
        if byte == self.pos and not self.search then cursor = { #rows, row.width } end
        local style = kind
        if byte == first or byte == second then
          style = kind .. "!"
          STYLES[style] = STYLES[style] or bold_of(kind)
        end
        add(style, ch, columns)
      end
      byte = byte + #ch
      at = following
    end
  end
  if self.search then
    finish()
    local query = self.search.query
    local label = ("(%s) '%s': "):format(self.search.found and t("search") or t("no match"), query)
    add("footer", label, tty.width(label) or #label)
    cursor = { #rows, row.width }
  elseif not cursor then
    place()
  end
  finish()
  return { rows = rows, cursor = cursor }
end

local function paint_segments(row, depth)
  local out = {}
  for _, segment in ipairs(row.segments) do
    local style = STYLES[segment[1]]
    if depth > 0 and style and next(style) then
      out[#out + 1] = color.paint(segment[2], style, depth)
    else
      out[#out + 1] = segment[2]
    end
  end
  return table.concat(out)
end

---The bytes that draw the editor where it was drawn before (or where the cursor is, the first time):
---back to the first row, the rest of the screen erased, the rows, the cursor placed. Remembers where the
---cursor ended for the next call.
---@return string bytes
function Editor:render()
  local layout = self:layout()
  local out = {}
  if self.cursor_row > 0 then out[#out + 1] = ("\27[%dA"):format(self.cursor_row) end
  out[#out + 1] = "\r\27[J"
  for i, row in ipairs(layout.rows) do
    out[#out + 1] = paint_segments(row, self.depth)
    if i < #layout.rows then out[#out + 1] = "\r\n" end
  end
  local up = #layout.rows - 1 - layout.cursor[1]
  if up > 0 then out[#out + 1] = ("\27[%dA"):format(up) end
  out[#out + 1] = "\r"
  if layout.cursor[2] > 0 then out[#out + 1] = ("\27[%dC"):format(layout.cursor[2]) end
  self.cursor_row = layout.cursor[1]
  self.rows = #layout.rows
  return table.concat(out)
end

---The bytes that leave the editor drawn and the cursor below it, at the start of a new line.
---@return string bytes
function Editor:finish()
  local down = self.rows - 1 - self.cursor_row
  self.cursor_row = 0
  return (down > 0 and ("\27[%dB"):format(down) or "") .. "\r\n"
end

-- The terminal ------------------------------------------------------------------------------------------

local function columns_of(out)
  return (tty.size(out)) or 80
end

---Reads one entry on the terminal: raw mode, keys, redraws. `opts.session` is the REPL's session: the keys
---are waited for through its box, so its tasks run meanwhile, and what they print goes above the prompt.
---Returns the entry's text, or `nil` at the end of the input (Ctrl-D on an empty input).
---@param opts {session: table, history: string[], out?: file*}
---@return string? text
function editor.read(opts)
  local out = opts.out or io.stdout
  local session = opts.session
  local api = session.api
  local ed = editor.new({ history = opts.history, width = columns_of(out), depth = tty.colors(out) })
  local result
  local function draw()
    out:write(ed:render())
    out:flush()
    api.arm(ed.cursor_row)
  end
  local previous
  local ok, message = tty.raw(function()
    out:write("\27[?2004h")
    draw()
    previous = tty.on_resize(function(columns)
      ed.width = columns
      draw()
    end)
    -- Tasks the last entry left run while the person types: with some alive, a tick looks at what they printed.
    local alive = (api.status() or {}).alive or 0
    while true do
      local key, _, code = tty.read_key({ timeout = 0 })
      if not key then
        if code ~= "timeout" then break end -- the input ended
        -- Nothing typed: the box's tasks run until a key arrives, and a tick later we look at what they
        -- printed (the agent erased the editor before the first print, so it is drawn again below it).
        local readable, _, wait_code = session.box:wait_readable(0, alive > 0 and 0.1 or nil)
        if not readable and wait_code ~= "timeout" then break end
        local status = api.status()
        alive = status and status.alive or 0
        if status and status.printed then
          ed.cursor_row = 0
          if status.last and status.last ~= "\n" then out:write("\r\n") end
          draw()
        end
      else
        if key == "\27[200~" then
          local pasted = {}
          while true do
            local piece = tty.read_key({ timeout = 2 })
            if not piece or piece == "\27[201~" then break end
            if piece == "enter" then
              pasted[#pasted + 1] = "\n"
            elseif piece == "tab" then
              pasted[#pasted + 1] = INDENT
            elseif printable(piece) then
              pasted[#pasted + 1] = piece
            end
          end
          ed:paste(table.concat(pasted))
          draw()
        else
          local action = ed:key(key)
          if action == "enter" then
            local what = ed:accept()
            if what == "run" then
              result = ed.text
              break
            elseif what == "empty" then
              result = ""
              break
            end
          elseif action == "eof" then
            break
          elseif action == "screen" then
            out:write("\27[H\27[2J")
            ed.cursor_row = 0
          end
          draw()
        end
      end
    end
    api.disarm()
    out:write(ed:finish(), "\27[?2004l")
    out:flush()
    return true
  end)
  if previous then require("@std.signal").restore("WINCH", previous) end
  if not ok then error(message or "luna repl: the terminal cannot be read", 0) end
  return result
end

return editor
