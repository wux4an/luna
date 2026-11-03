-- Makes and mixes colors, and paints text with them for terminal programs.
--
-- A color is red, green and blue, or hue, saturation and lightness; [`parse`]
-- reads most ways of writing one. A style paints for a depth: 0 (no colors: the
-- text as it is), 16, 256 or 16777216. Without a depth, the depth is the one of
-- stdout, as [`@std.tty`]'s `colors` gives it. Terminal color names such as
-- `"red"` are palette colors: they follow the user's terminal theme. CSS names
-- are fixed RGB values.
--
-- # Examples
--
-- ```lua
-- local color = require("@std.color")
-- local heading = color.style({fg = "cyan", bold = true})
-- heading:render("Usage:", 16) --> "\27[1;36mUsage:\27[0m"
-- heading:render("Usage:", 0) --> "Usage:"
-- color.parse("#ff8700"):mix("#0000ff", 0.5):hex() --> "#804480"
-- color.contrast("#ffffff", "#767676") >= 4.5 --> true
-- ```
--
-- # Topics
--
-- ## Values
-- - [`rgb`]
-- - [`hsl`]
-- - [`parse`]
-- - [`contrast`]
-- - [`std.color.Color`]
--
-- ## Painting
-- - [`paint`]
-- - [`style`]
-- - [`gradient`]
-- - [`std.color.Style`]
-- - [`std.color.Spec`]
--
-- ## Themes and adaptive colors
-- - [`theme`]
-- - [`adaptive`]
-- - [`std.color.Adaptive`]
-- - [`std.color.Choices`]

-- Developer notes: pure Lua. @std.tty is loaded only when a style needs the
-- terminal's depth or background, because tty paints through this module. The
-- spec is internals/specs/std-color.md.

---@class std.color
local color = {}

-- The terminal ---------------------------------------------------------------

-- The 16 colors by name: palette colors, which follow the user's terminal
-- theme.
local NAMES = {
  black = 0,
  red = 1,
  green = 2,
  yellow = 3,
  blue = 4,
  magenta = 5,
  cyan = 6,
  white = 7,
  gray = 8,
  grey = 8,
  bright_black = 8,
  bright_red = 9,
  bright_green = 10,
  bright_yellow = 11,
  bright_blue = 12,
  bright_magenta = 13,
  bright_cyan = 14,
  bright_white = 15,
}

-- xterm's default palette for the 16 colors, to downsample to them.
local PALETTE = { { 0, 0, 0 }, { 205, 0, 0 }, { 0, 205, 0 }, { 205, 205, 0 }, { 0, 0, 238 }, { 205, 0, 205 }, { 0, 205, 205 },
  { 229, 229, 229 }, { 127, 127, 127 }, { 255, 0, 0 }, { 0, 255, 0 }, { 255, 255, 0 }, { 92, 92, 255 },
  { 255, 0, 255 }, { 0, 255, 255 }, { 255, 255, 255 } }
local CUBE = { 0, 95, 135, 175, 215, 255 }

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

