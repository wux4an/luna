-- @std.regex: Perl-compatible regular expressions (docs/specs/std-regex.md)
-- over PCRE2's 8-bit library with its JIT (the core, @std.regex.native).
-- Patterns and subjects are UTF-8; positions are 1-based bytes, as Lua's.
local core = require("@std.regex.native")

---@class std.regex
local regex = {}

---A match: `[0]` the whole match, `[1..n]` the groups (`false` when a
---group did not take part), named groups by name, and the whole match's
---1-based inclusive byte positions.
---@class std.regex.Match
---@field [integer] string|false
---@field start integer
---@field stop integer

---A compiled pattern.
---@class std.regex.Regex
---@field pattern string
---@field groups integer number of capture groups
---@field names string[] names of the named groups, by group number
---@field package code any the compiled pattern (PCRE2)
local Regex = {}
Regex.__index = Regex

---@class std.regex.Options
---@field caseless? boolean letters match both cases
---@field multiline? boolean `^` and `$` match at line breaks
---@field dotall? boolean `.` matches newlines too
---@field extended? boolean whitespace and `#` comments in the pattern are ignored
---@field ucp? boolean `\w`, `\d`, `\s`, `\b` and POSIX classes use Unicode properties
---@field anchored? boolean the match must start at the starting position
---@field jit? boolean compile to machine code (default true)
---@field match_limit? integer backtracking limit; exceeding it gives `nil, message, "limit"`

local OPTIONS = {caseless = true, multiline = true, dotall = true, extended = true, ucp = true, anchored = true,
                 jit = true, match_limit = true}

local function check(value, kind, n, func)
    if type(value) ~= kind then
        error(("bad argument #%d to '%s' (%s expected, got %s)"):format(n, func, kind, type(value)), 3)
    end
end

local function check_regex(self, func)
    if getmetatable(self) ~= Regex then
        error(("bad argument #1 to '%s' (regex expected, got %s)"):format(func, type(self)), 3)
    end
end

---Compiles a pattern.
---
---```lua
---local re = assert(regex.compile([[(?<user>\w+)@(?<host>[\w.]+)]]))
---print(re:match("mail: ana@example.org").host) --> example.org
---```
---@param pattern string
---@param opts? std.regex.Options
---@return std.regex.Regex? regex
---@return string? message with the position of the error
---@return string? code `"invalid"`
function regex.compile(pattern, opts)
    check(pattern, "string", 1, "regex.compile")
    opts = opts or {}
    check(opts, "table", 2, "regex.compile")
    local flags = 0
    for key, value in pairs(opts) do
        if not OPTIONS[key] then
            error(("regex.compile: unknown option '%s'"):format(tostring(key)), 2)
        end
        if core.FLAGS[key] and value then
            flags = flags + core.FLAGS[key]
        end
    end
    local limit = opts.match_limit
    if limit ~= nil and (type(limit) ~= "number" or limit < 1 or limit % 1 ~= 0) then
        error("regex.compile: match_limit must be a positive integer", 2)
    end
    local code, message, err = core.compile(pattern, flags, opts.jit ~= false, limit)
    if not code then
        return nil, message, err
    end
    local groups, names = core.groups(code)
    local named = {}
    for _, name in pairs(names) do named[name] = true end
    return (setmetatable({pattern = pattern, groups = groups, names = names, named = named, code = code}, Regex))
end

---Whether the pattern was compiled to machine code by the JIT.
---@return boolean
function Regex:jit()
    check_regex(self, "jit")
    return core.jit(self.code)
end

