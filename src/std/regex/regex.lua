-- Perl-compatible regular expressions over UTF-8 text, run by PCRE2 with its JIT.
--
-- A regex does what Lua patterns cannot: alternatives, groups with quantifiers,
-- lookarounds, Unicode classes and named groups. Positions are byte offsets, 1-based, as
-- Lua's are. Functions that match a subject return `nil, message, code` for invalid UTF-8
-- and for a match that exceeds its backtracking limit, so a bad pattern cannot hang the
-- program. Compile a pattern once with [`compile`], or use the one-shot functions, which
-- keep their compiled patterns.
--
-- # Examples
--
-- ```lua
-- local regex = require("@std.regex")
-- local re = assert(regex.compile([[(?<user>\w+)@(?<host>[\w.]+)]]))
-- re:match("mail: ana@example.org").host --> "example.org"
-- regex.escape("1+1=2") --> "1\\+1\\=2"
-- ```
--
-- # Topics
--
-- ## Compiling
-- - [`compile`]
-- - [`escape`]
-- - [`pcre2_version`]
--
-- ## One-shot functions
-- - [`match`]
-- - [`test`]
-- - [`gsub`]
-- - [`split`]
-- - [`gmatch`]

-- Developer notes: a Lua API over the native core (native.c, @std.regex.native), which holds
-- PCRE2. The spec is internals/specs/std-regex.md.
local core = require("@std.regex.native")

--- The module's table: [`compile`] makes a regex, and the one-shot functions match with a
--- pattern given each time.
---@class std.regex
local regex = {}

--- A match of a regex: `[0]` is the whole match, `[1]` onwards are the groups, and each
--- named group is also a field, by its name. `start` and `stop` are the byte positions of
--- the whole match.
---
--- # Examples
---
--- ```lua
--- local m = regex.compile("(?<user>\\w+)@(\\w+)"):match("ana@example")
--- m.user --> "ana"
--- m[2] --> "example"
--- m.start --> 1
--- ```
---@class std.regex.Match
---@field [integer] string|false the whole match (0) and the groups (1 onwards); `false` for a group that did not take part
---@field start integer the first byte of the match, 1-based
---@field stop integer the last byte of the match; less than `start` for an empty match

--- A compiled pattern, made by [`compile`].
---
--- # Examples
---
--- ```lua
--- local re = regex.compile("(\\d+)")
--- re.pattern --> "(\\d+)"
--- re.groups --> 1
--- ```
---@class std.regex.Regex
---@field pattern string the pattern, as it was given
---@field groups integer number of capture groups
---@field names string[] names of the named groups, by group number
---@field package code any the compiled pattern (PCRE2)
local Regex = {}
Regex.__index = Regex

--- The options of [`compile`]. Each one is off unless it is `true`.
---
--- # Examples
---
--- ```lua
--- regex.compile("a.c", {dotall = true}):test("a\nc") --> true
--- regex.compile("hello", {caseless = true}):test("HELLO") --> true
--- ```
---@class std.regex.Options
---@field caseless? boolean letters match both cases
---@field multiline? boolean `^` and `$` match at line breaks
---@field dotall? boolean `.` matches newlines too
---@field extended? boolean whitespace and `#` comments in the pattern are ignored
---@field ucp? boolean `\w`, `\d`, `\s`, `\b` and POSIX classes use Unicode properties
---@field anchored? boolean the match must start at the starting position
---@field jit? boolean compile to machine code (default true)
---@field match_limit? integer backtracking limit; exceeding it gives `nil, message, "limit"`

local OPTIONS = {
  caseless = true,
  multiline = true,
  dotall = true,
  extended = true,
  ucp = true,
  anchored = true,
  jit = true,
  match_limit = true,
}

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

