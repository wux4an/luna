-- @std.semver: Semantic Versioning 2.0.0 with node-semver's range grammar
-- (docs/specs/std-semver.md). Ranges are compiled, as in node-semver, to
-- sets of primitive comparators (`>=1.2.0 <2.0.0-0`): a version matches a
-- range when every comparator of one set matches.

---@class std.semver
local semver = {}

---@class std.semver.version
---@field major integer
---@field minor integer
---@field patch integer
---@field prerelease (string|integer)[] numeric identifiers are numbers
---@field build string[]
local Version = {}
Version.__index = Version

local MAX = 9007199254740991 -- 2^53 - 1

local function check_string(value, n, func)
    if type(value) ~= "string" then
        error(("bad argument #%d to '%s' (string expected, got %s)"):format(n, func, type(value)), 3)
    end
end

local function invalid(func, what, s)
    return nil, ("semver.%s: %s: %q"):format(func, what, s), "invalid"
end

-- A numeric identifier: digits without a leading zero, at most 2^53 - 1.
local function number(s)
    if not s:match("^%d+$") or (#s > 1 and s:sub(1, 1) == "0") then return nil end
    local n = tonumber(s)
    if n > MAX then return nil end
    return n
end

-- Dot-separated identifiers of a prerelease (numbers kept as numbers) or
-- a build (strings), or nil.
local function identifiers(s, prerelease)
    local list = {}
    for part in (s .. "."):gmatch("([^.]*)%.") do
        if part == "" or part:find("[^%w%-]") then return nil end
        if prerelease and part:match("^%d+$") then
            local n = number(part)
            if not n then return nil end
            list[#list + 1] = n
        else
            list[#list + 1] = part
        end
    end
    return list
end

local function make(major, minor, patch, prerelease, build)
    return setmetatable({major = major, minor = minor, patch = patch, prerelease = prerelease or {},
        build = build or {}}, Version)
end

-- Parses a strict version; nil when it is not one.
local function parse_strict(s)
    local core, rest = s:match("^(%d+%.%d+%.%d+)(.*)$")
    if not core then return nil end
    local ma, mi, pa = core:match("^(%d+)%.(%d+)%.(%d+)$")
    local major, minor, patch = number(ma), number(mi), number(pa)
    if not (major and minor and patch) then return nil end
    local pre, build = {}, {}
    local pre_text, build_text = rest:match("^%-([^+]*)(.*)$")
    if pre_text then
        pre = identifiers(pre_text, true)
        if not pre then return nil end
        rest = build_text
    end
    if rest ~= "" then
        local b = rest:match("^%+(.*)$")
        build = b and identifiers(b, false)
        if not build then return nil end
    end
    return make(major, minor, patch, pre, build)
end

--- A version from `s`, or `nil, message, "invalid"`. `opts.loose` accepts
--- spaces and a leading `v` or `=`.
---
--- ```lua
--- local v = assert(semver.parse("1.4.0-beta.2+build.7"))
--- print(v.major, v.prerelease[1])  --> 1 beta
--- ```
---@param s string
---@param opts? {loose?: boolean}
---@return std.semver.version? version
---@return string? message
---@return string? code
function semver.parse(s, opts)
    check_string(s, 1, "parse")
    local text = s
    if opts and opts.loose then
        text = text:match("^%s*(.-)%s*$"):gsub("^[=v]+%s*", "")
    end
    local v = parse_strict(text)
    if not v then return invalid("parse", "not a semantic version", s) end
    return v
end

--- Whether `s` is a strict semantic version.
---@param s string
---@return boolean
function semver.valid(s)
    check_string(s, 1, "valid")
    return parse_strict(s) ~= nil
end

local function coerce(v, n, func)
    if getmetatable(v) == Version then return v end
    check_string(v, n, func)
    return parse_strict(v)
end

local function compare_identifiers(a, b)
    local na, nb = type(a) == "number", type(b) == "number"
    if na and nb then return a < b and -1 or (a > b and 1 or 0) end
    if na then return -1 end
    if nb then return 1 end
    return a < b and -1 or (a > b and 1 or 0)
end

local function compare(a, b)
    for _, part in ipairs({"major", "minor", "patch"}) do
        if a[part] ~= b[part] then return a[part] < b[part] and -1 or 1 end
    end
    local pa, pb = a.prerelease, b.prerelease
    if #pa == 0 and #pb == 0 then return 0 end
    if #pa == 0 then return 1 end
    if #pb == 0 then return -1 end
    for i = 1, math.max(#pa, #pb) do
        if pa[i] == nil then return -1 end
        if pb[i] == nil then return 1 end
        local c = compare_identifiers(pa[i], pb[i])
        if c ~= 0 then return c end
    end
    return 0
end

function Version:__tostring()
    local s = ("%d.%d.%d"):format(self.major, self.minor, self.patch)
    if #self.prerelease > 0 then
        local parts = {}
        for i, id in ipairs(self.prerelease) do parts[i] = tostring(id) end
        s = s .. "-" .. table.concat(parts, ".")
    end
    if #self.build > 0 then s = s .. "+" .. table.concat(self.build, ".") end
    return s
end
function Version.__eq(a, b) return compare(a, b) == 0 end
function Version.__lt(a, b) return compare(a, b) < 0 end
function Version.__le(a, b) return compare(a, b) <= 0 end

--- -1, 0 or 1 as `a` has lower, equal or higher precedence than `b`
--- (build metadata is ignored). Raises for a malformed version.
---
--- ```lua
--- semver.compare("1.0.0-alpha", "1.0.0")  --> -1
--- ```
---@param a string|std.semver.version
---@param b string|std.semver.version
---@return integer
function semver.compare(a, b)
    local va, vb = coerce(a, 1, "compare"), coerce(b, 2, "compare")
    if not va or not vb then
        error(("semver.compare: not a semantic version: %q"):format(tostring(va and b or a)), 2)
    end
    return compare(va, vb)
end

--- A sorted copy of `list` (versions or strings), ascending unless
--- `opts.descending`; malformed versions raise.
---@param list (string|std.semver.version)[]
---@param opts? {descending?: boolean}
---@return (string|std.semver.version)[]
function semver.sort(list, opts)
    local copy = {}
    for i, v in ipairs(list) do copy[i] = v end
    local descending = opts and opts.descending
    table.sort(copy, function(a, b)
        local c = semver.compare(a, b)
        if descending then return c > 0 end
        return c < 0
    end)
    return copy
end

-- --- increments ---------------------------------------------------------------

local function bump_pre(v, identifier)
    local pre = v.prerelease
    if #pre == 0 then
        v.prerelease = {0}
    else
        local i = #pre
        while i >= 1 and type(pre[i]) ~= "number" do i = i - 1 end
        if i >= 1 then pre[i] = pre[i] + 1 else pre[#pre + 1] = 0 end
    end
    if identifier then
        -- Keep the bumped number when the prerelease already starts with
        -- the identifier's parts followed by a number; else start the
        -- identifier at 0 (1.2.0-beta.1 → beta.2; 1.2.0-alpha.3 → beta.0).
        local parts = identifiers(identifier, true) --[[@as table]]
        local same = true
        for i, part in ipairs(parts) do
            if v.prerelease[i] == nil or compare_identifiers(v.prerelease[i], part) ~= 0 then same = false end
        end
        if not same or type(v.prerelease[#parts + 1]) ~= "number" then
            parts[#parts + 1] = 0
            v.prerelease = parts
        end
    end
end

--- The next version: `part` is `"major"`, `"minor"`, `"patch"`,
--- `"premajor"`, `"preminor"`, `"prepatch"`, `"prerelease"` (with an
--- optional prerelease `identifier`) or `"release"` (drops the
--- prerelease). A malformed version returns `nil, message, "invalid"`.
---
--- ```lua
--- semver.increment("1.4.2", "minor")              --> "1.5.0"
--- semver.increment("1.4.2", "prerelease", "rc")   --> "1.4.3-rc.0"
--- ```
---@param v string|std.semver.version
---@param part string
---@param identifier? string
---@return string? version
---@return string? message
---@return string? code
function semver.increment(v, part, identifier)
    local base = coerce(v, 1, "increment")
    if not base then return invalid("increment", "not a semantic version", tostring(v)) end
    if identifier ~= nil and (type(identifier) ~= "string" or not identifiers(identifier, true)) then
        error(("semver.increment: invalid prerelease identifier %q"):format(tostring(identifier)), 2)
    end
    local r = make(base.major, base.minor, base.patch, {unpack(base.prerelease)})
    local has_pre = #r.prerelease > 0
    if part == "major" then
        if r.minor ~= 0 or r.patch ~= 0 or not has_pre then r.major = r.major + 1 end
        r.minor, r.patch, r.prerelease = 0, 0, {}
    elseif part == "minor" then
        if r.patch ~= 0 or not has_pre then r.minor = r.minor + 1 end
        r.patch, r.prerelease = 0, {}
    elseif part == "patch" then
        if not has_pre then r.patch = r.patch + 1 end
        r.prerelease = {}
    elseif part == "premajor" then
        r.major, r.minor, r.patch, r.prerelease = r.major + 1, 0, 0, {}
        bump_pre(r, identifier)
    elseif part == "preminor" then
        r.minor, r.patch, r.prerelease = r.minor + 1, 0, {}
        bump_pre(r, identifier)
    elseif part == "prepatch" then
        r.patch, r.prerelease = r.patch + 1, {}
        bump_pre(r, identifier)
    elseif part == "prerelease" then
        if not has_pre then r.patch = r.patch + 1 end
        bump_pre(r, identifier)
    elseif part == "release" then
        if not has_pre then return invalid("increment", "not a prerelease", tostring(v)) end
        r.prerelease = {}
    else
        error(("semver.increment: unknown part %q"):format(tostring(part)), 2)
    end
    return tostring(r)
end

-- --- ranges -------------------------------------------------------------------

---@class std.semver.range
---@field private sets table[]
---@field private include_pre boolean
---@field private text string
local Range = {}
Range.__index = Range

local function is_x(part) return part == nil or part == "" or part == "x" or part == "X" or part == "*" end

-- A partial version: M, M.m, M.m.p with x/X/* wildcards, an optional
-- prerelease and build. Returns the parts (strings), or nil.
local function partial(s)
    s = s:gsub("^v", "")
    local main, pre = s:match("^([^-+]*)%-?([^+]*)")
    if not main then return nil end
    local parts = {}
    for p in (main .. "."):gmatch("([^.]*)%.") do parts[#parts + 1] = p end
    if #parts > 3 or parts[1] == "" then return nil end
    for i = 1, 3 do
        local p = parts[i]
        if p ~= nil and not is_x(p) and not number(p) then return nil end
        -- After a wildcard, the rest must be wildcards too.
        if i > 1 and is_x(parts[i - 1]) and not is_x(p) then return nil end
    end
    local build = s:match("%+(.*)$")
    if build and not identifiers(build, false) then return nil end
    if pre ~= "" then
        if is_x(parts[3]) or not identifiers(pre, true) then return nil end
    else
        pre = nil
    end
    return parts[1], parts[2], parts[3], pre
end

-- Primitive comparators as {op, version}; op "" matches any version.
local ANY = {op = "", any = true}
local NOTHING = {op = "<", version = make(0, 0, 0, {0})}

local function comparator(op, text)
    local v = parse_strict(text)
    return v and {op = op, version = v}
end

local function text_of(M, m, p, pre)
    return ("%d.%d.%d%s"):format(M, m, p, pre and ("-" .. pre) or "")
end

-- Desugars one comparator token (e.g. "^1.2", ">=1.x", "~1") into
-- primitive comparators appended to `out`; false when malformed.
local function desugar(token, out, include_pre)
    local op, rest = token:match("^([<>=~^]*)(.*)$")
    if op == "~>" then op = "~" end
    if not ({[""] = true, ["="] = true, ["<"] = true, [">"] = true, ["<="] = true, [">="] = true,
        ["~"] = true, ["^"] = true})[op] then return false end
    if rest == "" then return false end
    local M, m, p, pre = partial(rest)
    if not M then return false end
    local lower_pre = include_pre and "0" or nil
    local nM, nm, np = tonumber(M), tonumber(m), tonumber(p)
    local function add(o, text) out[#out + 1] = assert(comparator(o, text)) end
    if op == "~" then
        if is_x(M) then out[#out + 1] = ANY
        elseif is_x(m) then add(">=", text_of(nM, 0, 0, lower_pre)); add("<", text_of(nM + 1, 0, 0, "0"))
        elseif is_x(p) then add(">=", text_of(nM, nm, 0, lower_pre)); add("<", text_of(nM, nm + 1, 0, "0"))
        else add(">=", text_of(nM, nm, np, pre)); add("<", text_of(nM, nm + 1, 0, "0")) end
    elseif op == "^" then
        if is_x(M) then out[#out + 1] = ANY
        elseif is_x(m) then add(">=", text_of(nM, 0, 0, lower_pre)); add("<", text_of(nM + 1, 0, 0, "0"))
        elseif is_x(p) then
            add(">=", text_of(nM, nm, 0, lower_pre))
            if nM == 0 then add("<", text_of(0, nm + 1, 0, "0")) else add("<", text_of(nM + 1, 0, 0, "0")) end
        else
            add(">=", text_of(nM, nm, np, pre))
            if nM == 0 and nm == 0 then add("<", text_of(0, 0, np + 1, "0"))
            elseif nM == 0 then add("<", text_of(0, nm + 1, 0, "0"))
            else add("<", text_of(nM + 1, 0, 0, "0")) end
        end
    else
        local any_x = is_x(M) or is_x(m) or is_x(p)
        if op == "=" and any_x then op = "" end
        if is_x(M) then
            if op == ">" or op == "<" then out[#out + 1] = NOTHING else out[#out + 1] = ANY end
        elseif op ~= "" and any_x then
            if is_x(m) then nm = 0 end
            np = 0
            local upper_pre = lower_pre
            if op == ">" then
                op = ">="
                if is_x(m) then nM, nm = nM + 1, 0 else nm = nm + 1 end
            elseif op == "<=" then
                op = "<"
                if is_x(m) then nM = nM + 1 else nm = nm + 1 end
            end
            if op == "<" then upper_pre = "0" end
            add(op, text_of(nM, nm, np, upper_pre))
        elseif is_x(m) then add(">=", text_of(nM, 0, 0, lower_pre)); add("<", text_of(nM + 1, 0, 0, "0"))
        elseif is_x(p) then add(">=", text_of(nM, nm, 0, lower_pre)); add("<", text_of(nM, nm + 1, 0, "0"))
        else
            local text = text_of(nM, nm, np, pre)
            if op == ">=" and text == "0.0.0" and include_pre then text = "0.0.0-0" end
            add(op == "=" and "" or op, text)
        end
    end
    return true
end

-- "A - B" into primitive comparators; false when malformed.
local function hyphen(from, to, out, include_pre)
    local fM, fm, fp, fpre = partial(from)
    local tM, tm, tp, tpre = partial(to)
    if not fM or not tM then return false end
    local function add(o, text) out[#out + 1] = assert(comparator(o, text)) end
    local lower_pre = include_pre and "0" or nil
    if is_x(fM) then -- no lower bound
    elseif is_x(fm) then add(">=", text_of(tonumber(fM), 0, 0, lower_pre))
    elseif is_x(fp) then add(">=", text_of(tonumber(fM), tonumber(fm), 0, lower_pre))
    else add(">=", text_of(tonumber(fM), tonumber(fm), tonumber(fp), fpre or lower_pre)) end
    if is_x(tM) then -- no upper bound
    elseif is_x(tm) then add("<", text_of(tonumber(tM) + 1, 0, 0, "0"))
    elseif is_x(tp) then add("<", text_of(tonumber(tM), tonumber(tm) + 1, 0, "0"))
    elseif tpre then add("<=", text_of(tonumber(tM), tonumber(tm), tonumber(tp), tpre))
    elseif include_pre then add("<", text_of(tonumber(tM), tonumber(tm), tonumber(tp) + 1, "0"))
    else add("<=", text_of(tonumber(tM), tonumber(tm), tonumber(tp))) end
    if #out == 0 then out[1] = ANY end
    return true
end

-- One `||`-separated set into a list of primitive comparators, or nil.
local function parse_set(text, include_pre)
    text = text:match("^%s*(.-)%s*$")
    local out = {}
    local from, to = text:match("^(%S+)%s+%-%s+(%S+)$")
    if from then
        return hyphen(from, to, out, include_pre) and out or nil
    end
    if text == "" then return {ANY} end
    -- Join operators to their versions (">= 1.0.0" → ">=1.0.0").
    text = text:gsub("([<>=~^]+)%s+", "%1")
    for token in text:gmatch("%S+") do
        if not desugar(token, out, include_pre) then return nil end
    end
    return out
end

--- A parsed range (node-semver's grammar: comparators, `||`, `x`
--- ranges, `~`, `^`, hyphen ranges), or `nil, message, "invalid"`.
--- `opts.include_prerelease` lets prereleases match any comparator.
---
--- ```lua
--- local r = assert(semver.range("^1.2.0 || ~2.0"))
--- r:test("1.9.0")  --> true
--- ```
---@param s string
---@param opts? {include_prerelease?: boolean}
---@return std.semver.range? range
---@return string? message
---@return string? code
function semver.range(s, opts)
    check_string(s, 1, "range")
    local include_pre = opts and opts.include_prerelease or false
    local sets = {}
    for part in (s .. "||"):gmatch("(.-)||") do
        local set = parse_set(part, include_pre)
        if not set then return invalid("range", "not a range", s) end
        sets[#sets + 1] = set
    end
    return (setmetatable({sets = sets, include_pre = include_pre, text = s}, Range))
end

local function test_comparator(c, version)
    if c.any then return true end
    local cmp = compare(version, c.version)
    if c.op == "" then return cmp == 0 end
    if c.op == ">" then return cmp > 0 end
    if c.op == ">=" then return cmp >= 0 end
    if c.op == "<" then return cmp < 0 end
    return cmp <= 0 -- "<="
end

local function test_set(set, version, include_pre)
    for _, c in ipairs(set) do
        if not test_comparator(c, version) then return false end
    end
    if #version.prerelease > 0 and not include_pre then
        -- A prerelease matches only through a comparator of the same
        -- major.minor.patch that has a prerelease too.
        for _, c in ipairs(set) do
            local cv = c.version
            if not c.any and #cv.prerelease > 0 and cv.major == version.major and cv.minor == version.minor
                and cv.patch == version.patch then
                return true
            end
        end
        return false
    end
    return true
end

--- Whether the version `v` is in the range (`false` for a malformed
--- version).
---@param v string|std.semver.version
---@return boolean
function Range:test(v)
    local version = getmetatable(v) == Version and v or (type(v) == "string" and parse_strict(v))
    if not version then return false end
    for _, set in ipairs(self.sets) do
        if test_set(set, version, self.include_pre) then return true end
    end
    return false
end

function Range:__tostring() return self.text end

---@return std.semver.range? range
---@return string? message
---@return string? code
local function to_range(range, opts, func)
    if getmetatable(range) == Range then return range end
    check_string(range, 2, func)
    return semver.range(range, opts)
end

--- Whether `v` is in `range`: `false` for a malformed version,
--- `nil, message, "invalid"` for a malformed range.
---
--- ```lua
--- semver.satisfies("1.4.2", "^1.2.0")  --> true
--- ```
---@param v string|std.semver.version
---@param range string|std.semver.range
---@param opts? {include_prerelease?: boolean}
---@return boolean? ok
---@return string? message
---@return string? code
function semver.satisfies(v, range, opts)
    local r, message, code = to_range(range, opts, "satisfies")
    if not r then return nil, message, code end
    return r:test(v)
end

local function pick(list, range, opts, func, better)
    local r, message, code = to_range(range, opts, func)
    if not r then return nil, message, code end
    local best, best_version
    for _, item in ipairs(list) do
        local version = getmetatable(item) == Version and item or (type(item) == "string" and parse_strict(item))
        if version and r:test(version) and (not best_version or better(compare(version, best_version))) then
            best, best_version = item, version
        end
    end
    return best
end

--- The highest version of `list` in `range`, or `nil`.
---
--- ```lua
--- semver.max_satisfying({"1.2.0", "1.9.3", "2.0.0"}, "^1")  --> "1.9.3"
--- ```
---@param list (string|std.semver.version)[]
---@param range string|std.semver.range
---@param opts? {include_prerelease?: boolean}
---@return (string|std.semver.version)?
function semver.max_satisfying(list, range, opts)
    return pick(list, range, opts, "max_satisfying", function(c) return c > 0 end)
end

--- The lowest version of `list` in `range`, or `nil`.
---@param list (string|std.semver.version)[]
---@param range string|std.semver.range
---@param opts? {include_prerelease?: boolean}
---@return (string|std.semver.version)?
function semver.min_satisfying(list, range, opts)
    return pick(list, range, opts, "min_satisfying", function(c) return c < 0 end)
end

return semver
