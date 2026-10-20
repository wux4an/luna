-- @std.text: everyday string work, correct for UTF-8 and terminal columns
-- (docs/specs/std-text.md). A Lua module over @std.utf8 (width, case
-- mapping, NFD).
local utf8 = require("@std.utf8")

---@class std.text
local text = {}

local function check_string(value, n, func)
    if type(value) ~= "string" then
        error(("bad argument #%d to '%s' (string expected, got %s)"):format(n, func, type(value)), 3)
    end
end

local function invalid(func, s)
    local _, position = utf8.valid(s)
    return nil, ("text.%s: invalid UTF-8 at position %d"):format(func, position), "invalid"
end

-- The characters of a valid UTF-8 string.
local function chars(s)
    local list = {}
    for c in s:gmatch(utf8.charpattern) do list[#list + 1] = c end
    return list
end

-- --- splitting and lines ------------------------------------------------------

--- Splits `s` at every plain `sep` (no patterns); an empty `sep` splits
--- into characters. `opts.trim` trims each part, `opts.skip_empty` drops
--- empty parts, `opts.max` limits the parts (the last keeps the rest).
---
--- ```lua
--- text.split("a, b,,c", ",", {trim = true, skip_empty = true})  --> {"a", "b", "c"}
--- ```
---@param s string
---@param sep string
---@param opts? {trim?: boolean, skip_empty?: boolean, max?: integer}
---@return string[]? parts
---@return string? message
---@return string? code
function text.split(s, sep, opts)
    check_string(s, 1, "split")
    check_string(sep, 2, "split")
    opts = opts or {}
    local parts = {}
    if sep == "" then
        if not utf8.valid(s) then return invalid("split", s) end
        parts = chars(s)
    else
        local start, max = 1, opts.max or math.huge
        while #parts < max - 1 do
            local first, last = s:find(sep, start, true)
            if not first then break end
            parts[#parts + 1] = s:sub(start, first - 1)
            start = last + 1
        end
        parts[#parts + 1] = s:sub(start)
    end
    if opts.trim or opts.skip_empty then
        local kept = {}
        for _, part in ipairs(parts) do
            if opts.trim then part = text.trim(part) or part end
            if not (opts.skip_empty and part == "") then kept[#kept + 1] = part end
        end
        parts = kept
    end
    return parts
end

--- An iterator over the lines of `s` without their terminators (`\n`,
--- `\r\n`, `\r`); a final empty line is not yielded.
---
--- ```lua
--- for line in text.lines(content) do print(line) end
--- ```
---@param s string
---@return fun(): string?
function text.lines(s)
    check_string(s, 1, "lines")
    local position = 1
    return function()
        if position > #s then return nil end
        local first, last = s:find("\r?\n", position)
        local cr = s:find("\r", position, true)
        if cr and (not first or cr < first) and s:sub(cr + 1, cr + 1) ~= "\n" then
            first, last = cr, cr
        end
        local line
        if first then
            line, position = s:sub(position, first - 1), last + 1
        else
            line, position = s:sub(position), #s + 1
        end
        return line
    end
end

--- Replaces the first `n` (default all) plain occurrences of `old`;
--- returns the text and the number of replacements.
---
--- ```lua
--- text.replace("a.b.c", ".", "-")  --> "a-b-c", 2
--- ```
---@param s string
---@param old string
---@param new string
---@param n? integer
---@return string
---@return integer
function text.replace(s, old, new, n)
    check_string(s, 1, "replace")
    check_string(old, 2, "replace")
    check_string(new, 3, "replace")
    if old == "" then error("text.replace: empty search string", 2) end
    local out, start, count = {}, 1, 0
    n = n or math.huge
    while count < n do
        local first, last = s:find(old, start, true)
        if not first then break end
        out[#out + 1] = s:sub(start, first - 1)
        out[#out + 1] = new
        start, count = last + 1, count + 1
    end
    out[#out + 1] = s:sub(start)
    return table.concat(out), count
end

--- `s` with the magic characters of Lua patterns escaped.
---
--- ```lua
--- ("1+1"):find(text.escape_pattern("+"))  --> 2
--- ```
---@param s string
---@return string
function text.escape_pattern(s)
    check_string(s, 1, "escape_pattern")
    return (s:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"))
end

-- --- whitespace and layout ----------------------------------------------------

-- Unicode White_Space characters.
local WHITESPACE = {}
for _, cp in ipairs({0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x20, 0x85, 0xA0, 0x1680, 0x2000, 0x2001, 0x2002, 0x2003, 0x2004,
    0x2005, 0x2006, 0x2007, 0x2008, 0x2009, 0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000}) do
    WHITESPACE[utf8.char(cp)] = true
end

local function trimmer(func, left, right)
    return function(s, set)
        check_string(s, 1, func)
        if not utf8.valid(s) then return invalid(func, s) end
        local strip = WHITESPACE
        if set ~= nil then
            check_string(set, 2, func)
            strip = {}
            for _, c in ipairs(chars(set)) do strip[c] = true end
        end
        local list = chars(s)
        local first, last = 1, #list
        if left then while first <= last and strip[list[first]] do first = first + 1 end end
        if right then while last >= first and strip[list[last]] do last = last - 1 end end
        return table.concat(list, "", first, last)
    end
end

--- `s` without Unicode whitespace (or the characters of `chars`) at both
--- ends; `ltrim` and `rtrim` trim one end. Invalid UTF-8 returns
--- `nil, message, "invalid"`.
---
--- ```lua
--- text.trim("  hi\n")       --> "hi"
--- text.trim("xxhixx", "x")  --> "hi"
--- ```
---@type fun(s: string, chars?: string): string?, string?, string?
text.trim = trimmer("trim", true, true)
---@type fun(s: string, chars?: string): string?, string?, string?
text.ltrim = trimmer("ltrim", true, false)
---@type fun(s: string, chars?: string): string?, string?, string?
text.rtrim = trimmer("rtrim", false, true)

local function padder(func, side)
    return function(s, width, char)
        check_string(s, 1, func)
        char = char or " "
        check_string(char, 3, func)
        if utf8.width(char) ~= 1 then error(("text.%s: the padding must be one column wide"):format(func), 2) end
        local columns, message, code = utf8.width(s)
        if not columns then return nil, message, code end
        local missing = width - columns
        if missing <= 0 then return s end
        if side == "left" then return char:rep(missing) .. s end
        if side == "right" then return s .. char:rep(missing) end
        local before = math.floor(missing / 2)
        return char:rep(before) .. s .. char:rep(missing - before)
    end
end

--- `s` padded to `width` terminal columns with `char` (default space):
--- `pad_left` aligns right, `pad_right` aligns left, `pad_center` centers
--- (an odd extra column goes right).
---
--- ```lua
--- text.pad_left("日本", 6)  --> "  日本"
--- ```
---@type fun(s: string, width: integer, char?: string): string?, string?, string?
text.pad_left = padder("pad_left", "left")
---@type fun(s: string, width: integer, char?: string): string?, string?, string?
text.pad_right = padder("pad_right", "right")
---@type fun(s: string, width: integer, char?: string): string?, string?, string?
text.pad_center = padder("pad_center", "center")

-- Cuts a word wider than `width` into pieces of at most `width` columns.
local function cut(word, width)
    local pieces, current, used = {}, {}, 0
    for _, c in ipairs(chars(word)) do
        local w = utf8.width(c)
        if used + w > width and used > 0 then
            pieces[#pieces + 1] = table.concat(current)
            current, used = {}, 0
        end
        current[#current + 1] = c
        used = used + w
    end
    pieces[#pieces + 1] = table.concat(current)
    return pieces
end

--- `s` word-wrapped to `width` terminal columns, keeping its line breaks.
--- `opts.indent` prefixes the first line, `opts.hanging` the others (both
--- count in the width); `opts.break_words` (default true) cuts words wider
--- than a line.
---
--- ```lua
--- print(text.wrap(paragraph, 72))
--- ```
---@param s string
---@param width integer
---@param opts? {indent?: string, hanging?: string, break_words?: boolean}
---@return string? wrapped
---@return string? message
---@return string? code
function text.wrap(s, width, opts)
    check_string(s, 1, "wrap")
    if type(width) ~= "number" or width < 1 then error("text.wrap: width must be a positive number", 2) end
    if not utf8.valid(s) then return invalid("wrap", s) end
    opts = opts or {}
    local indent, hanging = opts.indent or "", opts.hanging or ""
    local out, first = {}, true
    local function prefix()
        local p = first and indent or hanging
        first = false
        return p
    end
    for paragraph in (s .. "\n"):gmatch("(.-)\n") do
        local line, used, room = nil, 0, 0
        local function flush()
            if line then out[#out + 1] = line end
            line = nil
        end
        local words = {}
        for word in paragraph:gmatch("[^ \t]+") do words[#words + 1] = word end
        if #words == 0 then
            out[#out + 1] = ""
            first = false
        end
        for _, word in ipairs(words) do
            local w = utf8.width(word)
            if line and used + 1 + w <= room then
                line, used = line .. " " .. word, used + 1 + w
            else
                flush()
                local p = prefix()
                room = width - utf8.width(p)
                local pieces = (w > room and opts.break_words ~= false) and cut(word, math.max(room, 1)) or {word}
                for i, piece in ipairs(pieces) do
                    if i > 1 then
                        flush()
                        p = prefix()
                        room = width - utf8.width(p)
                    end
                    line, used = p .. piece, utf8.width(piece)
                end
            end
        end
        flush()
    end
    return table.concat(out, "\n")
end

--- `s` without the leading whitespace common to its non-blank lines
--- (blank lines become empty).
---
--- ```lua
--- text.dedent("    a\n      b\n")  --> "a\n  b\n"
--- ```
---@param s string
---@return string
function text.dedent(s)
    check_string(s, 1, "dedent")
    local common
    for line in (s .. "\n"):gmatch("(.-)\n") do
        if line:find("%S") then
            local lead = line:match("^[ \t]*")
            if not common then
                common = lead
            else
                local n = 0
                while n < #common and n < #lead and common:sub(n + 1, n + 1) == lead:sub(n + 1, n + 1) do n = n + 1 end
                common = common:sub(1, n)
            end
        end
    end
    common = common or ""
    local lines = {}
    for line in (s .. "\n"):gmatch("(.-)\n") do
        lines[#lines + 1] = line:find("%S") and line:sub(#common + 1) or ""
    end
    return table.concat(lines, "\n")
end

--- `prefix` added to every non-blank line of `s`.
---
--- ```lua
--- text.indent("a\nb", "> ")  --> "> a\n> b"
--- ```
---@param s string
---@param prefix string
---@return string
function text.indent(s, prefix)
    check_string(s, 1, "indent")
    check_string(prefix, 2, "indent")
    local lines = {}
    for line in (s .. "\n"):gmatch("(.-)\n") do
        lines[#lines + 1] = line:find("%S") and prefix .. line or line
    end
    return table.concat(lines, "\n")
end

-- --- case styles and slugs ----------------------------------------------------

local function is_upper(c) return utf8.lower(c) ~= c end
local function is_lower(c) return utf8.upper(c) ~= c end

-- Separators between words: whitespace and ASCII punctuation.
local function is_separator(c)
    return WHITESPACE[c] or (#c == 1 and c:find("[%p]") ~= nil)
end

-- The words of `s`: runs of non-separators, split at lower→upper and
-- before the last capital of an acronym (HTTPServer → HTTP, Server).
local function words(s)
    local list, current = {}, {}
    local function push()
        if #current > 0 then list[#list + 1] = table.concat(current) end
        current = {}
    end
    local cs = chars(s)
    for i, c in ipairs(cs) do
        if is_separator(c) then
            push()
        else
            local prev, next_ = cs[i - 1], cs[i + 1]
            if #current > 0 and is_upper(c) and prev and
                (is_lower(prev) or (is_upper(prev) and next_ and is_lower(next_))) then
                push()
            end
            current[#current + 1] = c
        end
    end
    push()
    return list
end

local function capitalize(word)
    local first = word:match("^" .. utf8.charpattern)
    return utf8.upper(first) .. utf8.lower(word:sub(#first + 1))
end

local function styler(func, transform, separator)
    return function(s)
        check_string(s, 1, func)
        if not utf8.valid(s) then return invalid(func, s) end
        local out = {}
        for i, word in ipairs(words(s)) do out[i] = transform(word, i) end
        return table.concat(out, separator)
    end
end

--- Case styles: `snake` (`"http_server"`), `kebab` (`"http-server"`),
--- `camel` (`"httpServer"`), `pascal` (`"HttpServer"`), `constant`
--- (`"HTTP_SERVER"`), `title` (`"Http Server"`). Words are split at
--- spaces, punctuation and case changes (`"HTTPServer"` → `HTTP`,
--- `Server`); digits stay with their word. Unicode-aware.
---
--- ```lua
--- text.snake("HTTPServerError")  --> "http_server_error"
--- ```
---@type fun(s: string): string?, string?, string?
text.snake = styler("snake", function(w) return utf8.lower(w) end, "_")
---@type fun(s: string): string?, string?, string?
text.kebab = styler("kebab", function(w) return utf8.lower(w) end, "-")
---@type fun(s: string): string?, string?, string?
text.camel = styler("camel", function(w, i) return i == 1 and utf8.lower(w) or capitalize(w) end, "")
---@type fun(s: string): string?, string?, string?
text.pascal = styler("pascal", capitalize, "")
---@type fun(s: string): string?, string?, string?
text.constant = styler("constant", function(w) return utf8.upper(w) end, "_")
---@type fun(s: string): string?, string?, string?
text.title = styler("title", capitalize, " ")

--- A URL slug: lowercase ASCII letters and digits joined by
--- `opts.separator` (`"-"`); accents are removed (NFD), other characters
--- dropped.
---
--- ```lua
--- text.slug("Ñandú: año 2026!")  --> "nandu-ano-2026"
--- ```
---@param s string
---@param opts? {separator?: string}
---@return string? slug
---@return string? message
---@return string? code
function text.slug(s, opts)
    check_string(s, 1, "slug")
    if not utf8.valid(s) then return invalid("slug", s) end
    local separator = (opts and opts.separator) or "-"
    local base = {}
    for _, c in ipairs(chars(utf8.nfd(s))) do
        if #c == 1 then
            base[#base + 1] = c:lower()
        elseif utf8.width(c) ~= 0 then -- combining marks (width 0) go away
            base[#base + 1] = " "
        end
    end
    local parts = {}
    for part in table.concat(base):gmatch("[a-z0-9]+") do parts[#parts + 1] = part end
    return table.concat(parts, separator)
end

-- --- comparison -----------------------------------------------------------------

--- The edit distance between `a` and `b`, in characters.
---
--- ```lua
--- text.levenshtein("kitten", "sitting")  --> 3
--- ```
---@param a string
---@param b string
---@return integer? distance
---@return string? message
---@return string? code
function text.levenshtein(a, b)
    check_string(a, 1, "levenshtein")
    check_string(b, 2, "levenshtein")
    if not utf8.valid(a) then return invalid("levenshtein", a) end
    if not utf8.valid(b) then return invalid("levenshtein", b) end
    local x, y = chars(a), chars(b)
    local previous = {}
    for j = 0, #y do previous[j] = j end
    for i = 1, #x do
        local current = {[0] = i}
        for j = 1, #y do
            local cost = x[i] == y[j] and 0 or 1
            current[j] = math.min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
        end
        previous = current
    end
    return previous[#y]
end

--- `1 - distance / max(length)`, in [0, 1] (1 for two empty strings).
---
--- ```lua
--- text.similarity("color", "colour")  --> 0.833…
--- ```
---@param a string
---@param b string
---@return number? similarity
---@return string? message
---@return string? code
function text.similarity(a, b)
    local distance, message, code = text.levenshtein(a, b)
    if not distance then return nil, message, code end
    local longest = math.max(utf8.len(a) --[[@as integer]], utf8.len(b) --[[@as integer]])
    if longest == 0 then return 1 end
    return 1 - distance / longest
end

-- Lines of a text for diff: the list, and whether the last one lacks a
-- line break.
local function diff_lines(s)
    local lines = {}
    for line in s:gmatch("([^\n]*)\n") do lines[#lines + 1] = line end
    local tail = s:match("([^\n]+)$")
    if tail then lines[#lines + 1] = tail end
    return lines, tail ~= nil
end

-- Myers' O(ND) diff: a list of {op, a_index, b_index} with op " ", "-", "+".
local function myers(a, b)
    local n, m = #a, #b
    local max = n + m
    local v, trace = {[1] = 0}, {}
    for d = 0, max do
        local copy = {}
        for k, x in pairs(v) do copy[k] = x end
        trace[d] = copy
        for k = -d, d, 2 do
            local x
            if k == -d or (k ~= d and (v[k - 1] or -1) < (v[k + 1] or -1)) then
                x = v[k + 1] or 0
            else
                x = (v[k - 1] or 0) + 1
            end
            local y = x - k
            while x < n and y < m and a[x + 1] == b[y + 1] do x, y = x + 1, y + 1 end
            v[k] = x
            if x >= n and y >= m then
                -- Walk back through the trace.
                local ops = {}
                for dd = d, 1, -1 do
                    local vv = trace[dd]
                    local kk = x - y
                    local prev_k
                    if kk == -dd or (kk ~= dd and (vv[kk - 1] or -1) < (vv[kk + 1] or -1)) then
                        prev_k = kk + 1
                    else
                        prev_k = kk - 1
                    end
                    local prev_x = vv[prev_k] or 0
                    local prev_y = prev_x - prev_k
                    while x > prev_x and y > prev_y do
                        ops[#ops + 1] = {" ", x, y}
                        x, y = x - 1, y - 1
                    end
                    if x == prev_x then
                        ops[#ops + 1] = {"+", x, y}
                    else
                        ops[#ops + 1] = {"-", x, y}
                    end
                    x, y = prev_x, prev_y
                end
                while x > 0 and y > 0 do
                    ops[#ops + 1] = {" ", x, y}
                    x, y = x - 1, y - 1
                end
                local forward = {}
                for i = #ops, 1, -1 do forward[#forward + 1] = ops[i] end
                return forward
            end
        end
    end
    return {}
end

local function range(start, count)
    if count == 1 then return tostring(start) end
    if count == 0 then return ("%d,0"):format(start - 1) end
    return ("%d,%d"):format(start, count)
end

--- The unified diff of the lines of `a` and `b` (as `diff -u`), or `""`
--- when they are equal. `opts.from` and `opts.to` name the headers
--- (`"a"`, `"b"`), `opts.context` the lines around changes (3).
---
--- ```lua
--- io.write(text.diff(old, new, {from = "config.old", to = "config"}))
--- ```
---@param a string
---@param b string
---@param opts? {from?: string, to?: string, context?: integer}
---@return string
function text.diff(a, b, opts)
    check_string(a, 1, "diff")
    check_string(b, 2, "diff")
    opts = opts or {}
    local context = opts.context or 3
    local la, a_open = diff_lines(a)
    local lb, b_open = diff_lines(b)
    -- The last line differs when only one side lacks its line break.
    local ka, kb = {}, {}
    for i, l in ipairs(la) do ka[i] = l .. ((i == #la and a_open) and "\0" or "") end
    for i, l in ipairs(lb) do kb[i] = l .. ((i == #lb and b_open) and "\0" or "") end
    local ops = myers(ka, kb)
    local changed = false
    for _, op in ipairs(ops) do if op[1] ~= " " then changed = true break end end
    if not changed then return "" end

    -- Group changes into hunks: changes closer than 2 * context merge.
    local hunks, i = {}, 1
    while i <= #ops do
        if ops[i][1] ~= " " then
            local first = math.max(1, i - context)
            local last = i
            local j = i
            while j <= #ops do
                if ops[j][1] ~= " " then
                    last = j
                    j = j + 1
                else
                    local run = j
                    while run <= #ops and ops[run][1] == " " do run = run + 1 end
                    if run > #ops or run - j > 2 * context then break end
                    j = run
                end
            end
            last = math.min(#ops, last + context)
            hunks[#hunks + 1] = {first, last}
            i = last + 1
        else
            i = i + 1
        end
    end

    local out = {"--- " .. (opts.from or "a"), "+++ " .. (opts.to or "b")}
    for _, hunk in ipairs(hunks) do
        local a_start, b_start, a_count, b_count
        local body = {}
        for k = hunk[1], hunk[2] do
            local op, x, y = ops[k][1], ops[k][2], ops[k][3]
            local line, open
            if op == "+" then
                line, open = lb[y], b_open and y == #lb
                b_count = (b_count or 0) + 1
                b_start = b_start or y
                a_start = a_start or x + 1
            else
                line, open = la[x], a_open and x == #la
                a_count = (a_count or 0) + 1
                a_start = a_start or x
                if op == " " then
                    b_count = (b_count or 0) + 1
                    b_start = b_start or y
                else
                    b_start = b_start or y + 1
                end
            end
            body[#body + 1] = op .. line
            if open then body[#body + 1] = "\\ No newline at end of file" end
        end
        a_count, b_count = a_count or 0, b_count or 0
        out[#out + 1] = ("@@ -%s +%s @@"):format(range(a_start, a_count), range(b_start, b_count))
        for _, line in ipairs(body) do out[#out + 1] = line end
    end
    return table.concat(out, "\n") .. "\n"
end

return text
