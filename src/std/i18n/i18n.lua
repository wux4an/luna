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
    if not value or value:match("^C[.@]") or value == "C" or value == "POSIX" then return {} end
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
        by_tag[tag:gsub("_", "-"):lower()] = {tag = tag:gsub("_", "-"), catalog = catalog}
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
    local rule = catalog and type(catalog.plural) == "function" and catalog.plural
        or function(n) return i18n.plural(language, n) end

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
            text = i18n.plural(source, n) == "one" and one or other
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

-- Checking catalogs -------------------------------------------------------

local CATEGORIES = {zero = true, one = true, two = true, few = true, many = true, other = true}
local CHECK_OPTIONS = {source = true, names = true, width = true, tolerance = true}
local ESCAPES = {a = "\a", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t", v = "\v",
    ["\\"] = "\\", ['"'] = '"', ["'"] = "'", ["\n"] = "\n"}

-- The end of a long bracket opened at `at` ("[[", "[==["): the position
-- after its closing, and the text inside; nil when `at` opens none.
local function long_bracket(src, at)
    local eq = src:match("^%[(=*)%[", at)
    if not eq then return nil end
    local open_end = at + #eq + 2
    local close_at, close_end = src:find("]" .. eq .. "]", open_end, true)
    if not close_at then return #src + 1, src:sub(open_end) end
    local body = src:sub(open_end, close_at - 1):gsub("^\r?\n", "")
    return close_end + 1, body
end

