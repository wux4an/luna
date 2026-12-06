-- `build.summary{…}` (internals/specs/build-output.md): what a build script says it made, checked in the
-- script's process and written by the driver at the end of the build, in luna's style and language. The
-- fields are data: the text may carry colors (@std.color), and only colors reach the terminal.
local tty = require("@std.tty")
local t = require("luna.cmd.lib.i18n")

local summary = {}

---The fields of a summary.
summary.FIELDS = { "made", "count", "unit", "into", "link", "message" }

local KNOWN = {}
for _, name in ipairs(summary.FIELDS) do KNOWN[name] = true end

---Checks what the script gave: a table with `made` and fields of the right types. Returns the spec as it
---will be kept (a copy), or nil and the message.
---@param spec any
---@return table? spec
---@return string? problem
function summary.check(spec)
  if type(spec) ~= "table" or type(spec.made) ~= "string" or spec.made == "" then
    return nil, t("build.summary takes a table with at least made = \"…\"")
  end
  local kept = {}
  for key, value in pairs(spec) do
    local ok = KNOWN[key]
      and (key == "count" and type(value) == "number" and value >= 0 and value == math.floor(value)
        or key ~= "count" and type(value) == "string")
    if not ok then
      return nil, t("build.summary: {field} is not a field, or has the wrong type (text; count is a number)",
        { field = tostring(key) })
    end
    kept[key] = value
  end
  for name in (kept.message or ""):gmatch("{([^{}]*)}") do
    if not KNOWN[name] or name == "message" then
      return nil, t("build.summary: message names {name}, which is not a field", { name = "{" .. name .. "}" })
    end
  end
  return kept
end

---Text for the terminal: colors (`ESC [ … m`) stay when `colors` is true, every other control goes (a script's
---text never moves the cursor, sets a title or writes to the clipboard).
---@param text string
---@param colors boolean
---@return string clean
function summary.clean(text, colors)
  local out, i, n, painted = {}, 1, #text, false
  while i <= n do
    local byte = text:byte(i)
    if byte == 27 then
      local sgr = text:match("^\27%[[0-9;:]*m", i)
      if sgr then
        if colors then
          out[#out + 1] = sgr
          painted = true
        end
        i = i + #sgr
      else
        i = i + 1
      end
    elseif byte < 32 or byte == 127 then
      out[#out + 1] = (byte == 9 or byte == 10 or byte == 13) and " " or ""
      i = i + 1
    elseif byte == 194 and (text:byte(i + 1) or 0) >= 128 and (text:byte(i + 1) or 0) < 160 then
      i = i + 2
    else
      out[#out + 1] = string.char(byte)
      i = i + 1
    end
  end
  -- (a color that was never closed does not run into what follows)
  return table.concat(out) .. (painted and "\27[0m" or "")
end

---The lines of a summary for a terminal of color `depth` (0: plain text).
---@param spec table checked by `check`
---@param depth integer
---@return string[] lines the closing line, and the link under it
function summary.lines(spec, depth)
  local colors = depth > 0
  local values = {}
  for _, name in ipairs(summary.FIELDS) do
    local value = spec[name]
    values[name] = value ~= nil and summary.clean(tostring(value), colors) or ""
  end
  local line
  if spec.message then
    line = (spec.message:gsub("{([^{}]*)}", function(name) return values[name] end))
    line = summary.clean(line, colors)
  else
    line = t("built {made}", { made = values.made })
    if spec.count then
      line = line .. ": " .. values.count .. (spec.unit and " " .. values.unit or "")
    end
    if spec.into then line = line .. " " .. t("in {into}", { into = values.into }) end
  end
  local dot = colors and tty.style("●", { fg = "yellow", depth = depth }) or "●"
  local lines = { dot .. " " .. line }
  if spec.link then
    lines[2] = "  " .. (colors and tty.style(values.link, { dim = true, depth = depth }) or values.link)
  end
  return lines
end

return summary
