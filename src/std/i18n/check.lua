-- @std.i18n.check: catalogs against their source (docs/specs/std-i18n.md).
-- A module of its own so that a program which only translates does not
-- carry its lexer, @std.fs and @std.utf8 into its binary; a test
-- requires it.
local check_module = {}

local CATEGORIES = {zero = true, one = true, two = true, few = true, many = true, other = true}
local CHECK_OPTIONS = {source = true, names = true, width = true, tolerance = true}
-- Lua 5.1's escapes (the runtime's): \x and \z are 5.2's, so "\x41" is
-- "x41" here, as luna reads it.
local ESCAPES = {a = "\a", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t", v = "\v",
    ["\\"] = "\\", ['"'] = '"', ["'"] = "'"}

-- The end of a long bracket opened at `at` ("[[", "[==["): the position
-- after its closing, and the text inside; nil when `at` opens none.
local function long_bracket(src, at)
    local eq = src:match("^%[(=*)%[", at)
    if not eq then return nil end
    local open_end = at + #eq + 2
    local close_at, close_end = src:find("]" .. eq .. "]", open_end, true)
    if not close_at then return #src + 1, src:sub(open_end) end
    -- Lua reads any line break (\n, \r\n, \n\r, \r) as "\n", and skips one
    -- right after the opening bracket.
    local body = src:sub(open_end, close_at - 1):gsub("\r\n", "\n"):gsub("\n\r", "\n"):gsub("\r", "\n")
    return close_end + 1, (body:gsub("^\n", ""))
end

-- A quoted string's value (Lua's escapes) and the position after it.
local function quoted(src, at)
    local quote, out, pos = src:sub(at, at), {}, at + 1
    while pos <= #src do
        local c = src:sub(pos, pos)
        if c == quote then return table.concat(out), pos + 1 end
        if c == "\n" or c == "\r" then break end
        if c == "\\" then
            local e = src:sub(pos + 1, pos + 1)
            if ESCAPES[e] then
                out[#out + 1], pos = ESCAPES[e], pos + 2
            elseif e == "\n" or e == "\r" then
                -- An escaped line break, of any kind, is "\n".
                local pair = src:sub(pos + 1, pos + 2)
                out[#out + 1], pos = "\n", pos + ((pair == "\r\n" or pair == "\n\r") and 3 or 2)
            elseif e:match("%d") then
                local digits = src:match("^%d%d?%d?", pos + 1)
                out[#out + 1], pos = string.char(tonumber(digits) % 256), pos + 1 + #digits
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

-- Every .lua file of `source` (a file, a directory, or a list of them),
-- links followed; and the paths that could not be read, with why.
local function source_files(source, fs)
    local files, unreadable = {}, {}
    local list = type(source) == "table" and source or {source}
    for _, item in ipairs(list) do
        local stat, message = fs.stat(item)
        if not stat then error(("i18n.check: source: %s"):format(tostring(message)), 3) end
        if stat.type == "dir" then
            for entry in fs.walk(item, {follow = true}) do
                if entry.err then
                    unreadable[#unreadable + 1] = {entry.path, entry.err}
                elseif entry.name:match("%.lua$") and (entry.type == "file"
                    or entry.type == "link" and fs.is_file(entry.path)) then
                    files[#files + 1] = entry.path
                end
            end
        else
            files[#files + 1] = item
        end
    end
    table.sort(files)
    return files, unreadable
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

-- The lines of a text as it shows, placeholders taken out: escaped braces
-- are set aside first, so "{{name}}" counts as the 6 columns it shows.
local function lines(text)
    local plain = text:gsub("{{", "\1"):gsub("}}", "\2"):gsub("{[%a_][%w_]*}", ""):gsub("\1", "{"):gsub("\2", "}")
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
---local check = require("@std.i18n.check")
---test("translations fit", function()
---    test.eq(check({es = require("locales.es")}, {source = "src"}), {})
---end)
---```
---@param catalogs table<string, table>
---@param opts? {source?: string|string[], names?: string[], width?: boolean, tolerance?: number}
---@return string[] problems
local function check(catalogs, opts)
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
    if opts.width ~= nil and type(opts.width) ~= "boolean" then
        error("i18n.check: width: a boolean expected", 2)
    end
    if opts.names ~= nil then
        local ok = type(opts.names) == "table" and #opts.names > 0
        for _, name in ipairs(type(opts.names) == "table" and opts.names or {}) do
            ok = ok and type(name) == "string" and name:match("^[%a_][%w_]*[%w_.]*$") ~= nil
        end
        if not ok then error("i18n.check: names: a list of names (\"t\", \"i18n.t\") expected", 2) end
    end
    if opts.source ~= nil then
        local ok = type(opts.source) == "string" or type(opts.source) == "table"
        for _, item in ipairs((type(opts.source) == "table" and opts.source or {}) --[[@as string[] ]]) do
            ok = ok and type(item) == "string"
        end
        if not ok then error("i18n.check: source: a path or a list of paths expected", 2) end
    end
    local utf8 = require("@std.utf8")
    local found, unreadable_sources
    if opts.source ~= nil then
        local fs = require("@std.fs")
        found = {}
        local files
        files, unreadable_sources = source_files(opts.source, fs)
        for _, file in ipairs(files) do
            local src, err = fs.read(file)
            if src then
                scan(src, opts.names or {"t"}, found)
            else
                unreadable_sources[#unreadable_sources + 1] = {file, err}
            end
        end
    end

    local problems = {}
    local function problem(language, text, message)
        problems[#problems + 1] = {language, text, ("%s: %s: %s"):format(language, show(text), message)}
    end
    -- A source no one can read hides its texts: never a silent pass.
    for _, item in ipairs(unreadable_sources or {}) do
        problem("source", item[1], "cannot read: " .. tostring(item[2]))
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
            -- In integers where it matters: 30 * 1.1 is 33.000000000000004.
            local slack = math.ceil(source_width * tolerance - 1e-9)
            local limit = source_width + math.max(slack, tolerance > 0 and 2 or 0)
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
                    -- {n} is always there: t.plural fills it with the count.
                    local source_set, source_list = placeholders("{n} " .. (type(forms_of) == "table"
                        and forms_of[1] .. " " .. forms_of[2] or key))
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

return setmetatable(check_module, {__call = function(_, catalogs, opts) return check(catalogs, opts) end})
