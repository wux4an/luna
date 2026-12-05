-- The REPL's history (internals/specs/luna-repl.md): the entries typed in earlier sessions, in
-- `$XDG_STATE_HOME/luna/history` (`~/.local/state/luna/history`). One line per entry (a line break inside an
-- entry is `\n`, a backslash `\\`), mode 0600, appended as each entry is added so that two REPLs do not erase
-- each other's, and only the last 1000 are read. An entry that starts with a space is not kept, as in shells.
local fs = require("@std.fs")

local history = {}

local PRIVATE = 384 -- 0600
local LIMIT = 1000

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

---Opens the history: reads the last entries of the file (a long file is cut to the limit). Without a
---path the history lives in memory only.
---@param opts? {path?: string, limit?: integer, warn?: fun(message: string)} `warn` is called once, when the file cannot be written
---@return table history
function history.open(opts)
  opts = opts or {}
  local self = setmetatable({ path = opts.path, limit = opts.limit or LIMIT, warn = opts.warn, list = {} }, History)
  local text = opts.path and fs.read(opts.path)
  if text then
    local lines = {}
    for line in text:gmatch("([^\n]*)\n") do lines[#lines + 1] = line end
    local first = math.max(1, #lines - self.limit + 1)
    for i = first, #lines do self.list[#self.list + 1] = decode(lines[i]) end
    -- A file that has grown well past the limit is written again with what is kept.
    if #lines > self.limit * 3 / 2 then
      local kept = {}
      for i = first, #lines do kept[#kept + 1] = lines[i] end
      local _ = fs.write(opts.path, table.concat(kept, "\n") .. "\n", { atomic = true, mode = PRIVATE })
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
  if self.path and not self.failed then
    local ok, message = fs.append(self.path, encode(text) .. "\n", { parents = true, mode = PRIVATE })
    if not ok then
      self.failed = true
      if self.warn then self.warn(("%s: %s"):format(self.path, tostring(message))) end
    end
  end
  return true
end

return history