local function check_init(s, init, func)
    check(s, "string", 2, func)
    if init == nil then
        return 1
    end
    check(init, "number", 3, func)
    -- As string.find: negative counts from the end.
    if init < 0 then
        init = math.max(#s + init + 1, 1)
    elseif init == 0 then
        init = 1
    end
    return init
end

---The first match at or after `init` (default 1), or `nil`.
---
---```lua
---local m = regex.compile("(\\d+)-(\\d+)"):match("pages 10-12")
---print(m[0], m[1], m[2], m.start, m.stop) --> 10-12  10  12  7  11
---```
---@param s string
---@param init? integer
---@return std.regex.Match|nil match
---@return string? message invalid UTF-8, or a limit exceeded
---@return string? code `"invalid"` or `"limit"`
function Regex:match(s, init)
    check_regex(self, "match")
    init = check_init(s, init, "match")
    local m, message, code = core.exec(self.code, s, init, 0)
    if m == nil then
        return nil, message, code
    end
    return m or nil
end

---Whether the pattern matches `s` at or after `init`.
---
---```lua
---print(regex.compile("^\\d+$"):test("2026")) --> true
---```
---@param s string
---@param init? integer
---@return boolean|nil matched
---@return string? message
---@return string? code
function Regex:test(s, init)
    check_regex(self, "test")
    init = check_init(s, init, "test")
    local m, message, code = core.exec(self.code, s, init, 0)
    if m == nil then
        return nil, message, code
    end
    return m ~= false
end

-- Every match of re in s, as Perl and PCRE2 find them: after an empty
-- match, the next one is tried at the same position but must be
-- non-empty and start there; failing that, the search moves on one
-- character. The subject is checked for valid UTF-8 once.
-- -> iterator yielding a match, or false, message, code (then stops)
local function matches(re, s)
    local position, retry, checked, done = 1, false, false, false
    return function()
        while not done do
            local flags = (retry and core.RETRY or 0) + (checked and core.CHECKED or 0)
            local m, message, code = core.exec(re.code, s, position, flags)
            if m == nil then
                done = true
                return false, message, code
            end
            checked = true
            if m then
                retry = m.stop < m.start
                position = m.stop + 1
                return m
            end
            if not retry or position > #s then
                done = true
                return nil
            end
            -- Move past one UTF-8 character.
            retry = false
            position = position + 1
            while position <= #s and s:byte(position) >= 0x80 and s:byte(position) < 0xC0 do
                position = position + 1
            end
        end
        return nil
    end
end

---Iterates over the matches in `s`. An error (invalid UTF-8, a limit) is
---yielded as `false, message, code`, and the iteration stops.
---
---```lua
---for m in regex.compile("\\d+"):gmatch("1, 22, 333") do print(m[0]) end
---```
---@param s string
---@return fun(): std.regex.Match|false|nil, string?, string?
function Regex:gmatch(s)
    check_regex(self, "gmatch")
    check(s, "string", 2, "gmatch")
    return matches(self, s)
end

-- A replacement template, parsed once: a list of literal strings and
-- group references (numbers or names). `$n` takes every digit after `$`;
-- `${n}` and `${name}` are delimited; `$$` is a `$`.
-- -> parts | raises "regex.gsub: ..."
local function template_parts(re, template)
    local parts, i = {}, 1
    while true do
        local at = template:find("$", i, true)
        if not at then
            parts[#parts + 1] = template:sub(i)
            return parts
        end
        parts[#parts + 1] = template:sub(i, at - 1)
        local digits = template:match("^%d+", at + 1)
        local ref
        if template:sub(at + 1, at + 1) == "$" then
            parts[#parts + 1] = "$"
            i = at + 2
        elseif digits then
            ref, i = tonumber(digits), at + 1 + #digits
        elseif template:sub(at + 1, at + 1) == "{" then
            local close = template:find("}", at + 2, true)
            if not close then
                error("regex.gsub: unclosed '${' in the replacement", 0)
            end
            local key = template:sub(at + 2, close - 1)
            ref, i = key:match("^%d+$") and tonumber(key) or key, close + 1
            if type(ref) == "string" and not re.named[ref] then
                error(("regex.gsub: no group named '%s' in the pattern"):format(ref), 0)
            end
        else
            error("regex.gsub: '$' must be followed by a group number, {name} or '$'", 0)
        end
        if type(ref) == "number" and ref > re.groups then
            error(("regex.gsub: no group %d in the pattern"):format(ref), 0)
        end
        if ref then
            parts[#parts + 1] = {ref}
        end
    end
end

-- The template's text for a match: a group that did not take part is "".
local function expand(parts, m)
    local out = {}
    for i, part in ipairs(parts) do
        if type(part) == "table" then
            out[i] = m[part[1]] or ""
        else
            out[i] = part
        end
    end
    return table.concat(out)
end

---Replaces matches: `repl` is a string (`$1`, `${1}`, `${name}`, `$$`), a
---table (keyed by the whole match) or a function (receives the match); a
---`false` or `nil` from a table or function keeps the match. `n` limits
---the number of replacements. Returns the new string and the count.
---
---```lua
---local re = regex.compile("(?<k>\\w+)=(?<v>\\w+)")
---print(re:gsub("a=1 b=2", "${v}=${k}")) --> 1=a 2=b  2
---```
---@param s string
---@param repl string|table|fun(m: std.regex.Match): string|number|false|nil
---@param n? integer
---@return string|nil result
---@return integer|string count the replacements, or the message of an error
---@return string? code
function Regex:gsub(s, repl, n)
    check_regex(self, "gsub")
    check(s, "string", 2, "gsub")
    local kind = type(repl)
    if kind ~= "string" and kind ~= "table" and kind ~= "function" then
        error(("bad argument #3 to 'gsub' (string, table or function expected, got %s)"):format(kind), 2)
    end
    if n ~= nil then
        check(n, "number", 4, "gsub")
    end
    local parts
    if kind == "string" then
        local ok, result = pcall(template_parts, self, repl)
        if not ok then
            error(result, 2)
        end
        parts = result
    end
    local out, last, count = {}, 1, 0
    for m, message, code in matches(self, s) do
        if m == false then
            return nil, message, code
        end
        if n and count >= n then
            break
        end
        local value
        if kind == "string" then
            value = expand(parts, m)
        elseif kind == "table" then
            value = repl[m[0]]
        else
            value = repl(m --[[@as std.regex.Match]])
        end
        if value == nil or value == false then
            value = m[0]
        elseif type(value) == "number" then
            value = tostring(value)
        elseif type(value) ~= "string" then
            error(("regex.gsub: invalid replacement value (a %s)"):format(type(value)), 2)
        end
        out[#out + 1] = s:sub(last, m.start - 1)
        out[#out + 1] = value
        last = m.stop + 1
        count = count + 1
    end
    out[#out + 1] = s:sub(last)
    return table.concat(out), count
end

---The pieces of `s` between matches; at most `n` pieces (the last one
---holds the rest). Empty matches at the start, at the end or right after
---another match do not split.
---
---```lua
---print(table.concat(regex.compile("\\s*,\\s*"):split("a , b,c"), "|")) --> a|b|c
---```
---@param s string
---@param n? integer
---@return string[]|nil pieces
---@return string? message
---@return string? code
function Regex:split(s, n)
    check_regex(self, "split")
    check(s, "string", 2, "split")
    if n ~= nil then
        check(n, "number", 3, "split")
        if n < 1 then
            error("bad argument #3 to 'split' (positive number expected)", 2)
        end
    end
    local pieces, last, previous = {}, 1, 0
    for m, message, code in matches(self, s) do
        if m == false then
            return nil, message, code
        end
        if n and #pieces >= n - 1 then
            break
        end
        local empty = m.stop < m.start
        if not (empty and (m.start == 1 or m.start > #s or m.start == previous + 1)) then
            pieces[#pieces + 1] = s:sub(last, m.start - 1)
            last = m.stop + 1
        end
        previous = m.stop
    end
    pieces[#pieces + 1] = s:sub(last)
    return pieces
end

---A pattern that matches `s` literally.
---
---```lua
---print(regex.escape("1+1=2")) --> 1\+1=2
---```
---@param s string
---@return string
function regex.escape(s)
    check(s, "string", 1, "regex.escape")
    return (s:gsub("[^%w_\128-\255]", "\\%0"))
end

-- One-shot forms: compiled patterns are kept (at most CACHE_SIZE; the
-- cache starts over when full).
local CACHE_SIZE = 64
local cache, cached = {}, 0

local function compiled(pattern, func)
    check(pattern, "string", 1, func)
    local re = cache[pattern]
    if not re then
        local message
        re, message = regex.compile(pattern)
        if not re then
            error(message, 3)
        end
        if cached >= CACHE_SIZE then
            cache, cached = {}, 0
        end
        cache[pattern], cached = re, cached + 1
    end
    return re
end

---`regex.compile(pattern):match(s, init)`, with the pattern cached; an
---invalid pattern raises.
---@param pattern string
---@param s string
---@param init? integer
---@return std.regex.Match|nil match
---@return string? message
---@return string? code
function regex.match(pattern, s, init)
    return compiled(pattern, "regex.match"):match(s, init)
end

---`regex.compile(pattern):test(s, init)`, with the pattern cached.
---@param pattern string
---@param s string
---@param init? integer
---@return boolean|nil matched
---@return string? message
---@return string? code
function regex.test(pattern, s, init)
    return compiled(pattern, "regex.test"):test(s, init)
end

---`regex.compile(pattern):gsub(s, repl, n)`, with the pattern cached.
---@param pattern string
---@param s string
---@param repl string|table|fun(m: std.regex.Match): string|number|false|nil
---@param n? integer
---@return string|nil result
---@return integer|string count
---@return string? code
function regex.gsub(pattern, s, repl, n)
    return compiled(pattern, "regex.gsub"):gsub(s, repl, n)
end

---`regex.compile(pattern):split(s, n)`, with the pattern cached.
---@param pattern string
---@param s string
---@param n? integer
---@return string[]|nil pieces
---@return string? message
---@return string? code
function regex.split(pattern, s, n)
    return compiled(pattern, "regex.split"):split(s, n)
end

---`regex.compile(pattern):gmatch(s)`, with the pattern cached.
---@param pattern string
---@param s string
---@return fun(): std.regex.Match|false|nil, string?, string?
function regex.gmatch(pattern, s)
    return compiled(pattern, "regex.gmatch"):gmatch(s)
end

---The version of PCRE2 inside.
regex.pcre2_version = core.pcre2_version

return regex
