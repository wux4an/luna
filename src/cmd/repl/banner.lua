-- The REPL's welcome and goodbye on a terminal (internals/specs/luna-repl.md, decision 27): a plaque after the
-- one that went to the Moon, with today's moon in its frame, and a farewell. Pure but for `today`, the one place
-- that asks for the date (a test fixes it with LUNA_REPL_DATE=YYYY-MM-DD).
local color = require("@std.color")
local tty = require("@std.tty")
local t = require("luna.cmd.lib.i18n")

local banner = {}

-- A new moon: 2000-01-06 18:14 UTC; the synodic month in days.
local NEW_MOON = 947182440
local SYNODIC = 29.530588853

banner.glyphs = { "🌑", "🌒", "🌓", "🌔", "🌕", "🌖", "🌗", "🌘" }

local STYLES = {
  frame = { dim = true },
  accent = { fg = "blue", bold = true },
}

-- Days since 1970-01-01 of a civil date (Howard Hinnant's algorithm).
local function days_from_civil(year, month, day)
  if month <= 2 then year = year - 1 end
  local era = math.floor(year / 400)
  local yoe = year - era * 400
  local doy = math.floor((153 * (month + (month > 2 and -3 or 9)) + 2) / 5) + day - 1
  local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
  return era * 146097 + doe - 719468
end

---The moment the banner is for, in seconds: the real time, or noon UTC of the date in `LUNA_REPL_DATE`.
---@return integer epoch
function banner.today()
  local fixed = os.getenv("LUNA_REPL_DATE")
  local year, month, day = (fixed or ""):match("^(%d+)-(%d+)-(%d+)$")
  if year then return days_from_civil(tonumber(year), tonumber(month), tonumber(day)) * 86400 + 43200 end
  return os.time()
end

---The phase of the moon at `epoch` (seconds, UTC): 1 to 8 (new, waxing crescent, first quarter, waxing gibbous,
---full, waning gibbous, last quarter, waning crescent) and its glyph.
---@param epoch integer
---@return integer phase
---@return string glyph
function banner.phase(epoch)
  local age = ((epoch - NEW_MOON) / 86400) % SYNODIC
  local index = math.floor(age / SYNODIC * 8 + 0.5) % 8 + 1
  return index, banner.glyphs[index]
end

-- The years since the landing when `epoch` is July 20, else nil.
local function anniversary(epoch)
  local date = os.date("!*t", epoch)
  if date.month == 7 and date.day == 20 and date.year > 1969 then return date.year - 1969 end
end

local function width(text)
  return tty.width(text) or #text
end

local function paint(text, style, depth)
  if depth > 0 then return color.paint(text, STYLES[style], depth) end
  return text
end

---The one-line welcome.
---@param opts {version: string, depth: integer}
---@return string text ending with a line break
function banner.line(opts)
  return paint(t("luna {version} · Lua 5.1 · :help for help", { version = opts.version }), "frame", 0) .. "\n"
end

---The plaque's lines, centred and framed, as `{text, style}` rows: nil when there is no room for it at `columns`.
local function plaque(opts)
  local lines = {
    t("July 20, 1969 A.D."),
    t("Here Men from the Planet Earth"),
    t("First set Foot upon the Moon"),
    t("We came in Peace for all Mankind"),
  }
  local _, glyph = banner.phase(opts.epoch)
  local years = anniversary(opts.epoch)
  local top = glyph .. (years and (" " .. t("{years} years ago today", { years = years })) or "")
  local label = t("luna {version} · Lua 5.1", { version = opts.version })
  local widest = 0
  for _, line in ipairs(lines) do widest = math.max(widest, width(line)) end
  local inner = math.max(widest + 6, width(top) + 6, width(label) + 6, 38)
  if inner + 2 > opts.columns then return nil end
  local rows = {}
  local function bar(count) return ("─"):rep(math.max(count, 0)) end
  rows[#rows + 1] = { { "╭─ ", "frame" }, { top, "frame" }, { " " .. bar(inner - width(top) - 3) .. "╮", "frame" } }
  for _, line in ipairs(lines) do
    local space = inner - width(line)
    local left = math.floor(space / 2)
    rows[#rows + 1] = { { "│" .. (" "):rep(left) .. line .. (" "):rep(space - left) .. "│", "frame" } }
  end
  rows[#rows + 1] = {
    { "╰" .. bar(inner - width(label) - 3) .. " ", "frame" },
    { label, "accent" },
    { " ─╯", "frame" },
  }
  return rows
end

---The welcome on a terminal of `columns` and colour `depth`: the framed plaque, then a dim line with the help;
---the one-line banner when the terminal is too narrow or has no colour.
---@param opts {version: string, columns: integer, depth: integer, epoch?: integer}
---@return string text ending with a line break
function banner.welcome(opts)
  local plain = os.getenv("LUNA_REPL_BANNER") == "line"
  local rows = not plain and opts.depth > 0 and plaque({
    version = opts.version,
    columns = opts.columns,
    epoch = opts.epoch or banner.today(),
  }) or nil
  if not rows then return banner.line(opts) end
  local out = {}
  for _, row in ipairs(rows) do
    local parts = {}
    for _, piece in ipairs(row) do parts[#parts + 1] = paint(piece[1], piece[2], opts.depth) end
    out[#out + 1] = table.concat(parts) .. "\n"
  end
  out[#out + 1] = paint("  " .. t(":help for help · Ctrl-D to leave"), "frame", opts.depth) .. "\n"
  return table.concat(out)
end

---The goodbye, after a session whose last entry went well (`failed` false) or did not.
---@param opts {depth: integer, failed?: boolean}
---@return string text ending with a line break
function banner.goodbye(opts)
  local text = opts.failed and t("Houston, we had a problem. Safe travels, astronaut.")
    or t("Mission complete. Safe travels, astronaut.")
  return paint(text, "accent", opts.depth) .. "\n"
end

return banner