-- CSS's named colors (the ones that are not terminal names), as RGB.
local CSS = {
  aliceblue = 0xf0f8ff,
  antiquewhite = 0xfaebd7,
  aqua = 0x00ffff,
  aquamarine = 0x7fffd4,
  azure = 0xf0ffff,
  beige = 0xf5f5dc,
  bisque = 0xffe4c4,
  blanchedalmond = 0xffebcd,
  blueviolet = 0x8a2be2,
  brown = 0xa52a2a,
  burlywood = 0xdeb887,
  cadetblue = 0x5f9ea0,
  chartreuse = 0x7fff00,
  chocolate = 0xd2691e,
  coral = 0xff7f50,
  cornflowerblue = 0x6495ed,
  cornsilk = 0xfff8dc,
  crimson = 0xdc143c,
  darkblue = 0x00008b,
  darkcyan = 0x008b8b,
  darkgoldenrod = 0xb8860b,
  darkgray = 0xa9a9a9,
  darkgreen = 0x006400,
  darkgrey = 0xa9a9a9,
  darkkhaki = 0xbdb76b,
  darkmagenta = 0x8b008b,
  darkolivegreen = 0x556b2f,
  darkorange = 0xff8c00,
  darkorchid = 0x9932cc,
  darkred = 0x8b0000,
  darksalmon = 0xe9967a,
  darkseagreen = 0x8fbc8f,
  darkslateblue = 0x483d8b,
  darkslategray = 0x2f4f4f,
  darkslategrey = 0x2f4f4f,
  darkturquoise = 0x00ced1,
  darkviolet = 0x9400d3,
  deeppink = 0xff1493,
  deepskyblue = 0x00bfff,
  dimgray = 0x696969,
  dimgrey = 0x696969,
  dodgerblue = 0x1e90ff,
  firebrick = 0xb22222,
  floralwhite = 0xfffaf0,
  forestgreen = 0x228b22,
  fuchsia = 0xff00ff,
  gainsboro = 0xdcdcdc,
  ghostwhite = 0xf8f8ff,
  gold = 0xffd700,
  goldenrod = 0xdaa520,
  greenyellow = 0xadff2f,
  honeydew = 0xf0fff0,
  hotpink = 0xff69b4,
  indianred = 0xcd5c5c,
  indigo = 0x4b0082,
  ivory = 0xfffff0,
  khaki = 0xf0e68c,
  lavender = 0xe6e6fa,
  lavenderblush = 0xfff0f5,
  lawngreen = 0x7cfc00,
  lemonchiffon = 0xfffacd,
  lightblue = 0xadd8e6,
  lightcoral = 0xf08080,
  lightcyan = 0xe0ffff,
  lightgoldenrodyellow = 0xfafad2,
  lightgray = 0xd3d3d3,
  lightgreen = 0x90ee90,
  lightgrey = 0xd3d3d3,
  lightpink = 0xffb6c1,
  lightsalmon = 0xffa07a,
  lightseagreen = 0x20b2aa,
  lightskyblue = 0x87cefa,
  lightslategray = 0x778899,
  lightslategrey = 0x778899,
  lightsteelblue = 0xb0c4de,
  lightyellow = 0xffffe0,
  lime = 0x00ff00,
  limegreen = 0x32cd32,
  linen = 0xfaf0e6,
  maroon = 0x800000,
  mediumaquamarine = 0x66cdaa,
  mediumblue = 0x0000cd,
  mediumorchid = 0xba55d3,
  mediumpurple = 0x9370db,
  mediumseagreen = 0x3cb371,
  mediumslateblue = 0x7b68ee,
  mediumspringgreen = 0x00fa9a,
  mediumturquoise = 0x48d1cc,
  mediumvioletred = 0xc71585,
  midnightblue = 0x191970,
  mintcream = 0xf5fffa,
  mistyrose = 0xffe4e1,
  moccasin = 0xffe4b5,
  navajowhite = 0xffdead,
  navy = 0x000080,
  oldlace = 0xfdf5e6,
  olive = 0x808000,
  olivedrab = 0x6b8e23,
  orange = 0xffa500,
  orangered = 0xff4500,
  orchid = 0xda70d6,
  palegoldenrod = 0xeee8aa,
  palegreen = 0x98fb98,
  paleturquoise = 0xafeeee,
  palevioletred = 0xdb7093,
  papayawhip = 0xffefd5,
  peachpuff = 0xffdab9,
  peru = 0xcd853f,
  pink = 0xffc0cb,
  plum = 0xdda0dd,
  powderblue = 0xb0e0e6,
  purple = 0x800080,
  rebeccapurple = 0x663399,
  rosybrown = 0xbc8f8f,
  royalblue = 0x4169e1,
  saddlebrown = 0x8b4513,
  salmon = 0xfa8072,
  sandybrown = 0xf4a460,
  seagreen = 0x2e8b57,
  seashell = 0xfff5ee,
  sienna = 0xa0522d,
  silver = 0xc0c0c0,
  skyblue = 0x87ceeb,
  slateblue = 0x6a5acd,
  slategray = 0x708090,
  slategrey = 0x708090,
  snow = 0xfffafa,
  springgreen = 0x00ff7f,
  steelblue = 0x4682b4,
  tan = 0xd2b48c,
  teal = 0x008080,
  thistle = 0xd8bfd8,
  tomato = 0xff6347,
  turquoise = 0x40e0d0,
  violet = 0xee82ee,
  wheat = 0xf5deb3,
  whitesmoke = 0xf5f5f5,
  yellowgreen = 0x9acd32,
}

-- Values ------------------------------------------------------------------------

---A color: red, green and blue from 0 to 255 (fractions kept, rounded when written).
---@class std.color.Color
---@field r number the red, from 0 to 255
---@field g number the green, from 0 to 255
---@field b number the blue, from 0 to 255
local Color = {}
Color.__index = Color

local function clamp(x, low, high)
  return x < low and low or x > high and high or x
end

---@param r number
---@param g number
---@param b number
---@return std.color.Color
local function new(r, g, b)
  return setmetatable({ r = clamp(r, 0, 255), g = clamp(g, 0, 255), b = clamp(b, 0, 255) }, Color)
