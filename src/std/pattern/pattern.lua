-- Matches strings against glob patterns, such as `*.lua` and `src/**/*.{c,h}`.
--
-- In a glob, `*` matches any characters except `/`, `?` matches one character, `[abc]`
-- matches one character of a set, `**` matches zero or more path components, `{a,b}`
-- matches one of several alternatives, and `\` escapes the next character. The same rules
-- apply to paths in [`@std.fs`] and to the files that [`@std.embed`] declares.
--
-- A name that starts with a dot is matched only by a pattern that starts with a dot, unless
-- the `hidden` option is given. [`compile`] returns `nil, message, code` for a pattern that
-- is not valid, and [`match`] and [`filter`] raise for it.
--
-- # Examples
--
-- ```lua
-- local pattern = require("@std.pattern")
-- pattern.match("src/**/*.{c,h}", "src/std/fs/native.c") --> true
-- pattern.filter({"a.md", "b.lua"}, "*.md") --> {"a.md"}
-- ```
--
-- # Topics
--
-- ## Matching
-- - [`match`]
-- - [`filter`]
--
-- ## Compiling
-- - [`compile`]
--
-- ## Escaping
-- - [`escape`]

-- Developer notes: a mixed module over @std.pattern.native, which holds the matcher of
-- src/std/glob.h that fs.glob and @std.embed use too. The spec is
-- internals/specs/std-pattern.md.
local core = require("@std.pattern.native")

---@class std.pattern
local pattern = {}

--- A compiled glob, made by [`compile`]. It matches strings with its `match` method, and it
--- converts to text as `pattern` followed by the glob.
---
--- # Examples
---
--- ```lua
--- local matcher = pattern.compile("*.md")
--- tostring(matcher) --> "pattern *.md"
--- ```
---@class std.pattern.matcher
--- The glob that was compiled, as it was given.
---
--- # Examples
---
--- ```lua
--- pattern.compile("*.md").glob --> "*.md"
--- ```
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
  return setmetatable({ glob = glob, alternatives = alternatives, flags = flags }, Matcher)
end

--- Returns `true` if `s` matches the glob.
---
--- # Examples
---
--- ```lua
--- pattern.compile("*.md"):match("README.md") --> true
--- pattern.compile("*.md"):match("main.lua") --> false
--- ```
---
--- # Raises
---
--- Raises if `s` is not a string.
---@param s string the text to check
---@return boolean matched whether `s` matches the glob
function Matcher:match(s)
  check_string(s, 1, "match")
  for _, alternative in ipairs(self.alternatives) do
    if core.match_path(alternative, s, self.flags) then return true end
  end
  return false
end

--- Returns the matcher as text: `pattern` and its glob.
---
--- # Examples
---
--- ```lua
--- tostring(pattern.compile("*.md")) --> "pattern *.md"
--- ```
Matcher.__tostring = function(self) return "pattern " .. self.glob end

--- The options of [`compile`], [`match`] and [`filter`].
---@class std.pattern.compile_options
---@field hidden? boolean lets wildcards match a leading dot; default `false`
---@field case? boolean `false` makes ASCII letters match in either case; default `true`

--- Compiles `glob` into a matcher, or returns `nil, message, code` when it is not valid.
---
--- `/` separates the components of a path, and `*`, `?` and sets never match it. Options:
--- `hidden` (false) lets wildcards match a leading dot, and `case = false` makes ASCII letters
--- match in either case.
---
--- # Examples
---
--- ```lua
--- local tests = assert(pattern.compile("tests/**/*_test.lua"))
--- tests:match("tests/std/fs_test.lua") --> true
--- ```
---
--- A pattern that is not valid:
---
--- ```lua
--- local matcher, message, code = pattern.compile("a[b")
--- code --> "invalid"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: the pattern has a `[` or a `{` that is not closed, or another mistake. The message says which.
---
--- # Raises
---
--- Raises if `glob` is not a string, or if `opts` is not a table.
---@param glob string the glob
---@param opts? std.pattern.compile_options
---@return std.pattern.matcher? matcher the compiled glob
---@return string? err why it failed
---@return string? code `invalid` when the glob is not valid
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

--- Returns `true` if `s` matches `glob`.
---
--- The compiled pattern is kept, so repeated calls with one glob are fast. An invalid glob raises.
---
--- # Examples
---
--- ```lua
--- pattern.match("src/**/*.{c,h}", "src/std/fs/native.c") --> true
--- ```
---
--- Names that start with a dot are not matched unless the pattern starts with one:
---
--- ```lua
--- pattern.match("*", ".hidden") --> false
--- pattern.match("*", ".hidden", {hidden = true}) --> true
--- ```
---
--- # Raises
---
--- Raises if `glob` is not a valid glob, or if `s` is not a string.
---@param glob string the glob
---@param s string the text to check
---@param opts? std.pattern.compile_options
---@return boolean matched whether `s` matches `glob`
function pattern.match(glob, s, opts)
  local matcher = cached_matcher(glob, opts, "match")
  check_string(s, 2, "match")
  return matcher:match(s)
end

--- Returns the strings of `list` that match `glob`, in their order.
---
--- # Examples
---
--- ```lua
--- pattern.filter({"a.md", "b.lua"}, "*.md") --> {"a.md"}
--- ```
---
--- # Raises
---
--- Raises if `list` is not a table, or if `glob` is not a valid glob.
---@param list string[] the strings to check
---@param glob string the glob
---@param opts? std.pattern.compile_options
---@return string[] matches the strings that match, in order
function pattern.filter(list, glob, opts)
  if type(list) ~= "table" then error("bad argument #1 to 'filter' (table expected)", 2) end
  local matcher = cached_matcher(glob, opts, "filter")
  local out = {}
  for _, s in ipairs(list) do
    if matcher:match(s) then out[#out + 1] = s end
  end
  return out
end

--- Returns `s` escaped, so that a glob made from it matches `s` literally.
---
--- The characters `*`, `?`, `[`, `]`, `{`, `}` and `\` get a backslash in front of them.
---
--- # Examples
---
--- ```lua
--- pattern.escape("a*b?") --> "a\\*b\\?"
--- pattern.match(pattern.escape("a*b"), "a*b") --> true
--- ```
---
--- # Raises
---
--- Raises if `s` is not a string.
---@param s string the text to escape
---@return string escaped the escaped text, for use in a glob
function pattern.escape(s)
  check_string(s, 1, "escape")
  return (s:gsub("[%*%?%[%]{}\\]", "\\%0"))
end

return pattern
