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

-- Scripts a POSIX locale names with its @modifier.
local MODIFIER_SCRIPTS = {latin = "Latn", cyrillic = "Cyrl", devanagari = "Deva", arabic = "Arab"}

-- A locale name as a tag: language (2 or 3 letters), then a script (4
-- letters) and a region (2 letters or 3 digits), each optional:
-- "es_PA.UTF-8" -> "es-PA", "sr_RS@latin" -> "sr-Latn-RS",
-- "zh_Hant_TW" -> "zh-Hant-TW"; nil when it is not one ("C", "POSIX",
-- "english", "en-").
local function normalize(name)
    local modifier = name:match("@(%a+)")
    local base = name:gsub("@.*$", ""):gsub("%..*$", "")
    local parts = {}
    for part in (base:gsub("_", "-") .. "-"):gmatch("([^-]*)-") do parts[#parts + 1] = part end
    local language = parts[1] and parts[1]:match("^%a%a%a?$")
    if not language then return nil end
    local tag, i = {language:lower()}, 2
    if parts[i] and parts[i]:match("^%a%a%a%a$") then
        tag[#tag + 1] = parts[i]:sub(1, 1):upper() .. parts[i]:sub(2):lower()
        i = i + 1
    elseif modifier and MODIFIER_SCRIPTS[modifier:lower()] then
        tag[#tag + 1] = MODIFIER_SCRIPTS[modifier:lower()]
    end
    if parts[i] and (parts[i]:match("^%a%a$") or parts[i]:match("^%d%d%d$")) then
        tag[#tag + 1] = parts[i]:upper()
        i = i + 1
    end
    if parts[i] ~= nil then return nil end
    return table.concat(tag, "-")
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
        -- Digits without an exponent, whatever the size (1e-7, 2^60, 1e20).
        if value % 1 == 0 then
            s = ("%.0f"):format(value)
        else
            s = ("%.15g"):format(value)
            if s:find("e") then s = ("%.20f"):format(value):gsub("0+$", "") end
        end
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

-- The forms of a tag, longest first: "es-419-x" -> "es-419-x", "es-419", "es".
local function forms(tag)
    local list = {}
    local key = tag
    while key do
        list[#list + 1] = key
        key = key:match("^(.+)%-[^%-]+$")
    end
    return list
end

---The user's locales, best first, from the first of `LC_ALL`,
---`LC_MESSAGES` and `LANG` that is set and not empty (POSIX's order): a
---tag and its language. `C`, `POSIX` and anything that is no tag give an
---empty list. `getenv` reads the variables instead of `os.getenv` (a
---program's own environment, a test's).
---
---```lua
----- LANG=es_PA.UTF-8
---i18n.locale()   --> {"es-PA", "es"}
---```
---@param getenv? fun(name: string): string?
---@return string[]
function i18n.locale(getenv)
    getenv = getenv or os.getenv
    local value
    for _, name in ipairs({"LC_ALL", "LC_MESSAGES", "LANG"}) do
        value = getenv(name)
        if value and value ~= "" then break end
        value = nil
    end
    if not value then return {} end
    local tag = normalize(value)
    if not tag then return {} end
    return forms(tag)
end

-- {name} replaced by tostring(values[name]) when it has one; {{ and }}
-- are braces; anything else is left as written.
-- One pass, so a value is never read again as a placeholder or a brace.
local function fill(text, values)
    if not text:find("[{}]") then return text end
    local out, pos = {}, 1
    while pos <= #text do
        local at = text:find("[{}]", pos)
        if not at then
            out[#out + 1] = text:sub(pos)
            break
        end
        out[#out + 1] = text:sub(pos, at - 1)
        local pair = text:sub(at, at + 1)
        local name = text:match("^{([%a_][%w_]*)}", at)
        if pair == "{{" or pair == "}}" then
            out[#out + 1], pos = pair:sub(1, 1), at + 2
        elseif name then
            local value = values and values[name]
            out[#out + 1] = value == nil and "{" .. name .. "}" or tostring(value)
            pos = at + #name + 2
        else
            out[#out + 1], pos = text:sub(at, at), at + 1
        end
    end
    return table.concat(out)
end

local NEW_OPTIONS = {locale = true, source = true}

---A translator: `t(text, values?)` translates, `t.plural(...)` picks a
---plural form.
---@class std.i18n.translator
---@field locale string the user's tag that chose the language (or the source's)
---@field language string the catalog's tag, or the source's
---@field plural fun(one: string, other: string, n: number|string, values?: table): string
---@overload fun(text: string, values?: table): string

---A translator for the user's language. `catalogs` maps a language tag
---(`"es"`, `"pt-BR"`) to a table from source text to its translation (a
---string, or for plurals a table of CLDR categories); a catalog may bring
---its own plural rule as `plural = function(n) return category end`.
---The catalog is the first that matches the user's locales, tag by tag
---(`es-PA`, then `es`); a locale in the source language, or none, keeps
---the source text. A missing entry or value never raises: the source
---text, or the placeholder as written, is shown (`i18n.check` is where
---they fail).
---
---```lua
---local t = i18n.new({es = {["Hello, {name}!"] = "¡Hola, {name}!",
---    ["{n} file"] = {one = "{n} archivo", other = "{n} archivos"}}})
---print(t("Hello, {name}!", {name = "Ana"}))      -- ¡Hola, Ana!   (LANG=es_ES.UTF-8)
---print(t.plural("{n} file", "{n} files", 3))      -- 3 archivos
---print(t.locale, t.language)                      -- es-ES   es
---```
---@param catalogs table<string, table>
---@param opts? {locale?: string|string[], source?: string} `locale` (default `i18n.locale()`), `source` (the code's language, default "en")
---@return std.i18n.translator
function i18n.new(catalogs, opts)
    if type(catalogs) ~= "table" then
        error(("bad argument #1 to 'i18n.new' (table expected, got %s)"):format(type(catalogs)), 2)
    end
    local by_tag = {}
    for tag, catalog in pairs(catalogs) do
        if type(tag) ~= "string" or type(catalog) ~= "table" then
            error(("i18n.new: catalogs: a table per language tag expected, got %s for %s"):format(
                type(catalog), tostring(tag)), 2)
        end
        local normal = normalize(tag)
        if not normal then error(("i18n.new: catalogs: %q is not a language tag"):format(tag), 2) end
        if by_tag[normal:lower()] then
            error(("i18n.new: catalogs: %s and %s are the same tag"):format(by_tag[normal:lower()].given, tag), 2)
        end
        by_tag[normal:lower()] = {tag = normal, given = tag, catalog = catalog}
    end
    opts = opts or {}
    if type(opts) ~= "table" then error(("bad argument #2 to 'i18n.new' (table expected, got %s)"):format(type(opts)), 2) end
    for k in pairs(opts) do
        if not NEW_OPTIONS[k] then error(("i18n.new: unknown option '%s'"):format(tostring(k)), 2) end
    end
    local source = opts.source or "en"
    if type(source) ~= "string" then error("i18n.new: source: a language tag expected", 2) end
    local wanted = opts.locale
    if wanted == nil then
        wanted = i18n.locale()
    elseif type(wanted) == "string" then
        wanted = {wanted}
    elseif type(wanted) ~= "table" then
        error(("i18n.new: locale: a tag or a list of tags expected, got %s"):format(type(wanted)), 2)
    end

    -- The first of the user's tags that the source or a catalog answers.
    local locale, language, catalog = source, source, nil
    for _, value in ipairs(wanted) do
        local tag = type(value) == "string" and normalize(value)
        if tag then
            local found = false
            for _, form in ipairs(forms(tag)) do
                if form:lower() == source:lower() then
                    found = true
                    break
                end
                local entry = by_tag[form:lower()]
                if entry then
                    language, catalog, found = entry.tag, entry.catalog, true
                    break
                end
            end
            if found then
                locale = tag
                break
            end
        end
    end
    local own = catalog and type(catalog.plural) == "function" and catalog.plural
    -- A category for any n, never a raise: "other" when n is no number.
    local function rule(n)
        local ok, category = pcall(own or i18n.plural, own and n or language, n)
        return ok and category or "other"
    end
    local function source_category(n)
        local ok, category = pcall(i18n.plural, source, n)
        return ok and category or "other"
    end

    local t = {locale = locale, language = language}

    ---A plural, keyed by the singular `one`: the catalog's entry is a table
    ---of categories; in the source language `one` or `other`. `{n}` is `n`
    ---unless `values.n` is given.
    ---@param one string
    ---@param other string
    ---@param n number|string
    ---@param values? table
    ---@return string
    function t.plural(one, other, n, values)
        if type(one) ~= "string" or type(other) ~= "string" then
            error("bad arguments to 't.plural' (the singular and the plural texts expected)", 2)
        end
        if values ~= nil and type(values) ~= "table" then
            error(("bad argument #4 to 't.plural' (table expected, got %s)"):format(type(values)), 2)
        end
        local all = {n = n}
        for k, v in pairs(values or {}) do all[k] = v end
        local entry = catalog and catalog[one]
        local text
        if type(entry) == "table" then
            text = entry[rule(n)] or entry.other
        elseif type(entry) == "string" then
            text = entry
        end
        if not text then
            text = source_category(n) == "one" and one or other
        end
        return fill(text, all)
    end

    setmetatable(t, {__call = function(_, text, values)
        if type(text) ~= "string" then
            error(("bad argument #1 to 't' (string expected, got %s)"):format(type(text)), 2)
        end
        if values ~= nil and type(values) ~= "table" then
            error(("bad argument #2 to 't' (table expected, got %s)"):format(type(values)), 2)
        end
        local entry = catalog and catalog[text]
        return fill(type(entry) == "string" and entry or text, values)
    end})
    return t --[[@as std.i18n.translator]]
end

return i18n