end

local function is_color(value)
  return getmetatable(value) == Color
end

---Returns the color as text: `#rrggbb`, as [`hex`] gives it.
---
---# Examples
---
---```lua
---tostring(color.rgb(255, 135, 0)) --> "#ff8700"
---```
Color.__tostring = function(self) return self:hex() end

---Returns `true` if two colors have the same red, green and blue.
---
---# Examples
---
---```lua
---color.parse("#fa0") == color.rgb(255, 170, 0) --> true
---color.rgb(0, 0, 0) == color.rgb(0, 0, 1) --> false
---```
Color.__eq = function(a, b) return a:hex() == b:hex() end

---Returns a color from its red, green and blue, from 0 to 255.
---
---Values outside 0 to 255 are clamped to the nearest end.
---
---# Examples
---
---```lua
---color.rgb(255, 135, 0):hex() --> "#ff8700"
---```
---
---Values out of range are clamped:
---
---```lua
---color.rgb(300, -5, 0):hex() --> "#ff0000"
---```
---
---# Raises
---
---Raises if a component is not a number.
---@param r number the red, from 0 to 255
---@param g number the green, from 0 to 255
---@param b number the blue, from 0 to 255
---@return std.color.Color color
function color.rgb(r, g, b)
  for i, v in ipairs({ r, g, b }) do
    if type(v) ~= "number" or v ~= v then
      error(("bad argument #%d to 'rgb' (number expected, got %s)"):format(i, type(v)), 2)
    end
  end
  return new(r, g, b)
end

local function hue_to_rgb(p, q, t)
  if t < 0 then t = t + 1 end
  if t > 1 then t = t - 1 end
  if t < 1 / 6 then return p + (q - p) * 6 * t end
  if t < 1 / 2 then return q end
  if t < 2 / 3 then return p + (q - p) * (2 / 3 - t) * 6 end
  return p
end

---Returns a color from its hue, saturation and lightness.
---
---The hue is in degrees and wraps around: 360 is 0. Saturation and lightness are from 0 to 1, clamped.
---
---# Examples
---
---```lua
---color.hsl(180, 1, 0.5):hex() --> "#00ffff"
---```
---
---# Raises
---
---Raises if a component is not a number.
---@param h number the hue, in degrees
---@param s number the saturation, from 0 to 1
---@param l number the lightness, from 0 to 1
---@return std.color.Color color
function color.hsl(h, s, l)
  for i, v in ipairs({ h, s, l }) do
    if type(v) ~= "number" or v ~= v then
      error(("bad argument #%d to 'hsl' (number expected, got %s)"):format(i, type(v)), 2)
    end
  end
  h, s, l = (h % 360) / 360, clamp(s, 0, 1), clamp(l, 0, 1)
  if s == 0 then
    return new(l * 255, l * 255, l * 255)
  end
  local q = l < 0.5 and l * (1 + s) or l + s - l * s
  local p = 2 * l - q
  return new(hue_to_rgb(p, q, h + 1 / 3) * 255, hue_to_rgb(p, q, h) * 255, hue_to_rgb(p, q, h - 1 / 3) * 255)
end

local function invalid(value)
  return nil, ("color.parse: invalid color %s"):format(type(value) == "string" and ("%q"):format(value)
    or tostring(value)), "invalid"
end

