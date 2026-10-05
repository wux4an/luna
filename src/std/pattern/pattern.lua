-- @std.pattern: glob patterns on strings (docs/specs/std-pattern.md),
-- with the matcher that fs.glob and @std.embed use (src/std/glob.h,
-- through the core @std.pattern.native).
local core = require("@std.pattern.native")

---@class std.pattern
local pattern = {}

---@class std.pattern.matcher
---@field glob string the pattern
---@field private alternatives string[]
---@field private flags integer
local Matcher = {}
Matcher.__index = Matcher

local function flags_of(opts, n, func)
    if opts == nil then return core.PERIOD end
    if type(opts) ~= "table" then
        error(("bad argument #%d to '%s' (table expected, got %s)"):format(n, func, type(opts)), 3)
    end
    local flags = 0
    if not opts.hidden then flags = flags + core.PERIOD end
    if opts.case == false then flags = flags + core.CASEFOLD end
    return flags
end

local function check_string(value, n, func)
    if type(value) ~= "string" then
        error(("bad argument #%d to '%s' (string expected, got %s)"):format(n, func, type(value)), 3)
    end
end

-- A matcher, or nil and the reason the pattern is invalid.
local function build(glob, flags)
    local problem = core.check(glob)
    if problem then return nil, ("invalid pattern %q: %s"):format(glob, problem) end
    local alternatives, err = core.expand(glob)
    if not alternatives then return nil, ("invalid pattern %q: %s"):format(glob, err) end
    return setmetatable({glob = glob, alternatives = alternatives, flags = flags}, Matcher)
end

--- Whether `s` matches.
---@param s string
---@return boolean
function Matcher:match(s)
    check_string(s, 1, "match")
    for _, alternative in ipairs(self.alternatives) do
        if core.match_path(alternative, s, self.flags) then return true end
    end
    return false
end

Matcher.__tostring = function(self) return "pattern " .. self.glob end

--- Compiles a glob: `*`, `?`, `[...]`, `**` (whole components), `{a,b}`
--- and `\` escapes; `/` separates components. Options: `hidden`
--- (wildcards also match a leading `.`), `case = false` (ASCII letters
--- match either case). An invalid pattern returns `nil`, a message and
--- `"invalid"`.
---
--- ```lua
--- local tests = assert(pattern.compile("tests/**/*_test.lua"))
--- print(tests:match("tests/std/fs_test.lua"))   --> true
--- ```
---@param glob string
---@param opts? {hidden?: boolean, case?: boolean}
---@return std.pattern.matcher? matcher
---@return string? err
---@return string? code
function pattern.compile(glob, opts)
    check_string(glob, 1, "compile")
    local matcher, err = build(glob, flags_of(opts, 2, "compile"))
    if not matcher then return nil, "pattern.compile: " .. err, "invalid" end
    return matcher
end

-- Compiled patterns of `match` and `filter`, by flags and glob.
local cache, cached = {}, 0

local function cached_matcher(glob, opts, func)
    check_string(glob, 1, func)
    local flags = flags_of(opts, 3, func)
    local key = flags .. "\0" .. glob
    local matcher = cache[key]
    if not matcher then
        local err
        matcher, err = build(glob, flags)
        if not matcher then error(("pattern.%s: %s"):format(func, err), 3) end
        if cached >= 256 then cache, cached = {}, 0 end
        cache[key], cached = matcher, cached + 1
    end
    return matcher
end

--- Whether `s` matches `glob` (an invalid pattern raises).
---
--- ```lua
--- pattern.match("src/**/*.{c,h}", "src/std/fs/native.c")   --> true
--- ```
---@param glob string
---@param s string
---@param opts? {hidden?: boolean, case?: boolean}
---@return boolean
function pattern.match(glob, s, opts)
    local matcher = cached_matcher(glob, opts, "match")
    check_string(s, 2, "match")
    return matcher:match(s)
end

--- The strings of `list` that match, in order.
---
--- ```lua
--- pattern.filter({"a.md", "b.lua"}, "*.md")   --> {"a.md"}
--- ```
---@param list string[]
---@param glob string
---@param opts? {hidden?: boolean, case?: boolean}
---@return string[]
function pattern.filter(list, glob, opts)
    if type(list) ~= "table" then error("bad argument #1 to 'filter' (table expected)", 2) end
    local matcher = cached_matcher(glob, opts, "filter")
    local out = {}
    for _, s in ipairs(list) do
        if matcher:match(s) then out[#out + 1] = s end
    end
    return out
end

--- A pattern that matches `s` literally.
---
--- ```lua
--- pattern.escape("a*b?")   --> "a\\*b\\?"
--- ```
---@param s string
---@return string
function pattern.escape(s)
    check_string(s, 1, "escape")
    return (s:gsub("[%*%?%[%]{}\\]", "\\%0"))
end

return pattern
