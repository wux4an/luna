-- @std.color: colors for terminal programs (docs/specs/std-color.md).
-- Color values and their math (RGB, HSL, hex, mixing, contrast), the
-- terminal palette and downsampling, styles made once and used as
-- functions, themes, colors that adapt to a light or dark background, and
-- gradients. Pure Lua: @std.tty is loaded only when a style needs the
-- terminal's color depth or background (tty paints through this module).

---@class std.color
local color = {}

-- The terminal ---------------------------------------------------------------

-- The 16 colors by name: palette colors, which follow the user's terminal
-- theme.
local NAMES = {black = 0, red = 1, green = 2, yellow = 3, blue = 4, magenta = 5, cyan = 6, white = 7, gray = 8,
               grey = 8, bright_black = 8, bright_red = 9, bright_green = 10, bright_yellow = 11, bright_blue = 12,
               bright_magenta = 13, bright_cyan = 14, bright_white = 15}

-- xterm's default palette for the 16 colors, to downsample to them.
local PALETTE = {{0, 0, 0}, {205, 0, 0}, {0, 205, 0}, {205, 205, 0}, {0, 0, 238}, {205, 0, 205}, {0, 205, 205},
                 {229, 229, 229}, {127, 127, 127}, {255, 0, 0}, {0, 255, 0}, {255, 255, 0}, {92, 92, 255},
                 {255, 0, 255}, {0, 255, 255}, {255, 255, 255}}
local CUBE = {0, 95, 135, 175, 215, 255}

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
    aliceblue = 0xf0f8ff, antiquewhite = 0xfaebd7, aqua = 0x00ffff, aquamarine = 0x7fffd4, azure = 0xf0ffff,
    beige = 0xf5f5dc, bisque = 0xffe4c4, blanchedalmond = 0xffebcd, blueviolet = 0x8a2be2, brown = 0xa52a2a,
    burlywood = 0xdeb887, cadetblue = 0x5f9ea0, chartreuse = 0x7fff00, chocolate = 0xd2691e, coral = 0xff7f50,
    cornflowerblue = 0x6495ed, cornsilk = 0xfff8dc, crimson = 0xdc143c, darkblue = 0x00008b, darkcyan = 0x008b8b,
    darkgoldenrod = 0xb8860b, darkgray = 0xa9a9a9, darkgreen = 0x006400, darkgrey = 0xa9a9a9, darkkhaki = 0xbdb76b,
    darkmagenta = 0x8b008b, darkolivegreen = 0x556b2f, darkorange = 0xff8c00, darkorchid = 0x9932cc,
    darkred = 0x8b0000, darksalmon = 0xe9967a, darkseagreen = 0x8fbc8f, darkslateblue = 0x483d8b,
    darkslategray = 0x2f4f4f, darkslategrey = 0x2f4f4f, darkturquoise = 0x00ced1, darkviolet = 0x9400d3,
    deeppink = 0xff1493, deepskyblue = 0x00bfff, dimgray = 0x696969, dimgrey = 0x696969, dodgerblue = 0x1e90ff,
    firebrick = 0xb22222, floralwhite = 0xfffaf0, forestgreen = 0x228b22, fuchsia = 0xff00ff, gainsboro = 0xdcdcdc,
    ghostwhite = 0xf8f8ff, gold = 0xffd700, goldenrod = 0xdaa520, greenyellow = 0xadff2f, honeydew = 0xf0fff0,
    hotpink = 0xff69b4, indianred = 0xcd5c5c, indigo = 0x4b0082, ivory = 0xfffff0, khaki = 0xf0e68c,
    lavender = 0xe6e6fa, lavenderblush = 0xfff0f5, lawngreen = 0x7cfc00, lemonchiffon = 0xfffacd,
    lightblue = 0xadd8e6, lightcoral = 0xf08080, lightcyan = 0xe0ffff, lightgoldenrodyellow = 0xfafad2,
    lightgray = 0xd3d3d3, lightgreen = 0x90ee90, lightgrey = 0xd3d3d3, lightpink = 0xffb6c1, lightsalmon = 0xffa07a,
    lightseagreen = 0x20b2aa, lightskyblue = 0x87cefa, lightslategray = 0x778899, lightslategrey = 0x778899,
    lightsteelblue = 0xb0c4de, lightyellow = 0xffffe0, lime = 0x00ff00, limegreen = 0x32cd32, linen = 0xfaf0e6,
    maroon = 0x800000, mediumaquamarine = 0x66cdaa, mediumblue = 0x0000cd, mediumorchid = 0xba55d3,
    mediumpurple = 0x9370db, mediumseagreen = 0x3cb371, mediumslateblue = 0x7b68ee, mediumspringgreen = 0x00fa9a,
    mediumturquoise = 0x48d1cc, mediumvioletred = 0xc71585, midnightblue = 0x191970, mintcream = 0xf5fffa,
    mistyrose = 0xffe4e1, moccasin = 0xffe4b5, navajowhite = 0xffdead, navy = 0x000080, oldlace = 0xfdf5e6,
    olive = 0x808000, olivedrab = 0x6b8e23, orange = 0xffa500, orangered = 0xff4500, orchid = 0xda70d6,
    palegoldenrod = 0xeee8aa, palegreen = 0x98fb98, paleturquoise = 0xafeeee, palevioletred = 0xdb7093,
    papayawhip = 0xffefd5, peachpuff = 0xffdab9, peru = 0xcd853f, pink = 0xffc0cb, plum = 0xdda0dd,
    powderblue = 0xb0e0e6, purple = 0x800080, rebeccapurple = 0x663399, rosybrown = 0xbc8f8f, royalblue = 0x4169e1,
    saddlebrown = 0x8b4513, salmon = 0xfa8072, sandybrown = 0xf4a460, seagreen = 0x2e8b57, seashell = 0xfff5ee,
    sienna = 0xa0522d, silver = 0xc0c0c0, skyblue = 0x87ceeb, slateblue = 0x6a5acd, slategray = 0x708090,
    slategrey = 0x708090, snow = 0xfffafa, springgreen = 0x00ff7f, steelblue = 0x4682b4, tan = 0xd2b48c,
    teal = 0x008080, thistle = 0xd8bfd8, tomato = 0xff6347, turquoise = 0x40e0d0, violet = 0xee82ee,
    wheat = 0xf5deb3, whitesmoke = 0xf5f5f5, yellowgreen = 0x9acd32,
}