---Returns the color that `value` names, or `nil`, a message and `"invalid"`.
---
---A string may be `#rgb`, `#rrggbb`, `rgb(r, g, b)` or `hsl(h, s%, l%)`, a terminal color name (`"red"`,
---`"bright_blue"`), or a CSS color name (`"orange"`). A number from 0 to 255 is a terminal palette index.
---A color comes back as it is.
---
---# Examples
---
---```lua
---color.parse("#fa0"):hex() --> "#ffaa00"
---color.parse(208):hex() --> "#ff8700"
---```
---
---# Errors
---
---Returns `nil, message, code`:
---
---- `invalid`: the value is not a color.
---
---```lua
---local c, message, code = color.parse("nope")
---code --> "invalid"
---```
---@param value string|integer|std.color.Color
---@return std.color.Color? color
---@return string? message why the value is not a color
---@return string? code `"invalid"`
function color.parse(value)
  if is_color(value) then
    return value --[[@as std.color.Color]]
  end
  if type(value) == "number" then
    if value >= 0 and value <= 255 and value % 1 == 0 then
      return (new(rgb_of(value)))
    end
    return invalid(value)
  end
  if type(value) ~= "string" then
    return invalid(value)
  end
  local s = value:lower():match("^%s*(.-)%s*$")
  if NAMES[s] then
    return (new(rgb_of(NAMES[s])))
  end
  if CSS[s] then
    local n = CSS[s]
    return (new(math.floor(n / 65536), math.floor(n / 256) % 256, n % 256))
  end
  local hex = s:match("^#(%x+)$")
  if hex and #hex == 6 then
    return (new(tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16)))
  elseif hex and #hex == 3 then
    local r, g, b = tonumber(hex:sub(1, 1), 16), tonumber(hex:sub(2, 2), 16), tonumber(hex:sub(3, 3), 16)
    return (new(r * 17, g * 17, b * 17))
  end
  local number = "%s*([%d.]+)%s*"
  local r, g, b = s:match("^rgb%(" .. number .. "," .. number .. "," .. number .. "%)$")
  if r then
    r, g, b = tonumber(r), tonumber(g), tonumber(b)
    if r and g and b and r <= 255 and g <= 255 and b <= 255 then
      return (new(r, g, b))
    end
    return invalid(value)
  end
  local h, sat, light = s:match("^hsl%(" .. "%s*(%-?[%d.]+)%s*" .. "," .. "%s*([%d.]+)%%%s*" .. "," ..
    "%s*([%d.]+)%%%s*" .. "%)$")
  if h then
    h, sat, light = tonumber(h), tonumber(sat), tonumber(light)
    if h and sat and light and sat <= 100 and light <= 100 then
      return (color.hsl(h, sat / 100, light / 100))
    end
  end
  return invalid(value)
end

local function coerce(value, func, n)
  local c, message = color.parse(value)
  if not c then
    error(("bad argument #%d to '%s' (%s)"):format(n, func, message), 3)
  end
  return c
end

---Returns the color as `#rrggbb`.
---
---# Examples
---
---```lua
---color.parse("#fa0"):hex() --> "#ffaa00"
---```
---@return string hex
function Color:hex()
  return ("#%02x%02x%02x"):format(math.floor(self.r + 0.5), math.floor(self.g + 0.5), math.floor(self.b + 0.5))
end

---Returns the red, green and blue, rounded to whole numbers from 0 to 255.
---
---# Examples
---
---```lua
---local r, g, b = color.parse("#ff8700"):rgb()
---g --> 135
---```
---@return integer r the red
---@return integer g the green
---@return integer b the blue
function Color:rgb()
  return math.floor(self.r + 0.5), math.floor(self.g + 0.5), math.floor(self.b + 0.5)
end

---Returns the hue, saturation and lightness of the color.
---
---# Examples
---
---```lua
---local h, s = color.parse("#008080"):hsl()
---h --> 180
---s --> 1
---```
---@return number h the hue, in degrees from 0 to 360
---@return number s the saturation, from 0 to 1
---@return number l the lightness, from 0 to 1
function Color:hsl()
  local r, g, b = self.r / 255, self.g / 255, self.b / 255
  local high, low = math.max(r, g, b), math.min(r, g, b)
  local l = (high + low) / 2
  if high == low then
    return 0, 0, l
  end
  local d = high - low
  local s = l > 0.5 and d / (2 - high - low) or d / (high + low)
  local h
  if high == r then
    h = (g - b) / d + (g < b and 6 or 0)
  elseif high == g then
    h = (b - r) / d + 2
  else
    h = (r - g) / d + 4
  end
  return h * 60, s, l
end

local function with_hsl(self, dh, ds, dl)
  local h, s, l = self:hsl()
  return color.hsl(h + dh, s + ds, l + dl)
end

---Returns a lighter color, by `amount` of lightness.
---
---# Examples
---
---```lua
---color.parse("#000000"):lighten(0.2):hex() --> "#333333"
---```
---@param amount number the lightness to add, from 0 to 1
---@return std.color.Color
function Color:lighten(amount) return with_hsl(self, 0, 0, amount) end

---Returns a darker color, by `amount` of lightness.
---
---# Examples
---
---```lua
---color.parse("#ffffff"):darken(0.2):hex() --> "#cccccc"
---```
---@param amount number the lightness to take away, from 0 to 1
---@return std.color.Color
function Color:darken(amount) return with_hsl(self, 0, 0, -amount) end

---Returns a more saturated color, by `amount`.
---
---# Examples
---
---```lua
---color.parse("#bf4040"):saturate(0.5):hex() --> "#ff0000"
---```
---@param amount number the saturation to add, from 0 to 1
---@return std.color.Color
function Color:saturate(amount) return with_hsl(self, 0, amount, 0) end

