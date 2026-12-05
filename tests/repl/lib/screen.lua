-- A small terminal screen for the REPL's tests: what a terminal would show after the bytes a program wrote.
-- Enough of xterm for an editor: printable characters (wide ones take two cells, a full row waits to wrap),
-- CR, LF, BS, and the CSI sequences A B C D G H J K (the colors, modes and the rest are ignored).
local tty = require("@std.tty")

local Screen = {}
Screen.__index = Screen

---A blank screen of `cols` x `rows`.
function Screen.new(cols, rows)
  local self = setmetatable({ cols = cols, rows = rows, lines = {}, scrollback = {}, row = 1, col = 0, pending = false },
    Screen)
  for r = 1, rows do self.lines[r] = self:blank() end
  return self
end

function Screen:blank()
  local line = {}
  for c = 1, self.cols do line[c] = " " end
  return line
end

function Screen:scroll()
  self.scrollback[#self.scrollback + 1] = table.concat(table.remove(self.lines, 1)):gsub("%s+$", "")
  self.lines[self.rows] = self:blank()
end

function Screen:linefeed()
  if self.row == self.rows then
    self:scroll()
  else
    self.row = self.row + 1
  end
end

function Screen:put(ch)
  local width = tty.width(ch) or 1
  if self.pending or self.col + width > self.cols then
    self.col, self.pending = 0, false
    self:linefeed()
  end
  local line = self.lines[self.row]
  line[self.col + 1] = ch
  if width == 2 then line[self.col + 2] = "" end
  self.col = self.col + width
  if self.col >= self.cols then
    self.col, self.pending = self.cols - 1, true
  end
end

local function clear_from(line, from)
  for c = from, #line do line[c] = " " end
end

function Screen:csi(params, final)
  local n = tonumber(params:match("^(%d+)")) or 1
  local function clamp(v, low, high) return math.max(low, math.min(high, v)) end
  if final == "A" then
    self.row, self.pending = clamp(self.row - n, 1, self.rows), false
  elseif final == "B" then
    self.row, self.pending = clamp(self.row + n, 1, self.rows), false
  elseif final == "C" then
    self.col, self.pending = clamp(self.col + n, 0, self.cols - 1), false
  elseif final == "D" then
    self.col, self.pending = clamp(self.col - n, 0, self.cols - 1), false
  elseif final == "G" then
    self.col, self.pending = clamp(n - 1, 0, self.cols - 1), false
  elseif final == "H" then
    local r, c = params:match("^(%d*);?(%d*)$")
    self.row, self.col, self.pending = clamp(tonumber(r) or 1, 1, self.rows),
      clamp((tonumber(c) or 1) - 1, 0, self.cols - 1), false
  elseif final == "J" then
    local mode = tonumber(params) or 0
    if mode == 0 then
      clear_from(self.lines[self.row], self.col + 1)
      for r = self.row + 1, self.rows do self.lines[r] = self:blank() end
    elseif mode == 2 then
      for r = 1, self.rows do self.lines[r] = self:blank() end
    end
  elseif final == "K" then
    local mode = tonumber(params) or 0
    if mode == 0 then
      clear_from(self.lines[self.row], self.col + 1)
    elseif mode == 2 then
      self.lines[self.row] = self:blank()
    end
  end
end

---Feeds the bytes a program wrote.
function Screen:feed(bytes)
  self.pending_bytes = (self.pending_bytes or "") .. bytes
  local data, i = self.pending_bytes, 1
  while i <= #data do
    local b = data:byte(i)
    if b == 27 then
      local params, final = data:match("^%[([%d;?]*)([%a@])", i + 1)
      if params then
        self:csi(params, final)
        i = i + 1 + 1 + #params + 1
      elseif data:sub(i + 1, i + 1) == "7" or data:sub(i + 1, i + 1) == "8" then
        i = i + 2
      elseif i + 1 > #data or data:sub(i + 1):match("^%[[%d;?]*$") then
        break -- an unfinished sequence: wait for the rest
      else
        i = i + 2
      end
    elseif b == 13 then
      self.col, self.pending = 0, false
      i = i + 1
    elseif b == 10 then
      self:linefeed()
      i = i + 1
    elseif b == 8 then
      self.col, self.pending = math.max(0, self.col - 1), false
      i = i + 1
    elseif b < 32 or b == 127 then
      i = i + 1
    else
      local size = b >= 0xF0 and 4 or b >= 0xE0 and 3 or b >= 0xC0 and 2 or 1
      if i + size - 1 > #data then break end
      self:put(data:sub(i, i + size - 1))
      i = i + size
    end
  end
  self.pending_bytes = data:sub(i)
end

---The visible rows, without trailing spaces.
function Screen:rows_text()
  local out = {}
  for r = 1, self.rows do out[r] = (table.concat(self.lines[r]):gsub("%s+$", "")) end
  return out
end

---One visible row (from 1).
function Screen:row_text(r)
  return (table.concat(self.lines[r]):gsub("%s+$", ""))
end

---Everything that was written: the lines that scrolled off, then the visible rows.
function Screen:all()
  local out = { unpack(self.scrollback) }
  for _, line in ipairs(self:rows_text()) do out[#out + 1] = line end
  while #out > 0 and out[#out] == "" do out[#out] = nil end
  return out
end

---The cursor: row (from 1) and column (from 0), as a terminal reports it.
function Screen:cursor()
  return self.row, self.col
end

---The screen as text, with the cursor marked, for a failure message.
function Screen:dump()
  local rows = self:rows_text()
  while #rows > 0 and rows[#rows] == "" and #rows > self.row do rows[#rows] = nil end
  local out = {}
  for r, line in ipairs(rows) do out[#out + 1] = ("%2d|%s"):format(r, line) end
  return table.concat(out, "\n") .. ("\n(cursor: row %d, column %d)"):format(self.row, self.col)
end

return Screen