-- Values ------------------------------------------------------------------------

---A color: red, green and blue from 0 to 255 (fractions kept, rounded when
---written).
---@class std.color.Color
---@field r number
---@field g number
---@field b number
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
    return setmetatable({r = clamp(r, 0, 255), g = clamp(g, 0, 255), b = clamp(b, 0, 255)}, Color)
end

local function is_color(value)
    return getmetatable(value) == Color
end

Color.__tostring = function(self) return self:hex() end
Color.__eq = function(a, b) return a:hex() == b:hex() end

---A color from its red, green and blue (0–255).
---
---```lua
---local orange = color.rgb(255, 135, 0)
---```
---@param r number
---@param g number
---@param b number
---@return std.color.Color
function color.rgb(r, g, b)
    for i, v in ipairs({r, g, b}) do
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

---A color from its hue (degrees), saturation and lightness (0–1).
---
---```lua
---local teal = color.hsl(180, 1, 0.25)
---```
---@param h number
---@param s number
---@param l number
---@return std.color.Color
function color.hsl(h, s, l)
    for i, v in ipairs({h, s, l}) do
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

---A color from `#rgb`, `#rrggbb`, `rgb(r, g, b)`, `hsl(h, s%, l%)`, a
---terminal index (0–255), a terminal color name (`"red"`,
---`"bright_blue"`: xterm's colors) or a CSS name (`"orange"`); a color is
---returned as it is.
---
---```lua
---local c = assert(color.parse("hsl(32, 100%, 50%)"))
---```
---@param value string|integer|std.color.Color
---@return std.color.Color? color
---@return string? message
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

---`#rrggbb`.
---@return string
function Color:hex()
    return ("#%02x%02x%02x"):format(math.floor(self.r + 0.5), math.floor(self.g + 0.5), math.floor(self.b + 0.5))
end

---Red, green and blue, rounded (0–255).
---@return integer r
---@return integer g
---@return integer b
function Color:rgb()
    return math.floor(self.r + 0.5), math.floor(self.g + 0.5), math.floor(self.b + 0.5)
end

---Hue (degrees, 0–360), saturation and lightness (0–1).
---@return number h
---@return number s
---@return number l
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

---Lighter by `amount` of lightness (0–1, as Sass's `lighten`).
---@param amount number
---@return std.color.Color
function Color:lighten(amount) return with_hsl(self, 0, 0, amount) end
---Darker by `amount` of lightness.
---@param amount number
---@return std.color.Color
function Color:darken(amount) return with_hsl(self, 0, 0, -amount) end
---More saturated by `amount` (0–1).
---@param amount number
---@return std.color.Color
function Color:saturate(amount) return with_hsl(self, 0, amount, 0) end
---Less saturated by `amount` (0–1).
---@param amount number
---@return std.color.Color
function Color:desaturate(amount) return with_hsl(self, 0, -amount, 0) end
---The hue turned by `degrees`.
---@param degrees number
---@return std.color.Color
function Color:rotate(degrees) return with_hsl(self, degrees, 0, 0) end
---Without saturation.
---@return std.color.Color
function Color:grayscale() return with_hsl(self, 0, -1, 0) end

---The opposite color.
---@return std.color.Color
function Color:invert()
    return new(255 - self.r, 255 - self.g, 255 - self.b)
end

---A mix with `other`: `t` = 0 is this color, 1 the other (default 0.5).
---
---```lua
---print(color.parse("red"):mix("blue"):hex())
---```
---@param other string|integer|std.color.Color
---@param t? number
---@return std.color.Color
function Color:mix(other, t)
    other = coerce(other, "mix", 1)
    t = t or 0.5
    return new(self.r + (other.r - self.r) * t, self.g + (other.g - self.g) * t, self.b + (other.b - self.b) * t)
end

---Relative luminance (WCAG 2), 0 (black) to 1 (white).
---@return number
function Color:luminance()
    local function channel(v)
        v = v / 255
        return v <= 0.03928 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4
    end
    return 0.2126 * channel(self.r) + 0.7152 * channel(self.g) + 0.0722 * channel(self.b)
end

---Whether text on it reads better in white than in black.
---@return boolean
function Color:is_dark()
    return self:luminance() < 0.179
end

---The nearest index of the 256-color palette.
---@return integer
function Color:ansi256()
    return nearest256(self.r, self.g, self.b)
end

---The nearest of the 16 terminal colors (xterm's values).
---@return integer
function Color:ansi16()
    return nearest16(self.r, self.g, self.b)
end

---The WCAG contrast ratio of two colors, 1 to 21 (4.5 is enough for
---text).
---
---```lua
---print(color.contrast("#ffffff", "#767676")) --> 4.54…
---```
---@param a string|integer|std.color.Color
---@param b string|integer|std.color.Color
---@return number
function color.contrast(a, b)
    local la, lb = coerce(a, "contrast", 1):luminance(), coerce(b, "contrast", 2):luminance()
    if la < lb then la, lb = lb, la end
    return (la + 0.05) / (lb + 0.05)
end

-- Adaptive colors ----------------------------------------------------------------

---A color for a light and one for a dark terminal background.
---@class std.color.Adaptive
---@field light string|integer|std.color.Color
---@field dark string|integer|std.color.Color
local Adaptive = {}
Adaptive.__index = Adaptive

---A color chosen by the terminal's background (`tty.background()`;
---`dark` when it is not known).
---
---```lua
---local accent = color.adaptive({light = "#005f87", dark = "#5fd7ff"})
---```
---@param choices {light: string|integer|std.color.Color, dark: string|integer|std.color.Color}
---@return std.color.Adaptive
function color.adaptive(choices)
    if type(choices) ~= "table" or choices.light == nil or choices.dark == nil then
        error("bad argument #1 to 'adaptive' (a table with light and dark expected)", 2)
    end
    return setmetatable({light = choices.light, dark = choices.dark}, Adaptive)
end

---The color for a background ("light" or "dark").
---@param background? "light"|"dark"
---@return string|integer|std.color.Color
function Adaptive:pick(background)
    return background == "light" and self.light or self.dark
end

-- Painting --------------------------------------------------------------------------

local ATTRIBUTES = {{"bold", 1}, {"dim", 2}, {"italic", 3}, {"underline", 4}, {"inverse", 7}, {"strike", 9}}
local SPEC_KEYS = {fg = true, bg = true, bold = true, dim = true, italic = true, underline = true, inverse = true,
                   strike = true, depth = true}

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

---@class std.color.Spec
---@field fg? string|integer|std.color.Color|std.color.Adaptive
---@field bg? string|integer|std.color.Color|std.color.Adaptive
---@field bold? boolean
---@field dim? boolean
---@field italic? boolean
---@field underline? boolean
---@field inverse? boolean
---@field strike? boolean
---@field depth? integer for tty.style: the depth to paint for

---`text` in a style, for a depth (0, 16, 256 or 16777216; default
---`tty.colors()` of stdout). At depth 0 the text comes back as it is.
---Styles can be nested.
---
---```lua
---print(color.paint("error", {fg = "red", bold = true}))
---```
---@param text string
---@param spec std.color.Spec
---@param depth? integer
---@return string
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

---A style: call it with text to paint the text (for stdout's depth).
---@class std.color.Style
---@field spec std.color.Spec
---@overload fun(text: string|number): string
local Style = {}
Style.__index = Style
Style.__call = function(self, text)
    return paint(tostring(text), self.spec, default_depth(), "color.style", 2)
end

---A style made once and used as a function.
---
---```lua
---local heading = color.style({fg = "cyan", bold = true})
---print(heading("Usage:") .. " notes <command>")
---```
---@param spec std.color.Spec
---@return std.color.Style
function color.style(spec)
    check_spec(spec, "color.style", 3)
    local copy = {}
    for key, value in pairs(spec) do copy[key] = value end
    -- A mistake in a color shows here, not when the style is first used.
    for _, key in ipairs({"fg", "bg"}) do
        local value = copy[key]
        if value ~= nil and getmetatable(value) ~= Adaptive and not (type(value) == "string" and NAMES[value])
            and not color.parse(value) then
            error(("color.style: invalid color %s"):format(tostring(value)), 2)
        end
    end
    return setmetatable({spec = copy}, Style --[[@as table]])
end

---This style with more (or other) attributes.
---
---```lua
---local warning = heading:with({fg = "yellow"})
---```
---@param spec std.color.Spec
---@return std.color.Style
function Style:with(spec)
    check_spec(spec, "Style:with", 3)
    local merged = {}
    for key, value in pairs(self.spec) do merged[key] = value end
    for key, value in pairs(spec) do merged[key] = value end
    return color.style(merged)
end

---`text` in this style for a depth.
---@param text string
---@param depth integer
---@return string
function Style:render(text, depth)
    return paint(tostring(text), self.spec, depth, "Style:render", 2)
end

---The escape that opens this style at a depth ("" when it has nothing);
---close it with `"\27[0m"`.
---@param depth? integer
---@return string
function Style:sgr(depth)
    return depth == 0 and "" or sgr(self.spec, depth or default_depth(), "Style:sgr", 2)
end

---Styles by name, from specs or styles.
---
---```lua
---local theme = color.theme({heading = {fg = "cyan", bold = true}, muted = {fg = 245, italic = true}})
---print(theme.heading("Commands:"))
---```
---@param styles table<string, std.color.Spec|std.color.Style>
---@return table<string, std.color.Style>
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

---`text` with its characters colored along `colors` (at least two),
---evenly; for a depth (default stdout's).
---
---```lua
---print(color.gradient("Luna", {"#7f5af0", "#2cb67d"}))
---```
---@param text string
---@param colors (string|integer|std.color.Color)[]
---@param depth? integer
---@return string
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
            out[#out + 1] = sgr({fg = c}, depth, "color.gradient", 2) .. char
        end
    end
    return table.concat(out) .. "\27[0m"
end

return color