---Returns a less saturated color, by `amount`.
---
---# Examples
---
---```lua
---color.parse("#ff0000"):desaturate(1):hex() --> "#808080"
---```
---@param amount number the saturation to take away, from 0 to 1
---@return std.color.Color
function Color:desaturate(amount) return with_hsl(self, 0, -amount, 0) end

---Returns the color with its hue turned by `degrees`.
---
---# Examples
---
---```lua
---color.parse("#ff0000"):rotate(180):hex() --> "#00ffff"
---```
---@param degrees number the turn, in degrees; negative turns the other way
---@return std.color.Color
function Color:rotate(degrees) return with_hsl(self, degrees, 0, 0) end

---Returns the gray with the same lightness as the color.
---
---# Examples
---
---```lua
---color.parse("#ff0000"):grayscale():hex() --> "#808080"
---```
---@return std.color.Color
function Color:grayscale() return with_hsl(self, 0, -1, 0) end

---Returns the opposite color: each channel becomes 255 minus its value.
---
---# Examples
---
---```lua
---color.parse("#ff8700"):invert():hex() --> "#0078ff"
---```
---@return std.color.Color
function Color:invert()
  return new(255 - self.r, 255 - self.g, 255 - self.b)
end

---Returns a mix of this color and `other`: `t` 0 is this color, 1 is `other`.
---
---# Examples
---
---```lua
---color.parse("#ff0000"):mix("#0000ff"):hex() --> "#800080"
---```
---@param other string|integer|std.color.Color the other color
---@param t? number the place between the two colors, from 0 to 1; 0.5 when nil
---@return std.color.Color
function Color:mix(other, t)
  other = coerce(other, "mix", 1)
  t = t or 0.5
  return new(self.r + (other.r - self.r) * t, self.g + (other.g - self.g) * t, self.b + (other.b - self.b) * t)
end

---Returns the relative luminance of the color: 0 for black, 1 for white (WCAG 2).
---
---# Examples
---
---```lua
---color.parse("#ffffff"):luminance() --> 1
---```
---@return number luminance
function Color:luminance()
  local function channel(v)
    v = v / 255
    return v <= 0.03928 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4
  end
  return 0.2126 * channel(self.r) + 0.7152 * channel(self.g) + 0.0722 * channel(self.b)
end

---Returns `true` if white text reads better on the color than black text.
---
---# Examples
---
---```lua
---color.parse("#333333"):is_dark() --> true
---color.parse("#eeeeee"):is_dark() --> false
---```
---@return boolean
function Color:is_dark()
  return self:luminance() < 0.179
end

---Returns the index of the nearest color in the 256-color palette.
---
---# Examples
---
---```lua
---color.parse("#ff8700"):ansi256() --> 208
---```
---@return integer index
function Color:ansi256()
  return nearest256(self.r, self.g, self.b)
end

---Returns the index of the nearest of the 16 terminal colors, as xterm draws them.
---
---# Examples
---
---```lua
---color.parse("#ff0000"):ansi16() --> 9
---```
---@return integer index
function Color:ansi16()
  return nearest16(self.r, self.g, self.b)
end

---Returns the WCAG contrast ratio of two colors, from 1 to 21.
---
---Text is readable with a ratio of 4.5 or more. The order of the two colors does not matter.
---
---# Examples
---
---```lua
---color.contrast("#000000", "#ffffff") --> 21
---```
---
---```lua
---color.contrast("#ffffff", "#767676") >= 4.5 --> true
---```
---@param a string|integer|std.color.Color the first color
---@param b string|integer|std.color.Color the second color
---@return number ratio
function color.contrast(a, b)
  local la, lb = coerce(a, "contrast", 1):luminance(), coerce(b, "contrast", 2):luminance()
  if la < lb then la, lb = lb, la end
  return (la + 0.05) / (lb + 0.05)
end

-- Adaptive colors ----------------------------------------------------------------

---A color for a light and one for a dark terminal background.
---@class std.color.Adaptive
---@field light string|integer|std.color.Color the color on a light background
---@field dark string|integer|std.color.Color the color on a dark background, and on an unknown one
local Adaptive = {}
Adaptive.__index = Adaptive

---The two colors of [`adaptive`]: one for a light background and one for a dark one.
---@class std.color.Choices
---@field light string|integer|std.color.Color the color on a light background
---@field dark string|integer|std.color.Color the color on a dark background, and on an unknown one