--- Compiles `pattern` and returns the regex, or `nil, message, code` when it is not valid.
---
--- The message names the error and gives its position in the pattern. Every option of
--- `std.regex.Options` is off unless it is `true`.
---
--- # Examples
---
--- ```lua
--- local re = assert(regex.compile([[(?<user>\w+)@(?<host>[\w.]+)]]))
--- re:match("mail: ana@example.org").host --> "example.org"
--- ```
---
--- With an option:
---
--- ```lua
--- regex.compile("hello", {caseless = true}):test("HELLO") --> true
--- ```
---
--- A pattern that is not valid:
---
--- ```lua
--- local re, message, code = regex.compile("(")
--- code --> "invalid"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code`:
---
--- - `invalid`: `pattern` is not a valid regular expression. The message gives the position of the error.
---
--- # Raises
---
--- Raises if `pattern` is not a string, if `opts` is not a table or has an unknown option, or
--- if `match_limit` is not a positive integer.
---@param pattern string the regular expression, as PCRE2 reads it
---@param opts? std.regex.Options the options; all off when nil
---@return std.regex.Regex? regex the compiled pattern
---@return string? message why it failed, with the position of the error
---@return string? code `invalid` when the pattern is not valid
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
  return (setmetatable({ pattern = pattern, groups = groups, names = names, named = named, code = code }, Regex))
end

--- Returns `true` if the pattern was compiled to machine code by the JIT.
---
--- The JIT is on by default. The `jit = false` option turns it off.
---
--- # Examples
---
--- ```lua
--- regex.compile("a+"):jit() --> true
--- regex.compile("a+", {jit = false}):jit() --> false
--- ```
---@return boolean jit whether the JIT compiled the pattern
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

