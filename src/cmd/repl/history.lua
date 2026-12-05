-- The REPL's history (internals/specs/luna-repl.md): the entries typed in earlier sessions, in
-- `$XDG_STATE_HOME/luna/history` (`~/.local/state/luna/history`). One line per entry (a line break inside an
-- entry is `\n`, a backslash `\\`), mode 0600, appended as each entry is added so that two REPLs do not erase
-- each other's, and only the last 1000 are read. An entry that starts with a space is not kept, as in shells.
local fs = require("@std.fs")

local history = {}

local PRIVATE = 384 -- 0600
local LIMIT = 1000
local MAX_ENTRY = 64 * 1024 -- an entry longer than this (as it is written) stays in the session and is not kept
local WINDOW = 256 * 1024 -- the bytes read from the end of the file first
local MAX_WINDOW = 32 * 1024 * 1024 -- the most that is ever read of a file

---The history file for an environment (`os.getenv` by default): `$XDG_STATE_HOME/luna/history`, else
---`$HOME/.local/state/luna/history`; nil when neither is known.
---@param env? table<string, string> the variables to read, instead of the process's
---@return string? path
function history.path(env)
  local function get(name)
    local value
    if env then value = env[name] else value = os.getenv(name) end
    if value ~= "" then return value end
  end
  local state = get("XDG_STATE_HOME")
  if state then return state .. "/luna/history" end
  local home = get("HOME")
  if home then return home .. "/.local/state/luna/history" end
end

local function encode(text)
  return (text:gsub("\\", "\\\\"):gsub("\n", "\\n"))
end

local function decode(line)
  return (line:gsub("\\(.)", function(c)
    if c == "n" then return "\n" end
    if c == "\\" then return "\\" end
    return "\\" .. c
  end))
end

local History = {}
History.__index = History

-- The complete lines at the end of the file, at least `want` of them when the file has them (the window
-- grows from its end up to MAX_WINDOW), and whether they are all the file has. A last line with no line
-- break is a cut one (an append that did not finish) and is left.
local function tail_lines(path, want)
  local file = fs.open(path, "r")
  if not file then return nil end
  local size = file:seek(0, "end") or 0
  local window = WINDOW
  while true do
    local from = math.max(0, size - window)
    file:seek(from, "set")
    local parts, left = {}, size - from
    while left > 0 do
      local piece = file:read(left)
      if not piece or piece == "" then break end
      parts[#parts + 1] = piece
      left = left - #piece
    end
    local text = table.concat(parts)
    local whole = from == 0
    local start = 1
    if not whole then
      -- The first line is cut at the window's edge: it starts after the first line break.
      local newline = text:find("\n", 1, true)
      start = newline and newline + 1 or #text + 1
    end
    local lines = {}
    for line in text:sub(start):gmatch("([^\n]*)\n") do lines[#lines + 1] = line end
    if whole or #lines >= want or window >= MAX_WINDOW then
      file:close()
      return lines, whole
    end
    window = window * 4
  end
end

---Opens the history: reads the last entries of the file, from its end (a long file is cut to the limit, and
---never read whole) and makes it private to its user. Without a path the history lives in memory only.
---@param opts? {path?: string, limit?: integer, warn?: fun(message: string)} `warn` is called once, when the file cannot be written
---@return table history
function history.open(opts)
  opts = opts or {}
  local self = setmetatable({ path = opts.path, limit = opts.limit or LIMIT, warn = opts.warn, list = {} }, History)
  local lines, whole
  if opts.path then lines, whole = tail_lines(opts.path, self.limit * 3 / 2 + 1) end
  if lines then
    -- A file that others could read holds what the person typed: made private, as the file this program makes.
    local _ = fs.chmod(opts.path, PRIVATE)
    local kept = {}
    for _, line in ipairs(lines) do
      if #line <= MAX_ENTRY then kept[#kept + 1] = line end
    end
    local first = math.max(1, #kept - self.limit + 1)
    for i = first, #kept do self.list[#self.list + 1] = decode(kept[i]) end
    -- A file that has grown well past the limit is written again with what is kept.
    if #lines > self.limit * 3 / 2 or not whole then
      local rest = {}
      for i = first, #kept do rest[#rest + 1] = kept[i] end
      local _ = fs.write(opts.path, table.concat(rest, "\n") .. (#rest > 0 and "\n" or ""),
        { atomic = true, mode = PRIVATE })
    end
  end
  return self
end

---The entries, oldest first.
---@return string[]
function History:entries()
  return { unpack(self.list) }
end

---Adds an entry (appended to the file at once). Returns whether it was kept: not a blank entry, not one that
---starts with a space, not the same as the last one.
---@param text string
---@return boolean kept
function History:add(text)
  if text:find("^%s*$") or text:find("^[ \t]") then return false end
  if self.list[#self.list] == text then return false end
  self.list[#self.list + 1] = text
  if #self.list > self.limit then table.remove(self.list, 1) end
  local line = encode(text)
  if self.path and not self.failed and #line <= MAX_ENTRY then
    local ok, message = fs.append(self.path, line .. "\n", { parents = true, mode = PRIVATE })
    if not ok then
      self.failed = true
      if self.warn then self.warn(("%s: %s"):format(self.path, tostring(message))) end
    end
  end
  return true
end

return history