---Returns a color that the terminal's background picks: the light one or the dark one.
---
---The background is [`@std.tty`]'s `background()`, which is `dark` when it is not known. A style takes the
---adaptive color as `fg` or `bg`, and paints the one that the background picks.
---
---# Examples
---
---```lua
---local accent = color.adaptive({light = "#005f87", dark = "#5fd7ff"})
---accent:pick("light") --> "#005f87"
---```
---
---A style with the adaptive color follows the terminal's background:
---
---```lua no-run
---# local accent = color.adaptive({light = "#005f87", dark = "#5fd7ff"})
---local link = color.style({fg = accent, underline = true})
---print(link("docs"))
---```
---
---# Raises
---
---Raises if `choices` is not a table with `light` and `dark`.
---@param choices std.color.Choices
---@return std.color.Adaptive adaptive
function color.adaptive(choices)
  if type(choices) ~= "table" or choices.light == nil or choices.dark == nil then
    error("bad argument #1 to 'adaptive' (a table with light and dark expected)", 2)
  end
  return setmetatable({ light = choices.light, dark = choices.dark }, Adaptive)
end

---Returns the color for a background: the light one for `"light"`, else the dark one.
---
---# Examples
---
---```lua
---local accent = color.adaptive({light = "#005f87", dark = "#5fd7ff"})
---accent:pick("light") --> "#005f87"
---accent:pick(nil) --> "#5fd7ff"
---```
---@param background? "light"|"dark" the background; nil counts as dark
---@return string|integer|std.color.Color color
function Adaptive:pick(background)
  return background == "light" and self.light or self.dark
end

-- Painting --------------------------------------------------------------------------

local ATTRIBUTES = { { "bold", 1 }, { "dim", 2 }, { "italic", 3 }, { "underline", 4 }, { "inverse", 7 }, { "strike", 9 } }
local SPEC_KEYS = {
  fg = true,
  bg = true,
  bold = true,
  dim = true,
  italic = true,
  underline = true,
  inverse = true,
  strike = true,
  depth = true,
}

-- The terminal's depth and background, from @std.tty (loaded on first
-- use: tty itself paints through this module).
local function terminal()
  return require("@std.tty")
end

local function default_depth()
  return terminal().colors()
end

-- The SGR parameters of a color for a depth; background when bg.
local function color_codes(value, depth, bg, func, level)
  local base = bg and 40 or 30
  if getmetatable(value) == Adaptive then
    value = value:pick(terminal().background())
  end
  if type(value) == "string" and NAMES[value] then
    local index = NAMES[value]
    return tostring(index < 8 and base + index or base + 60 + index - 8)
  end
  local index
  if type(value) == "number" and value >= 0 and value <= 255 and value % 1 == 0 then
    index = value
  end
  local c = index == nil and color.parse(value)
  if index == nil and not c then
    error(("%s: invalid color %s"):format(func, tostring(value)), level)
  end
  ---@cast c std.color.Color
  if depth >= 16777216 and c then
    local r, g, b = c:rgb()
    return ("%d;2;%d;%d;%d"):format(base + 8, r, g, b)
  end
  if depth >= 256 then
    return ("%d;5;%d"):format(base + 8, index or c:ansi256())
  end
  if index and index < 16 then
    return tostring(index < 8 and base + index or base + 60 + index - 8)
  end
  local nearest = index and nearest16(rgb_of(index)) or c:ansi16()
  return tostring(nearest < 8 and base + nearest or base + 60 + nearest - 8)
end

local function check_spec(spec, func, level)
  if type(spec) ~= "table" then
    error(("bad argument to '%s' (a style table expected, got %s)"):format(func, type(spec)), level)
  end
  for key in pairs(spec) do
    if not SPEC_KEYS[key] then
      error(("%s: unknown key '%s'"):format(func, tostring(key)), level)
    end
  end
end

