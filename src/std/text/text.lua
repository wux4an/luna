-- Everyday string work, correct for UTF-8 text and terminal columns.
--
-- The functions split, trim, pad, wrap and compare text by character, not by byte, so
-- accented letters and Japanese text work. Widths count terminal columns, as [`width`]
-- of [`@std.utf8`] does: a wide character takes two columns. A function that needs valid
-- UTF-8 returns `nil, message, "invalid"` for invalid text. A function raises when an
-- argument is not a string.
--
-- # Examples
--
-- ```lua
-- local text = require("@std.text")
-- text.trim("  hi  ") --> "hi"
-- text.snake("HTTPServerError") --> "http_server_error"
-- text.pad_left("日本", 6) --> "  日本"
-- ```
--
-- # Topics
--
-- ## Splitting and lines
-- - [`split`]
-- - [`lines`]
-- - [`replace`]
-- - [`escape_pattern`]
--
-- ## Trimming and layout
-- - [`trim`]
-- - [`ltrim`]
-- - [`rtrim`]
-- - [`pad_left`]
-- - [`pad_right`]
-- - [`pad_center`]
-- - [`wrap`]
-- - [`dedent`]
-- - [`indent`]
--
-- ## Case styles and slugs
-- - [`snake`]
-- - [`kebab`]
-- - [`camel`]
-- - [`pascal`]
-- - [`constant`]
-- - [`title`]
-- - [`slug`]
--
-- ## Comparing
-- - [`levenshtein`]
-- - [`similarity`]
-- - [`diff`]

-- Developer notes: a Lua module over @std.utf8 (width, case mapping and NFD). The spec is
-- internals/specs/std-text.md.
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

--- The options of [`split`].
---@class std.text.split_options
---@field trim? boolean trims each part; default `false`
---@field skip_empty? boolean drops empty parts; default `false`
---@field max? integer limits the number of parts; no limit when nil

