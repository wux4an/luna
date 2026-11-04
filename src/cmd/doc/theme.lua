-- luna doc's theme (internals/specs/luna-doc.md): the colours a project sets
-- in Luna.toml's `[doc.theme]` (the light theme) and `[doc.theme.dark]`,
-- by plain names, as the site's CSS variables. A name left out keeps
-- luna's colour.
local theme = {}

-- Each name and the CSS variables it sets, in the order they are written.
theme.NAMES = {
  { "background", "--bg" },
  { "text", "--fg" },
  { "muted", "--muted" },
  { "border", "--border" },
  { "accent", "--accent", "--sig" },
  { "accent_hover", "--accent-hover" },
  { "link", "--link" },
  { "link_hover", "--link-hover" },
  { "sidebar", "--panel" },
  { "sidebar_hover", "--panel-hover" },
  { "card", "--card" },
  { "code", "--code-bg" },
  { "inline_code", "--inline-code" },
  { "scrollbar", "--scroll" },
  { "keyword", "--tk-keyword", "--tk-keyword2" },
  { "string", "--tk-string" },
  { "comment", "--tk-comment" },
  { "number", "--tk-number", "--tk-literal" },
  { "function", "--tk-function" },
  { "type", "--tk-type" },
  { "operator", "--tk-operator" },
  { "annotation", "--tk-doctag" },
}

---Whether `value` is a colour a theme takes: `#rgb`, `#rrggbb` or
---`#rrggbbaa`.
---@param value any
---@return boolean
function theme.is_colour(value)
  if type(value) ~= "string" then return false end
  local hex = value:match("^#(%x+)$")
  return hex ~= nil and (#hex == 3 or #hex == 6 or #hex == 8)
end

-- One theme's declarations.
local function declarations(colours)
  local out = {}
  for _, entry in ipairs(theme.NAMES) do
    local colour = colours[entry[1]]
    if colour then
      for i = 2, #entry do out[#out + 1] = entry[i] .. ": " .. colour .. ";" end
    end
  end
  return table.concat(out, " ")
end

---The CSS of a checked theme (`[doc.theme]`, its `dark` table inside), or
---nil when it sets nothing. Each theme applies as the site's own: the
---switch's choice, else the system's.
---@param value table?
---@return string?
function theme.css(value)
  if not value then return nil end
  local out = {}
  local light = declarations(value)
  if light ~= "" then
    out[#out + 1] = ":root[data-theme=\"light\"] { " .. light .. " }"
    out[#out + 1] = "@media not all and (prefers-color-scheme: dark) { :root:not([data-theme=\"dark\"]) { "
      .. light .. " } }"
  end
  local dark = value.dark and declarations(value.dark) or ""
  if dark ~= "" then
    out[#out + 1] = ":root[data-theme=\"dark\"] { " .. dark .. " }"
    out[#out + 1] = "@media (prefers-color-scheme: dark) { :root:not([data-theme=\"light\"]) { " .. dark .. " } }"
  end
  if #out == 0 then return nil end
  return table.concat(out, "\n")
end

return theme