-- The opening escape of a spec at a depth, or "" when it has nothing.
local function sgr(spec, depth, func, level)
  local codes = {}
  for _, attribute in ipairs(ATTRIBUTES) do
    if spec[attribute[1]] then codes[#codes + 1] = tostring(attribute[2]) end
  end
  if spec.fg ~= nil then codes[#codes + 1] = color_codes(spec.fg, depth, false, func, level + 1) end
  if spec.bg ~= nil then codes[#codes + 1] = color_codes(spec.bg, depth, true, func, level + 1) end
  if #codes == 0 then
    return ""
  end
  return "\27[" .. table.concat(codes, ";") .. "m"
end

local function paint(text, spec, depth, func, level)
  if depth == 0 then
    return text
  end
  local open = sgr(spec, depth, func, level + 1)
  if open == "" then
    return text
  end
  -- A nested style ends with a reset: this style starts again after it.
  return open .. text:gsub("\27%[0m", "\27[0m" .. open) .. "\27[0m"
end

---The style of [`paint`] and [`style`]: colors and attributes, all of them optional.
---@class std.color.Spec
---@field fg? string|integer|std.color.Color|std.color.Adaptive the text color: a terminal color name, a 0–255 index, a `"#rrggbb"` string, any form of [`parse`], or an adaptive color
---@field bg? string|integer|std.color.Color|std.color.Adaptive the background color, in the same forms as `fg`
---@field bold? boolean bold text (default `false`)
---@field dim? boolean dim text (default `false`)
---@field italic? boolean italic text (default `false`)
---@field underline? boolean underlined text (default `false`)
---@field inverse? boolean text with its foreground and background swapped (default `false`)
---@field strike? boolean struck-through text (default `false`)
---@field depth? integer the depth [`paint`] uses when it gets none: 0, 16, 256 or 16777216

---Returns `text` in a style, painted for a depth.
---
---`spec` takes the fields of [`std.color.Spec`]. The depth is `depth`, else `spec.depth`, else the depth of
---stdout. At depth 0 the text comes back as it is. Styles nest: a style starts again after an inner one.
---
---# Examples
---
---```lua
---color.paint("x", {fg = "red", bold = true}, 16) --> "\27[1;31mx\27[0m"
---```
---
---The same color at 256 colors, and in truecolor:
---
---```lua
---color.paint("x", {fg = "#ff8700"}, 256) --> "\27[38;5;208mx\27[0m"
---color.paint("x", {fg = "#ff8700"}, 16777216) --> "\27[38;2;255;135;0mx\27[0m"
---```
---
---# Raises
---
---Raises if `text` is not a string, if `spec` is not a table or has a key that is not a field, or if a
---color is not valid.
---@param text string
---@param spec std.color.Spec
---@param depth? integer 0, 16, 256 or 16777216; the depth of `spec`, or of stdout, when nil
---@return string painted
function color.paint(text, spec, depth)
  if type(text) ~= "string" then
    error(("bad argument #1 to 'paint' (string expected, got %s)"):format(type(text)), 2)
  end
  check_spec(spec, "color.paint", 3)
  return paint(text, spec, depth or spec.depth or default_depth(), "color.paint", 2)
end

-- For @std.tty's style (same output, its own error names). Internal.
function color._paint(text, spec, depth, func)
  check_spec(spec, func, 4)
  return paint(text, spec, depth, func, 4)
end

-- Styles -------------------------------------------------------------------------------

---A style: call it with text to paint the text for the depth of stdout.
---@class std.color.Style
---@field spec std.color.Spec the spec the style paints with
---@overload fun(text: string|number): string
local Style = {}
Style.__index = Style

---Paints `text` for the color depth of stdout.
---
---A pipe or a file has no colors, so the text comes back unchanged there.
---
---# Examples
---
---```lua
---local failure = color.style({fg = "red"})
---failure("failed") --> "failed"
---```
Style.__call = function(self, text)
  return paint(tostring(text), self.spec, default_depth(), "color.style", 2)
end

---Returns a style: called with text, it paints the text for the depth of stdout.
---
---The colors are checked here, so a wrong one raises when the style is made. The style keeps a copy of
---`spec`: changing the table later changes nothing.
---
---# Examples
---
---```lua
---local heading = color.style({fg = "cyan", bold = true})
---heading:render("Usage:", 16) --> "\27[1;36mUsage:\27[0m"
---```
---
---Called, a style paints for the depth of stdout:
---
---```lua no-run
---# local heading = color.style({fg = "cyan", bold = true})
---print(heading("Usage:") .. " luna <command>")
---```
---
---# Raises
---
---Raises if a color is not valid, or if `spec` has a key that is not a field.
---@param spec std.color.Spec
---@return std.color.Style style
function color.style(spec)
  check_spec(spec, "color.style", 3)
  local copy = {}
  for key, value in pairs(spec) do copy[key] = value end
  -- A mistake in a color shows here, not when the style is first used.
  for _, key in ipairs({ "fg", "bg" }) do
    local value = copy[key]
    if value ~= nil and getmetatable(value) ~= Adaptive and not (type(value) == "string" and NAMES[value])
      and not color.parse(value) then
      error(("color.style: invalid color %s"):format(tostring(value)), 2)
    end
  end
  return setmetatable({ spec = copy }, Style --[[@as table]])
end

---Returns this style with more or other attributes, as a copy. This style does not change.
---
---# Examples
---
---```lua
---# local heading = color.style({fg = "cyan", bold = true})
---local warning = heading:with({fg = "yellow"})
---warning:render("x", 16) --> "\27[1;33mx\27[0m"
---```
---@param spec std.color.Spec the attributes to add or to replace
---@return std.color.Style style
function Style:with(spec)
  check_spec(spec, "Style:with", 3)
  local merged = {}
  for key, value in pairs(self.spec) do merged[key] = value end
  for key, value in pairs(spec) do merged[key] = value end
  return color.style(merged)
end

---Returns `text` painted in this style for a depth.
---
---# Examples
---
---```lua
---# local heading = color.style({fg = "cyan", bold = true})
---heading:render("x", 16) --> "\27[1;36mx\27[0m"
---heading:render("x", 0) --> "x"
---```
---@param text string the text
---@param depth integer 0, 16, 256 or 16777216
---@return string painted
function Style:render(text, depth)
  return paint(tostring(text), self.spec, depth, "Style:render", 2)
end

---Returns the escape that opens this style for a depth.
---
---It is `""` when the style has nothing to open.
---
---The escape closes with `"\27[0m"`.
---
---# Examples
---
---```lua
---# local heading = color.style({fg = "cyan", bold = true})
---heading:sgr(16) --> "\27[1;36m"
---```
---@param depth? integer 0, 16, 256 or 16777216; the depth of stdout when nil
---@return string open
function Style:sgr(depth)
  return depth == 0 and "" or sgr(self.spec, depth or default_depth(), "Style:sgr", 2)
end

---Returns a table with a style for each name.
---
---A value that is a spec becomes a style. A value that is already a style is kept as it is. The theme is a
---plain table, so a program can replace one of its styles.
---
---# Examples
---
---```lua
---local theme = color.theme({heading = {fg = "green", bold = true}})
---theme.heading:render("Commands:", 16) --> "\27[1;32mCommands:\27[0m"
---```
---
---A style that is already made is kept:
---
---```lua
---local muted = color.style({fg = 245, italic = true})
---color.theme({muted = muted}).muted == muted --> true
---```
---
---# Raises
---
---Raises if `styles` is not a table, or if a spec is not valid.
---@param styles table<string, std.color.Spec|std.color.Style>
---@return table<string, std.color.Style> theme
function color.theme(styles)
  if type(styles) ~= "table" then
    error(("bad argument #1 to 'theme' (table expected, got %s)"):format(type(styles)), 2)
  end
  local theme = {}
  for name, value in pairs(styles) do
    theme[name] = getmetatable(value) == Style and value or color.style(value --[[@as std.color.Spec]])
  end
  return theme
end

-- Gradients --------------------------------------------------------------------------------

---Returns `text` with its characters colored along `colors`, evenly.
---
---The first color starts the text and the last one ends it. Spaces are not colored. At depth 0 the text
---comes back as it is.
---
---# Examples
---
---```lua
---color.gradient("ab", {"#ff0000", "#0000ff"}, 16777216) --> "\27[38;2;255;0;0ma\27[38;2;0;0;255mb\27[0m"
---```
---
---At depth 0 the text is unchanged:
---
---```lua
---color.gradient("ab", {"red", "blue"}, 0) --> "ab"
---```
---
---# Raises
---
---Raises if `text` is not a string, or if `colors` has fewer than two colors.
---@param text string
---@param colors (string|integer|std.color.Color)[] at least two colors, from the first to the last
---@param depth? integer 0, 16, 256 or 16777216; the depth of stdout when nil
---@return string gradient
function color.gradient(text, colors, depth)
  if type(text) ~= "string" then
    error(("bad argument #1 to 'gradient' (string expected, got %s)"):format(type(text)), 2)
  end
  if type(colors) ~= "table" or #colors < 2 then
    error("bad argument #2 to 'gradient' (at least two colors expected)", 2)
  end
  local stops = {}
  for i, value in ipairs(colors) do stops[i] = coerce(value, "gradient", 2) end
  depth = depth or default_depth()
  if depth == 0 then
    return text
  end
  local chars = {}
  for char in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do chars[#chars + 1] = char end
  local out = {}
  for i, char in ipairs(chars) do
    local t = #chars > 1 and (i - 1) / (#chars - 1) or 0
    local position = t * (#stops - 1)
    local from = math.min(math.floor(position), #stops - 2)
    local c = stops[from + 1]:mix(stops[from + 2], position - from)
    if char:match("^%s$") then
      out[#out + 1] = char
    else
      out[#out + 1] = sgr({ fg = c }, depth, "color.gradient", 2) .. char
    end
  end
  return table.concat(out) .. "\27[0m"
end

return color
