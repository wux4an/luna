-- @std.i18n: programs in the user's language (docs/specs/std-i18n.md).
-- Plural categories come from CLDR's rules for every language, generated
-- at build time into internal/plural.lua (scripts/xmake/cldr.lua).

local plural_data = require("@std.i18n.internal.plural")

---@class std.i18n
local i18n = {}

-- Locale tags of the rules by their lower-case form ("pt-pt" -> rule).
local rules_by_tag = {}
for tag, index in pairs(plural_data.locales) do
    rules_by_tag[tag:lower()] = plural_data.rules[index]
end

-- "es_PA.UTF-8@euro" -> "es-PA"; nil when it is no tag.
local function normalize(tag)
    tag = tag:gsub("[.@].*$", ""):gsub("_", "-")
    if not tag:match("^%a%a%a?[%w%-]*$") then return nil end
    return tag
end

-- The rule of a tag, else of its shorter forms (es-419 -> es), else nil.
local function rule_of(tag)
    local key = tag:lower()
    while key do
        local rule = rules_by_tag[key]
        if rule then return rule end
        key = key:match("^(.+)%-[^%-]+$")
    end
    return nil
end

-- TR35's operands of a number or a decimal string ("1.50", "1.1c6"):
-- n the absolute value, i its integer digits, v and w the count of
-- visible fraction digits with and without trailing zeros, f and t those
-- digits as a number with and without trailing zeros, e the compact
-- exponent.
local function operands(value)
    local s = value
    if type(value) == "number" then
        if value ~= value or value == math.huge or value == -math.huge then return nil end
        s = (value % 1 == 0 and math.abs(value) < 2 ^ 53) and ("%d"):format(value) or ("%.15g"):format(value)
        if s:find("e") then return nil end
    elseif type(value) ~= "string" then
        return nil
    end
    local int, frac, exp = s:match("^%-?(%d+)%.?(%d*)[ce]?(%d*)$")
    if not int or (s:find("[ce]") and exp == "") then return nil end
    local e = tonumber(exp) or 0
    if e > 0 then
        -- 1.2c3 is 1200: the exponent moves fraction digits into the integer.
        local moved = frac:sub(1, e)
        int = int .. moved .. ("0"):rep(e - #moved)
        frac = frac:sub(e + 1)
    end
    local trimmed = frac:gsub("0+$", "")
    local i = tonumber(int)
    local n = tonumber(int .. (frac ~= "" and "." .. frac or ""))
    return n, i, #frac, #trimmed, tonumber(frac) or 0, tonumber(trimmed) or 0, e
end

---The CLDR plural category (`"zero"`, `"one"`, `"two"`, `"few"`, `"many"`
---or `"other"`) of `n` in a language. `n` is a number or a decimal string:
---a string keeps its visible fraction digits, which some rules read
---(English says "1 file" but "1.0 files"). A tag CLDR does not know falls
---back to its language, then to `"other"`.
---
---```lua
---i18n.plural("en", 1)       --> "one"
---i18n.plural("en", "1.0")   --> "other"
---i18n.plural("ru", 22)      --> "few"
---i18n.plural("pt-PT", 0)    --> "other"
---```
---@param tag string a locale tag: "es", "pt-BR", "es_PA.UTF-8"
---@param n number|string
---@return string category
function i18n.plural(tag, n)
    if type(tag) ~= "string" then
        error(("bad argument #1 to 'i18n.plural' (string expected, got %s)"):format(type(tag)), 2)
    end
    local nn, i, v, w, f, t, e = operands(n)
    if not nn then
        error(("bad argument #2 to 'i18n.plural' (a number or a decimal string expected, got %s)"):format(
            type(n) == "string" and ("%q"):format(n) or tostring(n)), 2)
    end
    local normal = normalize(tag)
    local rule = normal and rule_of(normal)
    if not rule then return "other" end
    return rule(nn, i, v, w, f, t, e)
end

return i18n