-- A quoted string's value (Lua's escapes) and the position after it.
local function quoted(src, at)
    local quote, out, pos = src:sub(at, at), {}, at + 1
    while pos <= #src do
        local c = src:sub(pos, pos)
        if c == quote then return table.concat(out), pos + 1 end
        if c == "\n" then break end
        if c == "\\" then
            local e = src:sub(pos + 1, pos + 1)
            if ESCAPES[e] then
                out[#out + 1], pos = ESCAPES[e], pos + 2
            elseif e:match("%d") then
                local digits = src:match("^%d%d?%d?", pos + 1)
                out[#out + 1], pos = string.char(tonumber(digits) % 256), pos + 1 + #digits
            elseif e == "x" and src:match("^%x%x", pos + 2) then
                out[#out + 1], pos = string.char(tonumber(src:sub(pos + 2, pos + 3), 16)), pos + 4
            elseif e == "z" then
                pos = src:find("[^%s]", pos + 2) or #src + 1
            else
                out[#out + 1], pos = e, pos + 2
            end
        else
            out[#out + 1], pos = c, pos + 1
        end
    end
    return table.concat(out), pos
end

-- The tokens of a Lua source that matter here: names, strings and
-- punctuation; comments, numbers and spaces are dropped.
local function tokens(src)
    local list, pos = {}, 1
    while pos <= #src do
        local c = src:sub(pos, pos)
        if c:match("%s") then
            pos = src:find("[^%s]", pos) or #src + 1
        elseif src:sub(pos, pos + 1) == "--" then
            local after = long_bracket(src, pos + 2)
            pos = after or (src:find("\n", pos, true) or #src) + 1
        elseif c == '"' or c == "'" then
            local value, after = quoted(src, pos)
            list[#list + 1], pos = {kind = "string", value = value}, after
        elseif c == "[" and src:match("^%[=*%[", pos) then
            local after, value = long_bracket(src, pos)
            list[#list + 1], pos = {kind = "string", value = value}, after or #src + 1
        elseif c:match("[%a_]") then
            local name = src:match("^[%a_][%w_]*", pos)
            list[#list + 1], pos = {kind = "name", value = name}, pos + #name
        elseif c:match("%d") or (c == "." and src:match("^%.%d", pos)) then
            pos = pos + #src:match("^%.?%d[%w%.]*", pos)
            if src:match("^[%+%-]", pos) and src:sub(pos - 1, pos - 1):match("[eEpP]") then
                pos = pos + #src:match("^[%+%-]%w*", pos)
            end
        else
            -- ".." and "..." are one token: a concatenation is no field access.
            local op = src:match("^%.%.%.?", pos) or c
            list[#list + 1], pos = {kind = "op", value = op}, pos + #op
        end
    end
    return list
end

-- The source texts of a file: `found[text] = {one, other}` for plurals,
-- `true` for plain texts, from calls to any of `names` ("t", "i18n.t")
-- with a literal first argument.
local function scan(src, names, found)
    local list = tokens(src)
    local function at(i, kind, value)
        local tok = list[i]
        return tok and tok.kind == kind and (value == nil or tok.value == value)
    end
    -- A constant text at i: string literals joined by `..` ("a" .. "b"),
    -- and the index after it; nil when it is not one.
    local function literal(i)
        if not at(i, "string") then return nil end
        local parts = {list[i].value}
        i = i + 1
        while at(i, "op", "..") do
            if not at(i + 1, "string") then return nil end
            parts[#parts + 1] = list[i + 1].value
            i = i + 2
        end
        return table.concat(parts), i
    end
    for _, name in ipairs(names) do
        local parts = {}
        for part in name:gmatch("[^.]+") do parts[#parts + 1] = part end
        for i = 1, #list do
            local prev = list[i - 1]
            local matched = not (prev and prev.kind == "op" and (prev.value == "." or prev.value == ":"))
            local j = i
            for k, part in ipairs(parts) do
                if not matched then break end
                if k > 1 then
                    matched = at(j, "op", ".")
                    j = j + 1
                end
                matched = matched and at(j, "name", part)
                j = j + 1
            end
            if matched then
                if at(j, "string") then
                    found[list[j].value] = found[list[j].value] or true
                elseif at(j, "op", "(") then
                    local text, after = literal(j + 1)
                    if text and (at(after, "op", ",") or at(after, "op", ")")) then
                        found[text] = found[text] or true
                    end
                elseif at(j, "op", ".") and at(j + 1, "name", "plural") and at(j + 2, "op", "(") then
                    local one, after = literal(j + 3)
                    local other, after_other
                    if one and at(after, "op", ",") then other, after_other = literal(after + 1) end
                    if other and (at(after_other, "op", ",") or at(after_other, "op", ")")) then
                        found[one] = {one, other}
                    end
                end
            end
        end
    end
end

-- Every .lua file of `source` (a file, a directory, or a list of them).
local function source_files(source, fs)
    local files = {}
    local list = type(source) == "table" and source or {source}
    for _, item in ipairs(list) do
        if type(item) ~= "string" then error("i18n.check: source: paths expected", 3) end
        local stat, message = fs.stat(item)
        if not stat then error(("i18n.check: source: %s"):format(tostring(message)), 3) end
        if stat.type == "dir" then
            for entry in fs.walk(item) do
                if entry.type == "file" and entry.name:match("%.lua$") then files[#files + 1] = entry.path end
            end
        else
            files[#files + 1] = item
        end
    end
    table.sort(files)
    return files
end

-- The placeholders of a text, as a sorted set and as "{a} {b}".
local function placeholders(text)
    local set, list = {}, {}
    local plain = text:gsub("{{", ""):gsub("}}", "")
    for name in plain:gmatch("{([%a_][%w_]*)}") do
        if not set[name] then
            set[name] = true
            list[#list + 1] = name
        end
    end
    table.sort(list)
    for i, name in ipairs(list) do list[i] = "{" .. name .. "}" end
    return set, table.concat(list, " ")
end

local function show(text)
    return '"' .. text:gsub('[\\"]', "\\%0"):gsub("\n", "\\n"):gsub("\t", "\\t"):gsub("\r", "\\r") .. '"'
end

-- The lines of a text as it shows, placeholders taken out.
local function lines(text)
    local plain = text:gsub("{{", "{"):gsub("}}", "}"):gsub("{[%a_][%w_]*}", "")
    local list = {}
    for line in (plain .. "\n"):gmatch("([^\n]*)\n") do list[#list + 1] = line end
    return list
end

---Checks catalogs and returns their problems, one line each, sorted;
---empty when all is well. It reports placeholders that differ from the
---source's (a plural form may leave one out), a plural without `other`
---or with a category CLDR does not have, and, unless `opts.width` is
---false, **a translation with another number of lines than its source or
---a line wider than the source's allows** (`utf8.width`, placeholders not
---counted): the source's width plus `opts.tolerance` (0.25: 25 %, rounded
---up, and at least 2 columns when it is not 0), so a translation takes
---about the space of its source. With
---`opts.source` (a file, a directory or a list of them), the `.lua` files
---are read for calls to the translator (`opts.names`, default `{"t"}`)
---with a constant text (literals, joined with `..` or not), which gives
---missing and stale entries and plural
---forms to measure against.
---
---```lua
---test("translations fit", function()
---    test.eq(i18n.check({es = require("locales.es")}, {source = "src"}), {})
---end)
---```
---@param catalogs table<string, table>
---@param opts? {source?: string|string[], names?: string[], width?: boolean, tolerance?: number}
---@return string[] problems
function i18n.check(catalogs, opts)
    if type(catalogs) ~= "table" then
        error(("bad argument #1 to 'i18n.check' (table expected, got %s)"):format(type(catalogs)), 2)
    end
    opts = opts or {}
    for k in pairs(opts) do
        if not CHECK_OPTIONS[k] then error(("i18n.check: unknown option '%s'"):format(tostring(k)), 2) end
    end
    local tolerance = opts.tolerance or 0.25
    if type(tolerance) ~= "number" or tolerance < 0 then
        error("i18n.check: tolerance: a number of 0 or more expected", 2)
    end
    local utf8 = require("@std.utf8")
    local found
    if opts.source ~= nil then
        local fs = require("@std.fs")
        found = {}
        for _, file in ipairs(source_files(opts.source, fs)) do
            local src = fs.read(file)
            if src then scan(src, opts.names or {"t"}, found) end
        end
    end

    local problems = {}
    local function problem(language, text, message)
        problems[#problems + 1] = {language, text, ("%s: %s: %s"):format(language, show(text), message)}
    end

    -- A translation against its source text: lines and widths.
    local function fits(language, key, translation, source, what)
        if opts.width == false then return end
        local got, want = lines(translation), lines(source)
        if #got ~= #want then
            problem(language, key, ("%d line(s)%s, the source %d"):format(#got, what, #want))
            return
        end
        for i = 1, #got do
            local wide, source_width = utf8.width(got[i]), utf8.width(want[i])
            local limit = math.max(math.ceil(source_width * (1 + tolerance)), source_width + (tolerance > 0 and 2 or 0))
            if wide > limit then
                problem(language, key, ("line %d%s is %d columns, at most %d (the source %d)"):format(
                    i, what, wide, limit, source_width))
            end
        end
    end

    for language, catalog in pairs(catalogs) do
        if type(catalog) ~= "table" then error(("i18n.check: catalogs: a table expected for %s"):format(tostring(language)), 2) end
        for key, entry in pairs(catalog) do
            if key == "plural" and type(entry) == "function" then
                -- the catalog's own rule
            elseif type(key) ~= "string" then
                problem(language, tostring(key), "a text expected as the key")
            elseif found and found[key] == nil then
                problem(language, key, "not in the source")
            elseif type(entry) == "string" then
                if found and type(found[key]) == "table" then
                    problem(language, key, "a plural in the source, a table of forms expected")
                else
                    local _, want = placeholders(key)
                    local _, got = placeholders(entry)
                    if got ~= want then
                        problem(language, key, ("placeholders %s, the source has %s"):format(got, want))
                    end
                    fits(language, key, entry, key, "")
                end
            elseif type(entry) == "table" then
                local forms_of = found and found[key]
                if forms_of == true then
                    problem(language, key, "not a plural in the source, a string expected")
                else
                    if entry.other == nil then problem(language, key, "a plural without other") end
                    local source_set, source_list = placeholders(type(forms_of) == "table"
                        and forms_of[1] .. " " .. forms_of[2] or key)
                    local categories = {}
                    for category in pairs(entry) do categories[#categories + 1] = tostring(category) end
                    table.sort(categories)
                    for _, category in ipairs(categories) do
                        local form = entry[category]
                        if not CATEGORIES[category] then
                            problem(language, key, ("%s is no CLDR category"):format(category))
                        elseif type(form) ~= "string" then
                            problem(language, key, ("%s: a string expected"):format(category))
                        else
                            local set, list = placeholders(form)
                            for name in pairs(set) do
                                if not source_set[name] then
                                    problem(language, key, ("placeholders %s in %s, the source has %s"):format(
                                        list, category, source_list))
                                    break
                                end
                            end
                            -- Measured only against forms the source shows.
                            if type(forms_of) == "table" then
                                fits(language, key, form, category == "one" and forms_of[1] or forms_of[2],
                                    " of " .. category)
                            end
                        end
                    end
                end
            else
                problem(language, key, ("a string or a table of plural forms expected, got %s"):format(type(entry)))
            end
        end
        if found then
            for text in pairs(found) do
                if catalog[text] == nil then problem(language, text, "missing") end
            end
        end
    end
    table.sort(problems, function(a, b)
        if a[1] ~= b[1] then return a[1] < b[1] end
        if a[2] ~= b[2] then return a[2] < b[2] end
        return a[3] < b[3]
    end)
    for i, p in ipairs(problems) do problems[i] = p[3] end
    return problems
end

return i18n