--- Returns the first match in `s` at or after `init`, or `nil` when there is none.
---
--- Positions count bytes from 1. A negative `init` counts from the end of `s`.
---
--- # Examples
---
--- ```lua
--- local m = regex.compile("(\\d+)-(\\d+)"):match("pages 10-12")
--- m[0] --> "10-12"
--- m[1] --> "10"
--- m.start --> 7
--- m.stop --> 11
--- ```
---
--- Starting the search after the first match:
---
--- ```lua
--- regex.compile("\\d+"):match("a1b22", 3)[0] --> "22"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when `s` is not valid UTF-8, with `code` set to `invalid`, or
--- when a match exceeds the backtracking limit, with `code` set to `limit`.
---
--- # Raises
---
--- Raises if `s` is not a string, or if `init` is not a number.
---@param s string the subject
---@param init? integer where to start searching; 1 when nil
---@return std.regex.Match|nil match the first match, or nil when there is none
---@return string? message why it failed
---@return string? code `invalid` or `limit`
function Regex:match(s, init)
  check_regex(self, "match")
  init = check_init(s, init, "match")
  local m, message, code = core.exec(self.code, s, init, 0)
  if m == nil then
    return nil, message, code
  end
  return m or nil
end

--- Returns `true` if the pattern matches `s` at or after `init`.
---
--- # Examples
---
--- ```lua
--- regex.compile("^\\d+$"):test("2026") --> true
--- regex.compile("^\\d+$"):test("20a6") --> false
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` as `Regex:match` does.
---
--- # Raises
---
--- Raises if `s` is not a string, or if `init` is not a number.
---@param s string the subject
---@param init? integer where to start searching; 1 when nil
---@return boolean|nil matched whether there is a match, or nil on an error
---@return string? message why it failed
---@return string? code `invalid` or `limit`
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

--- Returns an iterator over the matches in `s`, from the first to the last.
---
--- After an empty match, the next match is searched for at the same place, and it must not be
--- empty; failing that, the search moves on by one character, as Perl does. An error, such as
--- invalid UTF-8 or a limit, is returned as `false, message, code`, and the iteration ends.
---
--- # Examples
---
--- ```lua
--- local found = {}
--- for m in regex.compile("\\d+"):gmatch("1, 22, 333") do found[#found + 1] = m[0] end
--- found --> {"1", "22", "333"}
--- ```
---
--- # Raises
---
--- Raises if `s` is not a string.
---@param s string the subject
---@return fun(): std.regex.Match|false|nil, string?, string? next the next match; `false` with a message and a code on an error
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
      parts[#parts + 1] = { ref }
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

--- Returns `s` with its matches replaced, and the number of replacements.
---
--- `repl` is a string, a table or a function. In a string, `$1` or `${1}` is a group, `${name}`
--- is a named group, and `$$` is a dollar sign. A table is looked up with the whole match, and a
--- function receives the match. When a table or a function gives `false` or `nil`, the match
--- stays. `n` limits the number of replacements.
---
--- # Examples
---
--- ```lua
--- local re = regex.compile("(?<k>\\w+)=(?<v>\\w+)")
--- local result, count = re:gsub("a=1 b=2", "${v}=${k}")
--- result --> "1=a 2=b"
--- count --> 2
--- ```
---
--- With a function:
---
--- ```lua
--- local result = regex.compile("\\d+"):gsub("a1b22", function(m) return "<" .. m[0] .. ">" end)
--- result --> "a<1>b<22>"
--- ```
---
--- With a table, for the matches it has:
---
--- ```lua
--- local result = regex.compile("\\w+"):gsub("cat dog", {cat = "lion"})
--- result --> "lion dog"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when `s` is not valid UTF-8, with `code` set to `invalid`, or
--- when a match exceeds the backtracking limit, with `code` set to `limit`.
---
--- # Raises
---
--- Raises if `s` is not a string, if `repl` is not a string, table or function, if `n` is not a
--- number, or if a template is not valid: it refers to a group the pattern does not have, a
--- `${` is not closed, or a `$` is not followed by a group number, a name or `$`.
---@param s string the subject
---@param repl string|table|fun(m: std.regex.Match): string|number|false|nil the template, a table keyed by the whole match, or a function
---@param n? integer the most replacements; all when nil
---@return string|nil result the text with the replacements, or nil on an error
---@return integer|string count the number of replacements, or the message of an error
---@return string? code `invalid` or `limit` on an error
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

--- Returns the pieces of `s` between its matches, as an array.
---
--- With `n`, at most `n` pieces are returned, and the last one holds the rest of the text. An
--- empty match at the start, at the end, or right after another match does not split the text.
---
--- # Examples
---
--- ```lua
--- regex.compile("\\s*,\\s*"):split("a , b,c") --> {"a", "b", "c"}
--- ```
---
--- With at most two pieces:
---
--- ```lua
--- regex.compile(","):split("a,b,c", 2) --> {"a", "b,c"}
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` as `Regex:gsub` does.
---
--- # Raises
---
--- Raises if `s` is not a string, or if `n` is not a number of at least 1.
---@param s string the subject
---@param n? integer the most pieces; all when nil
---@return string[]|nil pieces the pieces, or nil on an error
---@return string? message why it failed
---@return string? code `invalid` or `limit`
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

--- Returns `s` escaped, so that a pattern made from it matches `s` literally.
---
--- Every ASCII byte that is not a letter, a digit or `_` gets a backslash in front of it.
---
--- # Examples
---
--- ```lua
--- regex.escape("1+1=2") --> "1\\+1\\=2"
--- regex.compile(regex.escape("a.b")):test("axb") --> false
--- ```
---
--- # Raises
---
--- Raises if `s` is not a string.
---@param s string the text to escape
---@return string escaped the escaped text, for use in a pattern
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

--- Returns the first match of `pattern` in `s` at or after `init`, with the pattern cached.
---
--- It is `regex.compile(pattern):match(s, init)`. An invalid pattern raises.
---
--- # Examples
---
--- ```lua
--- regex.match("\\d+", "id 42")[0] --> "42"
--- ```
---
--- # Raises
---
--- Raises if `pattern` is not a valid regular expression, or if `s` is not a string.
---@param pattern string the regular expression
---@param s string the subject
---@param init? integer where to start searching; 1 when nil
---@return std.regex.Match|nil match the first match, or nil when there is none
---@return string? message why it failed
---@return string? code `invalid` or `limit`
function regex.match(pattern, s, init)
  return compiled(pattern, "regex.match"):match(s, init)
end

--- Returns `true` if `pattern` matches `s` at or after `init`, with the pattern cached.
---
--- It is `regex.compile(pattern):test(s, init)`. An invalid pattern raises.
---
--- # Examples
---
--- ```lua
--- regex.test("^\\d+$", "2026") --> true
--- ```
---
--- # Raises
---
--- Raises if `pattern` is not a valid regular expression, or if `s` is not a string.
---@param pattern string the regular expression
---@param s string the subject
---@param init? integer where to start searching; 1 when nil
---@return boolean|nil matched whether there is a match, or nil on an error
---@return string? message why it failed
---@return string? code `invalid` or `limit`
function regex.test(pattern, s, init)
  return compiled(pattern, "regex.test"):test(s, init)
end

--- Returns `s` with the matches of `pattern` replaced, with the pattern cached.
---
--- It is `regex.compile(pattern):gsub(s, repl, n)`. An invalid pattern raises.
---
--- # Examples
---
--- ```lua
--- local result, count = regex.gsub("\\s+", "a  b c", " ")
--- result --> "a b c"
--- count --> 2
--- ```
---
--- # Raises
---
--- Raises as `Regex:gsub` does, and if `pattern` is not a valid regular expression.
---@param pattern string the regular expression
---@param s string the subject
---@param repl string|table|fun(m: std.regex.Match): string|number|false|nil the template, a table keyed by the whole match, or a function
---@param n? integer the most replacements; all when nil
---@return string|nil result the text with the replacements, or nil on an error
---@return integer|string count the number of replacements, or the message of an error
---@return string? code `invalid` or `limit` on an error
function regex.gsub(pattern, s, repl, n)
  return compiled(pattern, "regex.gsub"):gsub(s, repl, n)
end

--- Returns the pieces of `s` between the matches of `pattern`, with the pattern cached.
---
--- It is `regex.compile(pattern):split(s, n)`. An invalid pattern raises.
---
--- # Examples
---
--- ```lua
--- regex.split(",", "a,b") --> {"a", "b"}
--- ```
---
--- # Raises
---
--- Raises as `Regex:split` does, and if `pattern` is not a valid regular expression.
---@param pattern string the regular expression
---@param s string the subject
---@param n? integer the most pieces; all when nil
---@return string[]|nil pieces the pieces, or nil on an error
---@return string? message why it failed
---@return string? code `invalid` or `limit`
function regex.split(pattern, s, n)
  return compiled(pattern, "regex.split"):split(s, n)
end

--- Returns an iterator over the matches of `pattern` in `s`, with the pattern cached.
---
--- It is `regex.compile(pattern):gmatch(s)`. An invalid pattern raises.
---
--- # Examples
---
--- ```lua
--- local count = 0
--- for _ in regex.gmatch("\\d+", "1 22") do count = count + 1 end
--- count --> 2
--- ```
---
--- # Raises
---
--- Raises if `pattern` is not a valid regular expression, or if `s` is not a string.
---@param pattern string the regular expression
---@param s string the subject
---@return fun(): std.regex.Match|false|nil, string?, string? next the next match; `false` with a message and a code on an error
function regex.gmatch(pattern, s)
  return compiled(pattern, "regex.gmatch"):gmatch(s)
end

--- The version of PCRE2 that the module contains.
---
--- # Examples
---
--- ```lua
--- regex.pcre2_version:match("^%d+%.%d+") --> "10.49"
--- ```
regex.pcre2_version = core.pcre2_version

return regex
