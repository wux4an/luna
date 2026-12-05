-- How the REPL shows what an entry gave (internals/specs/luna-repl.md): the results, as the agent inspected
-- them in the box, and the errors in luna's style (`luna.cmd.diagnostics.render`), with the REPL's own
-- frames cut from the traceback. Pure: strings in, strings out.
local fmt = require("@std.fmt")
local utf8 = require("@std.utf8")
local classify = require("luna.cmd.diagnostics.classify")
local render = require("luna.cmd.diagnostics.render")
local t = require("luna.cmd.lib.i18n")

local show = {}

-- The widest line of a text, in terminal columns.
local function widest(text)
  local most = 0
  for line in text:gmatch("[^\n]+") do
    most = math.max(most, utf8.width(line) or #line)
  end
  return most
end

---The text of an entry's results: the values separated by tabs, as `print` separates them; one list of
---records as a table when it fits `width` columns. Nothing (`""`) when there are no values.
---@param result {values: {text: string, rows: string[][]?, name: string?}[]}
---@param opts? {width?: integer, docs?: table} `docs:get(name)` gives a documented function's signature and summary
---@return string text without a final line break
function show.values(result, opts)
  local values = result.values
  if #values == 0 then return "" end
  local width = opts and opts.width or 80
  if #values == 1 and values[1].rows then
    local drawn = fmt.table(values[1].rows, { header = true })
    if widest(drawn) <= width then return (drawn:gsub("\n$", "")) end
  end
  local texts = {}
  for i, value in ipairs(values) do
    texts[i] = value.text
    local entry = value.name and opts and opts.docs and opts.docs:get(value.name)
    if entry and entry.kind == "function" then
      local summary = entry.summary and entry.summary ~= "" and "   " .. entry.summary or ""
      texts[i] = ("function: %s%s%s"):format(value.name, entry.sig or "", summary)
    end
  end
  return table.concat(texts, "\t")
end

-- The part of a traceback that belongs to the entry: the frames of the agent and of the box's own code
-- (boot.lua), wherever they are in it, are the REPL's.
local function entry_frames(traceback)
  local lines = {}
  for line in (traceback or ""):gmatch("[^\n]+") do
    if not line:find("repl.agent:", 1, true) and not line:find("sandbox/internal/boot.lua", 1, true) then
      lines[#lines + 1] = line
    end
  end
  while #lines > 0 and (lines[#lines] == "\t[C]: ?" or lines[#lines] == "\t(tail call): ?") do lines[#lines] = nil end
  return lines
end

-- What a message says on a terminal: a control character is written as `\xNN` (an escape sequence in an
-- error message must not move the cursor or clear the screen), except the line break and the tab.
local function safe(text)
  text = text:gsub("[%z\1-\8\11-\31\127]", function(c) return ("\\x%02X"):format(c:byte()) end)
  return (text:gsub("\194([\128-\159])", function(c) return ("\\xC2\\x%02X"):format(c:byte()) end))
end

-- A message that is not text (an error value that crossed as a table).
local function text_of(message)
  if message == nil then return t("(error without a message)") end
  if type(message) == "string" then return message end
  if type(message) == "table" then return fmt.inspect(message, { depth = 3, max_items = 20 }) end
  return tostring(message)
end

local function entry_lines(entry)
  local lines = {}
  for line in (entry:gsub("\r\n", "\n") .. "\n"):gmatch("([^\n]*)\n") do lines[#lines + 1] = safe(line) end
  return lines
end

-- The diagnostic of a message that has a place in the entry (`repl:2: …`).
local function diagnostic(info, entry, syntax)
  local lines = entry_lines(entry)
  local item = {
    level = "error",
    code = info.code,
    message = info.text,
    notes = { ("`luna --explain %s`"):format(info.code) },
  }
  if info.file == "repl" and info.line and lines[info.line] then
    item.file, item.line, item.lines = "repl", info.line, lines
    local near = info.text:match("near '(.-)'")
    local line = lines[info.line]
    if near == "<eof>" then
      item.column = #line + 1
    elseif near and near ~= "" then
      local at = line:find(near, 1, true)
      if at then item.column, item.end_column = at, at + #near - 1 end
    end
    if syntax and not item.column then item.column = (line:find("%S")) or 1 end
  elseif info.file and info.file ~= "repl" and info.line then
    -- A module or a file the session loaded: its place, and its line when the file is where the chunk says.
    item.file, item.line = info.file, info.line
  end
  return item
end

---A failed entry as the terminal shows it. `message` is what the box gave (a string with its traceback, or
---an error value that crossed as data), `code` the box's code (`syntax`, `runtime`, `interrupted`, `memory`…)
---and `entry` the text that ran, for the source line.
---@param message any
---@param code string
---@param entry string
---@param opts? {depth?: integer}
---@return string text ending with a line break
function show.failure(message, code, entry, opts)
  opts = opts or {}
  if code == "interrupted" then return t("interrupted") .. "\n" end
  local text = safe(text_of(message))
  local syntax = code == "syntax"
  local info = classify.error(text, syntax)
  if not info then
    return render.pretty({ level = "error", message = text }, { depth = opts.depth })
  end
  local item = diagnostic(info, entry, syntax)
  local out = { render.pretty(item, { depth = opts.depth, display = item.file == "repl" and "repl" or nil }) }
  if not syntax then
    local frames = entry_frames(info.traceback)
    if #frames > 0 then out[#out + 1] = "stack traceback:\n" .. table.concat(frames, "\n") .. "\n" end
  end
  return table.concat(out)
end

return show