--- Returns the parts of `s` split at every plain `sep`.
---
--- `sep` is not a pattern. An empty `sep` splits `s` into characters. The options are
--- `trim`, which trims each part, `skip_empty`, which drops the empty parts, and `max`,
--- which limits the number of parts: the last part keeps the rest of the text.
---
--- # Examples
---
--- ```lua
--- text.split("a, b,,c", ",") --> {"a", " b", "", "c"}
--- text.split("a, b,,c", ",", {trim = true, skip_empty = true}) --> {"a", "b", "c"}
--- text.split("a,b,c", ",", {max = 2}) --> {"a", "b,c"}
--- text.split("日本", "") --> {"日", "本"}
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when `sep` is empty and `s` is not valid UTF-8:
---
--- - `invalid`: `s` has invalid UTF-8.
---
--- # Raises
---
--- Raises if `s` or `sep` is not a string.
---@param s string the text to split
---@param sep string the separator; an empty one splits into characters
---@param opts? std.text.split_options
---@return string[]? parts the parts, in order
---@return string? message why it failed
---@return string? code `invalid` when `s` has invalid UTF-8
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

--- Returns an iterator over the lines of `s`, without their line breaks.
---
--- A line ends at `\n`, `\r\n` or `\r`. A final empty line is not returned.
---
--- # Examples
---
--- ```lua
--- local found = {}
--- for line in text.lines("one\r\ntwo\n") do found[#found + 1] = line end
--- found --> {"one", "two"}
--- ```
---
--- # Raises
---
--- Raises if `s` is not a string.
---@param s string the text
---@return fun(): string? line the next line, or nil at the end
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

--- Returns `s` with its first `n` plain occurrences of `old` replaced by `new`, and the
--- number of replacements.
---
--- All the occurrences are replaced when `n` is nil.
---
--- # Examples
---
--- ```lua
--- local result, count = text.replace("a.b.c", ".", "-")
--- result --> "a-b-c"
--- count --> 2
--- ```
---
--- With a limit:
---
--- ```lua
--- text.replace("a.b.c", ".", "-", 1) --> "a-b.c", 1
--- ```
---
--- # Raises
---
--- Raises if `s`, `old` or `new` is not a string, or if `old` is empty.
---@param s string the text to change
---@param old string the plain text to replace; it must not be empty
---@param new string the replacement
---@param n? integer the most replacements; all when nil
---@return string result the text with the replacements
---@return integer count the number of replacements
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

--- Returns `s` with the magic characters of Lua patterns escaped, so that it matches itself.
---
--- # Examples
---
--- ```lua
--- local start = ("1+1"):find(text.escape_pattern("+"))
--- start --> 2
--- text.escape_pattern("50%") --> "50%%"
--- ```
---
--- # Raises
---
--- Raises if `s` is not a string.
---@param s string the text to escape
---@return string escaped the text, safe to use in a pattern
function text.escape_pattern(s)
  check_string(s, 1, "escape_pattern")
  return (s:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"))
end

-- --- whitespace and layout ----------------------------------------------------

-- Unicode White_Space characters.
local WHITESPACE = {}
for _, cp in ipairs({ 0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x20, 0x85, 0xA0, 0x1680, 0x2000, 0x2001, 0x2002, 0x2003, 0x2004,
  0x2005, 0x2006, 0x2007, 0x2008, 0x2009, 0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000 }) do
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

--- Returns `s` without the whitespace at both ends.
---
--- The whitespace is Unicode's White_Space. When `chars` is given, the characters of
--- `chars` are removed instead.
---
--- # Examples
---
--- ```lua
--- text.trim("  hi\n") --> "hi"
--- text.trim("xxhixx", "x") --> "hi"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when `s` is not valid UTF-8:
---
--- - `invalid`: `s` has invalid UTF-8.
---
--- # Raises
---
--- Raises if `s` or `chars` is not a string.
---@type fun(s: string, chars?: string): string?, string?, string? trimmed text, or nil, message, code
text.trim = trimmer("trim", true, true)

--- Returns `s` without the whitespace at its start.
---
--- # Examples
---
--- ```lua
--- text.ltrim("  hi  ") --> "hi  "
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when `s` is not valid UTF-8, with `code` set to `invalid`.
---
--- # Raises
---
--- Raises if `s` or `chars` is not a string.
---@type fun(s: string, chars?: string): string?, string?, string? trimmed text, or nil, message, code
text.ltrim = trimmer("ltrim", true, false)

--- Returns `s` without the whitespace at its end.
---
--- # Examples
---
--- ```lua
--- text.rtrim("  hi  ") --> "  hi"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when `s` is not valid UTF-8, with `code` set to `invalid`.
---
--- # Raises
---
--- Raises if `s` or `chars` is not a string.
---@type fun(s: string, chars?: string): string?, string?, string? trimmed text, or nil, message, code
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

--- Returns `s` padded on the left to `width` terminal columns.
---
--- `char` is the padding, a space by default. It must be one column wide. A text that is
--- already wide enough is not cut.
---
--- # Examples
---
--- ```lua
--- text.pad_left("日本", 6) --> "  日本"
--- text.pad_left("7", 3, "0") --> "007"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when `s` is not valid UTF-8, with `code` set to `invalid`.
---
--- # Raises
---
--- Raises if `s` or `char` is not a string, or if `char` is not one column wide.
---@type fun(s: string, width: integer, char?: string): string?, string?, string? padded text, or nil, message, code
text.pad_left = padder("pad_left", "left")

--- Returns `s` padded on the right to `width` terminal columns.
---
--- `char` is the padding, a space by default. It must be one column wide.
---
--- # Examples
---
--- ```lua
--- text.pad_right("ab", 4, ".") --> "ab.."
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when `s` is not valid UTF-8, with `code` set to `invalid`.
---
--- # Raises
---
--- Raises if `s` or `char` is not a string, or if `char` is not one column wide.
---@type fun(s: string, width: integer, char?: string): string?, string?, string? padded text, or nil, message, code
text.pad_right = padder("pad_right", "right")

--- Returns `s` padded on both sides to `width` terminal columns, so that it is centered.
---
--- `char` is the padding, a space by default. An odd column that is left over goes on the
--- right.
---
--- # Examples
---
--- ```lua
--- text.pad_center("ab", 5, "*") --> "*ab**"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when `s` is not valid UTF-8, with `code` set to `invalid`.
---
--- # Raises
---
--- Raises if `s` or `char` is not a string, or if `char` is not one column wide.
---@type fun(s: string, width: integer, char?: string): string?, string?, string? padded text, or nil, message, code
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

--- The options of [`wrap`].
---@class std.text.wrap_options
---@field indent? string starts the first line; default `""`
---@field hanging? string starts the other lines; default `""`
---@field break_words? boolean cuts words that are wider than the line; default `true`

--- Returns `s` word-wrapped to `width` terminal columns, with its line breaks kept.
---
--- `indent` starts the first line of each paragraph, and `hanging` starts the others.
--- Both count toward the width. A word wider than a line is cut, unless `break_words` is
--- false.
---
--- # Examples
---
--- ```lua
--- text.wrap("the quick brown fox", 10) --> "the quick\nbrown fox"
--- ```
---
--- With an indent for the first line, and another for the rest:
---
--- ```lua
--- text.wrap("the quick brown fox", 10, {indent = "> ", hanging = "  "}) --> "> the\n  quick\n  brown\n  fox"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when `s` is not valid UTF-8, with `code` set to `invalid`.
---
--- # Raises
---
--- Raises if `s` is not a string, or if `width` is not a number of at least 1.
---@param s string the text to wrap
---@param width integer the most columns per line, at least 1
---@param opts? std.text.wrap_options
---@return string? wrapped the wrapped text
---@return string? message why it failed
---@return string? code `invalid` when `s` is not valid UTF-8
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
        local pieces = (w > room and opts.break_words ~= false) and cut(word, math.max(room, 1)) or { word }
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

--- Returns `s` without the indentation that all its non-blank lines share.
---
--- Blank lines become empty.
---
--- # Examples
---
--- ```lua
--- text.dedent("    a\n      b\n") --> "a\n  b\n"
--- ```
---
--- # Raises
---
--- Raises if `s` is not a string.
---@param s string the text, indented
---@return string dedented the text without the common indentation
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

--- Returns `s` with `prefix` added to the start of each non-blank line.
---
--- # Examples
---
--- ```lua
--- text.indent("a\nb", "> ") --> "> a\n> b"
--- ```
---
--- # Raises
---
--- Raises if `s` or `prefix` is not a string.
---@param s string the text to indent
---@param prefix string the text added before each non-blank line
---@return string indented the indented text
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

--- Returns `s` in snake case, such as `http_server_error`.
---
--- Words are split at spaces, at punctuation and at case changes: `HTTPServer` gives `HTTP`
--- and `Server`. Digits stay with their word. The case mapping is Unicode-aware.
---
--- # Examples
---
--- ```lua
--- text.snake("HTTPServerError") --> "http_server_error"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when `s` is not valid UTF-8, with `code` set to `invalid`.
---
--- # Raises
---
--- Raises if `s` is not a string.
---@type fun(s: string): string?, string?, string? the converted text, or nil, message, code
text.snake = styler("snake", function(w) return utf8.lower(w) end, "_")

--- Returns `s` in kebab case, such as `http-server-error`.
---
--- Words are split as [`snake`] splits them.
---
--- # Examples
---
--- ```lua
--- text.kebab("HTTPServerError") --> "http-server-error"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when `s` is not valid UTF-8, with `code` set to `invalid`.
---
--- # Raises
---
--- Raises if `s` is not a string.
---@type fun(s: string): string?, string?, string? the converted text, or nil, message, code
text.kebab = styler("kebab", function(w) return utf8.lower(w) end, "-")

--- Returns `s` in camel case, such as `httpServer`.
---
--- Words are split as [`snake`] splits them.
---
--- # Examples
---
--- ```lua
--- text.camel("http_server") --> "httpServer"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when `s` is not valid UTF-8, with `code` set to `invalid`.
---
--- # Raises
---
--- Raises if `s` is not a string.
---@type fun(s: string): string?, string?, string? the converted text, or nil, message, code
text.camel = styler("camel", function(w, i) return i == 1 and utf8.lower(w) or capitalize(w) end, "")

--- Returns `s` in Pascal case, such as `HttpServer`.
---
--- Words are split as [`snake`] splits them.
---
--- # Examples
---
--- ```lua
--- text.pascal("http_server") --> "HttpServer"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when `s` is not valid UTF-8, with `code` set to `invalid`.
---
--- # Raises
---
--- Raises if `s` is not a string.
---@type fun(s: string): string?, string?, string? the converted text, or nil, message, code
text.pascal = styler("pascal", capitalize, "")

--- Returns `s` in constant case, such as `HTTP_SERVER`.
---
--- Words are split as [`snake`] splits them.
---
--- # Examples
---
--- ```lua
--- text.constant("http server") --> "HTTP_SERVER"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when `s` is not valid UTF-8, with `code` set to `invalid`.
---
--- # Raises
---
--- Raises if `s` is not a string.
---@type fun(s: string): string?, string?, string? the converted text, or nil, message, code
text.constant = styler("constant", function(w) return utf8.upper(w) end, "_")

--- Returns `s` in title case, such as `Http Server`.
---
--- Words are split as [`snake`] splits them.
---
--- # Examples
---
--- ```lua
--- text.title("http_server") --> "Http Server"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when `s` is not valid UTF-8, with `code` set to `invalid`.
---
--- # Raises
---
--- Raises if `s` is not a string.
---@type fun(s: string): string?, string?, string? the converted text, or nil, message, code
text.title = styler("title", capitalize, " ")

--- The options of [`slug`].
---@class std.text.slug_options
---@field separator? string joins the words; default `"-"`

--- Returns a URL slug of `s`: lowercase ASCII letters and digits, joined by a separator.
---
--- Accents are removed, and the other characters are dropped.
---
--- # Examples
---
--- ```lua
--- text.slug("Ñandú: año 2026!") --> "nandu-ano-2026"
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when `s` is not valid UTF-8, with `code` set to `invalid`.
---
--- # Raises
---
--- Raises if `s` is not a string.
---@param s string the text to make a slug of
---@param opts? std.text.slug_options
---@return string? slug the slug
---@return string? message why it failed
---@return string? code `invalid` when `s` is not valid UTF-8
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

--- Returns the edit distance between `a` and `b`, in characters.
---
--- The distance counts the insertions, deletions and substitutions that turn `a` into `b`,
--- each of them costing 1.
---
--- # Examples
---
--- ```lua
--- text.levenshtein("kitten", "sitting") --> 3
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when `a` or `b` is not valid UTF-8, with `code` set to
--- `invalid`.
---
--- # Raises
---
--- Raises if `a` or `b` is not a string.
---@param a string the first text
---@param b string the second text
---@return integer? distance the edit distance
---@return string? message why it failed
---@return string? code `invalid` when `a` or `b` is not valid UTF-8
function text.levenshtein(a, b)
  check_string(a, 1, "levenshtein")
  check_string(b, 2, "levenshtein")
  if not utf8.valid(a) then return invalid("levenshtein", a) end
  if not utf8.valid(b) then return invalid("levenshtein", b) end
  local x, y = chars(a), chars(b)
  local previous = {}
  for j = 0, #y do previous[j] = j end
  for i = 1, #x do
    local current = { [0] = i }
    for j = 1, #y do
      local cost = x[i] == y[j] and 0 or 1
      current[j] = math.min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
    end
    previous = current
  end
  return previous[#y]
end

--- Returns how similar `a` and `b` are, from 0 (nothing in common) to 1 (equal).
---
--- It is `1 - distance / length`, where `distance` is the edit distance from [`levenshtein`]
--- and `length` is the length of the longer text. Two empty texts are equal.
---
--- # Examples
---
--- ```lua
--- text.similarity("kitten", "kitten") --> 1
--- text.similarity("", "") --> 1
--- text.similarity("abc", "xyz") --> 0
--- local score = text.similarity("color", "colour")
--- score > 0.8 --> true
--- ```
---
--- # Errors
---
--- Returns `nil, message, code` when `a` or `b` is not valid UTF-8, with `code` set to
--- `invalid`.
---
--- # Raises
---
--- Raises if `a` or `b` is not a string.
---@param a string the first text
---@param b string the second text
---@return number? similarity a number from 0 to 1
---@return string? message why it failed
---@return string? code `invalid` when `a` or `b` is not valid UTF-8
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
  local v, trace = { [1] = 0 }, {}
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
            ops[#ops + 1] = { " ", x, y }
            x, y = x - 1, y - 1
          end
          if x == prev_x then
            ops[#ops + 1] = { "+", x, y }
          else
            ops[#ops + 1] = { "-", x, y }
          end
          x, y = prev_x, prev_y
        end
        while x > 0 and y > 0 do
          ops[#ops + 1] = { " ", x, y }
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

--- The options of [`diff`].
---@class std.text.diff_options
---@field from? string the header of the first text; default `"a"`
---@field to? string the header of the second text; default `"b"`
---@field context? integer the lines around each change; default `3`

--- Returns the unified diff of the lines of `a` and `b`, as `diff -u` writes it.
---
--- The result is `""` when the texts are equal. `from` and `to` name the headers, `a` and
--- `b` by default. `context` is the number of unchanged lines shown around each change, 3
--- by default.
---
--- # Examples
---
--- ```lua
--- text.diff("a = 1\n", "a = 2\n", {from = "config.old", to = "config"})
--- --> "--- config.old\n+++ config\n@@ -1 +1 @@\n-a = 1\n+a = 2\n"
--- text.diff("same\n", "same\n") --> ""
--- ```
---
--- # Raises
---
--- Raises if `a` or `b` is not a string.
---@param a string the old text
---@param b string the new text
---@param opts? std.text.diff_options
---@return string diff the unified diff, or "" when the texts are equal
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
  for _, op in ipairs(ops) do
    if op[1] ~= " " then
      changed = true
      break
    end
  end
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
      hunks[#hunks + 1] = { first, last }
      i = last + 1
    else
      i = i + 1
    end
  end

  local out = { "--- " .. (opts.from or "a"), "+++ " .. (opts.to or "b") }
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
