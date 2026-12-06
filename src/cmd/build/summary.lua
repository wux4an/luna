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

---The largest count: a whole number every Lua number holds exactly.
local MAX_COUNT = 2 ^ 53

---Checks what the script gave: a table with `made` and fields of the right types. Returns the spec as it
---will be kept (a copy), or nil and the message.
---@param spec any
---@return table? spec
---@return string? problem
function summary.check(spec)
  if type(spec) ~= "table" or spec.made == nil then
    return nil, t("build.summary takes a table with at least made = \"…\"")
  end
  if spec.made == "" then return nil, t("build.summary: {field} must not be empty", { field = "made" }) end
  local kept = {}
  for key, value in pairs(spec) do
    local shown = type(key) == "string" and key or tostring(key)
    if not (type(key) == "string" and KNOWN[key]) then
      return nil, t("build.summary: {field} is not a field", { field = shown })
    elseif key == "count" then
      if type(value) ~= "number" or value ~= value or value < 0 or value > MAX_COUNT or value ~= math.floor(value) then
        return nil, t("build.summary: {field} must be a whole number (0 or more)", { field = key })
      end
    elseif type(value) ~= "string" then
      return nil, t("build.summary: {field} must be text", { field = key })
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

-- Characters that change what a line says without showing: bidirectional overrides and isolates, marks and
-- zero-width formatting characters (by code point).
local function invisible(code)
  return code == 0xAD or code == 0x61C or code == 0x180E
    or code >= 0x200B and code <= 0x200F or code >= 0x2028 and code <= 0x202E
    or code >= 0x2060 and code <= 0x206F or code == 0xFEFF
end

-- The UTF-8 character at `i`: its length and code point, or nil for a byte that does not start one.
local function character(text, i)
  local b1 = text:byte(i)
  local size = b1 >= 0xC2 and b1 <= 0xDF and 2 or b1 >= 0xE0 and b1 <= 0xEF and 3 or b1 >= 0xF0 and b1 <= 0xF4 and 4
  if not size then return nil end
  local code = size == 2 and b1 - 0xC0 or size == 3 and b1 - 0xE0 or b1 - 0xF0
  for k = 1, size - 1 do
    local b = text:byte(i + k)
    if not b or b < 0x80 or b > 0xBF then return nil end
    code = code * 64 + (b - 0x80)
  end
  local least = size == 2 and 0x80 or size == 3 and 0x800 or 0x10000
  if code < least or code > 0x10FFFF or code >= 0xD800 and code <= 0xDFFF then return nil end
  return size, code
end

---Text for the terminal: colors (`ESC [ … m`) stay when `colors` is true, everything else that is not
---plain text goes: control characters, every other escape sequence with its body (a title, a clipboard
---write, a device control string), C1 controls (the 0x9B byte too), bidirectional overrides and isolates,
---and zero-width formatting characters (a script's text never moves the cursor, hides itself or
---reorders what is around it).
---@param text string
---@param colors boolean
---@return string clean
function summary.clean(text, colors)
  local out, i, n, painted = {}, 1, #text, false
  while i <= n do
    local byte = text:byte(i)
    if byte == 27 then
      local kind = text:sub(i + 1, i + 1)
      if kind == "[" then
        -- CSI: parameters, intermediates, a final byte (an unfinished one takes the rest)
        local sequence = text:match("^\27%[[0-?]*[ -/]*[@-~]", i)
        if not sequence then
          i = n + 1
        else
          if colors and sequence:match("^\27%[[0-9;:]*m$") then
            out[#out + 1] = sequence
            painted = true
          end
          i = i + #sequence
        end
      elseif kind == "]" or kind == "P" or kind == "X" or kind == "^" or kind == "_" then
        -- OSC, DCS, SOS, PM, APC: up to BEL or ST (ESC \), or the end
        local stop = i + 2
        while stop <= n do
          local c = text:byte(stop)
          if c == 7 and kind == "]" then
            stop = stop + 1
            break
          elseif c == 27 and text:byte(stop + 1) == 92 then
            stop = stop + 2
            break
          elseif c == 0xC2 and text:byte(stop + 1) == 0x9C then
            stop = stop + 2
            break
          end
          stop = stop + 1
        end
        i = math.min(stop, n + 1)
      else
        -- another escape: intermediates and a final byte (ESC ( B, ESC c)
        local sequence = text:match("^\27[ -/]*[0-~]", i)
        i = i + (sequence and #sequence or 1)
      end
    elseif byte < 32 or byte == 127 then
      out[#out + 1] = (byte == 9 or byte == 10 or byte == 13) and " " or ""
      i = i + 1
    elseif byte < 128 then
      out[#out + 1] = string.char(byte)
      i = i + 1
    else
      local size, code = character(text, i)
      if not size then
        i = i + 1 -- a stray byte (0x9B among them) is not text
      else
        if code >= 0x80 and code <= 0x9F then
          -- C1 controls
        elseif code == 0x2028 or code == 0x2029 then
          out[#out + 1] = " "
        elseif not invisible(code) then
          out[#out + 1] = text:sub(i, i + size - 1)
        end
        i = i + size
      end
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
    -- (a whole number prints as digits, however large)
    local shown = type(value) == "number" and ("%.0f"):format(value) or value
    values[name] = shown ~= nil and summary.clean(tostring(shown), colors) or ""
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
